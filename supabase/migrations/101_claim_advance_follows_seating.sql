-- ============================================================
-- 101_claim_advance_follows_seating.sql
-- ------------------------------------------------------------
-- THE DEFECT: a rider who pays a UPI advance BEFORE they have a seat (the
-- request flow pays at submit; seating happens days later) is charged twice.
--
-- confirm_payment_claim (077) spends the advance over the rider's seats. With
-- no seats yet, the whole amount falls to the `v_remaining > 0` branch and is
-- posted as an unattached `bank.gateway -> ar.rider` remainder. When the rider
-- IS later seated, nothing moves that money onto the seat: no collections row
-- carries it, so `Bus.amountDueForSeat` minus collections = the FULL fare, and
-- the handler collects the whole fare in cash on the bus.
--
-- THE FIX
--   1. payment_claims.unapplied_paise — how much of a confirmed claim has not
--      reached any seat yet. Backfilled once from the remainder entry.
--   2. apply_claim_remainders(passenger) — spends that amount over the rider's
--      (and their split party's) seats, only up to what each seat still owes.
--      For each paise moved it writes amount_online on the collections row
--      (the 069 trigger posts bank.gateway -> ar.rider for it) AND un-posts the
--      same paise from the remainder (an online_payment entry with the sides
--      swapped). Net ledger effect per rider: zero. Net effect on the bus: the
--      handler's due drops by the advance.
--   3. A trigger on passengers (insert / assigned_seats change) calls it, so
--      every seating path — chart, board, engine, admin, handler — is covered
--      by one home.
--   4. confirm_payment_claim: identical to 077 except it LOCKS the claim row
--      (two devices confirming at once double-credited collections) and
--      records unapplied_paise.
--   5. One-time apply for riders already seated whose advance is stranded.
--
-- Requires 077. Idempotent: every block is safe to press twice; the second
-- press changes nothing (unapplied_paise is 0 or the seats are paid).
-- Deploy: run this ONE file in the Supabase SQL editor.
-- ============================================================

do $$
begin
  if not exists (
    select 1 from pg_proc
     where proname = 'confirm_payment_claim'
       and prosrc like '%v_pax%'
       and prosrc like '%chart_finalize%'
  ) then
    raise exception '101 requires 077 (party spend + 073 finalize) in the live '
                    'confirm_payment_claim. Apply 073 and 077 first.';
  end if;
  if to_regprocedure('public.baseline_seat_due_paise(uuid, uuid, text)') is null then
    raise exception '101 requires baseline_seat_due_paise(uuid, uuid, text) (070)';
  end if;
  if to_regprocedure('public.finance_post_delta(uuid, text, bigint, bigint, '
       'text, uuid, uuid, text, uuid, uuid, text, uuid, text, text)') is null then
    raise exception '101 requires finance_post_delta (062)';
  end if;
end $$;


-- ── 1. How much of a confirmed claim reached no seat ─────────
-- Added and backfilled in ONE block, so a second press never re-inflates a
-- figure that §5 has since spent down to zero.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'payment_claims'
       and column_name = 'unapplied_paise'
  ) then
    alter table public.payment_claims
      add column unapplied_paise bigint not null default 0
      constraint payment_claims_unapplied_nonneg check (unapplied_paise >= 0);

    -- The remainder entry is the only place 077 recorded it: the bank.gateway
    -- debit line of the claim's finance_entry_id.
    --
    -- NOT for claims confirmed by the 060/064 confirm. That version posted the
    -- WHOLE advance as this entry AND wrote it onto collections rows, so the
    -- entry is not a remainder: reading it as one makes §5 credit the seat a
    -- second time. Two shapes identify it:
    --   * 069's repair has reversed the entry (it moved the slice onto
    --     collections.amount_online), or
    --   * unrepaired: the rider has an 'online' collections row with no
    --     amount_online (only 060/064 wrote those; 069+ always sets it).
    -- A 060/064 claim confirmed while the rider had NO seat wrote no row, so it
    -- is still backfilled — there the whole amount really is unapplied.
    update public.payment_claims c
       set unapplied_paise = least(sub.amt, c.amount_paise)
      from (
        select l.entry_id, sum(l.amount_minor) as amt
          from public.finance_lines l
         where l.account_code = 'bank.gateway'
           and l.amount_minor > 0
         group by l.entry_id
      ) sub
     where c.status = 'confirmed'
       and c.finance_entry_id = sub.entry_id
       and not exists (
         select 1 from public.finance_entries rv
          where rv.reverses_entry_id = c.finance_entry_id)
       and not exists (
         select 1 from public.collections col
          where col.passenger_id = c.passenger_id
            and col.tour_id      = c.tour_id
            and col.collected_by = 'online'
            and col.deleted_at is null
            and coalesce(col.amount_online, 0) = 0);
  end if;
end $$;

comment on column public.payment_claims.unapplied_paise is
  'Paise of a CONFIRMED claim not yet on any collections row (rider had no '
  'seat, or the advance exceeded the fare). Spent by apply_claim_remainders '
  'when the rider is seated.';

-- Nearly always empty, so the seating trigger's guard is an index probe.
create index if not exists payment_claims_unapplied_idx
  on public.payment_claims (tour_id)
  where status = 'confirmed' and unapplied_paise > 0;


-- ── 2. Spend stranded advance over the rider's seats ─────────
create or replace function public.apply_claim_remainders(p_passenger_id uuid)
returns bigint
language plpgsql security definer set search_path = public
as $$
declare
  c            record;
  v_party_id   uuid;
  v_pax        uuid[];
  v_seat       record;
  v_due        bigint;
  v_paid       bigint;
  v_pax_due    bigint;
  v_pax_paid   bigint;
  v_apply      bigint;
  v_remaining  bigint;
  v_total      bigint := 0;
begin
  for c in
    select pc.*
      from public.payment_claims pc
     where pc.status = 'confirmed'
       and pc.unapplied_paise > 0
       and pc.passenger_id is not null
       and (
         pc.passenger_id = p_passenger_id
         -- a split-party sibling being seated may take the party's advance
         or pc.seat_hold_id in (
              select h2.id
                from public.seat_holds h1
                join public.seat_holds h2 on h2.party_id = h1.party_id
               where h1.passenger_id = p_passenger_id
                 and h1.party_id is not null)
       )
     order by pc.claimed_at, pc.id
     for update of pc
  loop
    -- Same eligibility rule as 077's confirm.
    v_party_id := null;
    v_pax := null;
    if c.seat_hold_id is not null then
      select h.party_id into v_party_id
        from public.seat_holds h where h.id = c.seat_hold_id;
    end if;
    if v_party_id is not null then
      select coalesce(array_agg(distinct h.passenger_id), array[]::uuid[])
        into v_pax
        from public.seat_holds h
       where h.party_id = v_party_id and h.passenger_id is not null;
    end if;
    if v_pax is null or cardinality(v_pax) = 0 then
      v_pax := array[c.passenger_id];
    elsif not (c.passenger_id = any(v_pax)) then
      v_pax := v_pax || c.passenger_id;
    end if;

    v_remaining := c.unapplied_paise;

    for v_seat in
      select distinct
             pax.id                           as passenger_id,
             (s->>'busId')::uuid              as bus_id,
             split_part(s->>'seatId','#',1)   as seat_id
        from public.passengers pax
        cross join lateral jsonb_array_elements(
          case when jsonb_typeof(pax.assigned_seats) = 'array'
               then pax.assigned_seats else '[]'::jsonb end) s
       where pax.id = any(v_pax)
         and pax.deleted_at is null
         and pax.cancelled_at is null
         and coalesce(s->>'busId','') <> ''
       order by 1, 2, 3
    loop
      exit when v_remaining <= 0;

      v_due := public.baseline_seat_due_paise(
                 v_seat.passenger_id, v_seat.bus_id, v_seat.seat_id);

      -- Only what the seat still owes: never turn a cash-paid seat into an
      -- overpayment. Whatever is left stays on the claim as unapplied.
      select coalesce(round((col.amount_received
                             - coalesce(col.amount_refunded, 0)) * 100), 0)::bigint
        into v_paid
        from public.collections col
       where col.passenger_id = v_seat.passenger_id
         and col.bus_id = v_seat.bus_id
         and col.seat_id = v_seat.seat_id
         and col.deleted_at is null;

      -- ...AND only what the RIDER still owes across every seat. A re-seat
      -- leaves the old seat's paid row behind until the app re-homes it
      -- (CollectionReconciler); judged per seat alone, the new seat looks
      -- unpaid, the leftover advance lands on it, and the app's re-home then
      -- hits collections_passenger_bus_seat_unique. Same passenger-wide cash
      -- position the app uses.
      select coalesce(sum(public.baseline_seat_due_paise(
                            v_seat.passenger_id, x.bus_id, x.seat_id)), 0)::bigint
        into v_pax_due
        from (
          select distinct
                 (s2->>'busId')::uuid             as bus_id,
                 split_part(s2->>'seatId','#',1)  as seat_id
            from public.passengers p2
            cross join lateral jsonb_array_elements(
              case when jsonb_typeof(p2.assigned_seats) = 'array'
                   then p2.assigned_seats else '[]'::jsonb end) s2
           where p2.id = v_seat.passenger_id
             and coalesce(s2->>'busId','') <> ''
        ) x;

      select coalesce(round(sum(col.amount_received
                                - coalesce(col.amount_refunded, 0)) * 100), 0)::bigint
        into v_pax_paid
        from public.collections col
       where col.passenger_id = v_seat.passenger_id
         and col.deleted_at is null;

      v_apply := least(v_remaining,
                       greatest(coalesce(v_due, 0) - coalesce(v_paid, 0), 0),
                       greatest(v_pax_due - v_pax_paid, 0));
      continue when v_apply <= 0;

      -- The 069 trigger posts bank.gateway -> ar.rider(seat's rider) for this.
      insert into public.collections (
        tour_id, bus_id, passenger_id, seat_id,
        amount_due, amount_received, amount_online, amount_refunded,
        note, collected_by
      )
      values (
        c.tour_id, v_seat.bus_id, v_seat.passenger_id, v_seat.seat_id,
        v_due / 100.0, v_apply / 100.0, v_apply / 100.0, 0,
        'UPI advance' || case when c.upi_ref is null then ''
                              else ' ref ' || c.upi_ref end,
        'online'
      )
      on conflict (passenger_id, bus_id, seat_id) where deleted_at is null
      do update set
        amount_received = public.collections.amount_received
                          + excluded.amount_received,
        amount_online   = coalesce(public.collections.amount_online, 0)
                          + excluded.amount_online,
        note = case
                 when coalesce(btrim(public.collections.note), '') = ''
                   then excluded.note
                 else public.collections.note || ' · ' || excluded.note
               end,
        updated_at = now();

      -- ...so un-post the same paise from the unattached remainder
      -- (old > new ⇒ finance_post_delta swaps sides: ar.rider -> bank.gateway).
      perform public.finance_post_delta(
        c.tour_id, 'online_payment', v_apply, 0,
        'bank.gateway', null, null,
        'ar.rider',     null, c.passenger_id,
        'payment_claims', c.id, 'upi_advance',
        'UPI advance moved onto seat ' || v_seat.seat_id);

      v_remaining := v_remaining - v_apply;
      v_total     := v_total + v_apply;
    end loop;

    if v_remaining <> c.unapplied_paise then
      update public.payment_claims
         set unapplied_paise = v_remaining,
             updated_at = now()
       where id = c.id;
    end if;
  end loop;

  return v_total;
end $$;

revoke all on function public.apply_claim_remainders(uuid) from public;
revoke all on function public.apply_claim_remainders(uuid) from anon, authenticated;


-- ── 3. Every seating path, one home ──────────────────────────
create or replace function public.passengers_apply_claim_remainders()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if new.deleted_at is null
     and new.cancelled_at is null
     and jsonb_typeof(new.assigned_seats) = 'array'
     and jsonb_array_length(new.assigned_seats) > 0
     and exists (
       select 1 from public.payment_claims pc
        where pc.tour_id = new.tour_id
          and pc.status = 'confirmed'
          and pc.unapplied_paise > 0)
  then
    perform public.apply_claim_remainders(new.id);
  end if;
  return null;
end $$;

drop trigger if exists passengers_apply_claim_remainders on public.passengers;
create trigger passengers_apply_claim_remainders
  after insert or update of assigned_seats on public.passengers
  for each row execute function public.passengers_apply_claim_remainders();


-- ── 4. confirm_payment_claim: 077 + row lock + unapplied_paise ──
create or replace function public.confirm_payment_claim(
  p_claim_id uuid,
  p_note     text default null
) returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  c            record;
  v_entry      uuid;
  v_remaining  bigint;
  v_seat       record;
  v_due        bigint;
  v_apply      bigint;
  v_hold       record;
  v_party_id   uuid;
  v_pax        uuid[];
begin
  -- NEW IN 101: lock. Two admin devices (or a retry after a timeout) both
  -- passed the pending check and the collections upsert added the advance
  -- twice. The second caller now waits, then takes the idempotent return.
  select * into c from public.payment_claims where id = p_claim_id for update;
  if not found then
    raise exception 'unknown payment claim';
  end if;

  if not exists (
    select 1 from public.tours t
     where t.id = c.tour_id and t.owner_id = auth.uid()
  ) then
    raise exception 'not authorized for this tour';
  end if;

  if c.status = 'confirmed' then
    return c.finance_entry_id;        -- idempotent
  end if;
  if c.status = 'rejected' then
    raise exception 'claim was already rejected';
  end if;

  -- ── From 073: finalize the linked hold before posting money ──
  if c.seat_hold_id is not null and c.passenger_id is null then
    select h.id, h.party_id, h.status, h.expires_at
      into v_hold
      from public.seat_holds h
     where h.id = c.seat_hold_id
     for update;

    if not found then
      raise exception
        'the seat hold for this payment no longer exists; re-seat the rider '
        'manually or refund the advance'
        using errcode = 'check_violation';
    end if;

    if v_hold.status <> 'pending' or v_hold.expires_at <= now() then
      raise exception
        'the seat hold for this payment lapsed at %; the berths may have been '
        'resold. Re-seat the rider manually or refund the advance, then reject '
        'this claim', v_hold.expires_at
        using errcode = 'check_violation';
    end if;

    if v_hold.party_id is not null then
      perform public.chart_finalize_party_holds(v_hold.party_id);
    else
      perform public.chart_finalize_hold(v_hold.id);
    end if;

    select * into c from public.payment_claims where id = p_claim_id;
    if c.passenger_id is null then
      raise exception
        'seat hold % finalized but the claim still has no passenger; refusing '
        'to post money against no seats', c.seat_hold_id
        using errcode = 'check_violation';
    end if;
  end if;
  -- ── end 073 block ────────────────────────────────────────────

  perform public.finance_set_actor('admin', 'advance confirmation');

  -- ── From 077: spend across the whole split party ─────────────
  if c.seat_hold_id is not null then
    select h.party_id into v_party_id
      from public.seat_holds h
     where h.id = c.seat_hold_id;
  end if;

  if v_party_id is not null then
    select coalesce(array_agg(distinct h.passenger_id), array[]::uuid[])
      into v_pax
      from public.seat_holds h
     where h.party_id = v_party_id
       and h.passenger_id is not null;
  end if;

  if v_pax is null or cardinality(v_pax) = 0 then
    v_pax := array[c.passenger_id];
  elsif c.passenger_id is not null and not (c.passenger_id = any(v_pax)) then
    v_pax := v_pax || c.passenger_id;
  end if;

  v_remaining := c.amount_paise;
  if c.passenger_id is not null then
    for v_seat in
      select distinct
             pax.id                           as passenger_id,
             (s->>'busId')::uuid              as bus_id,
             split_part(s->>'seatId','#',1)   as seat_id
        from public.passengers pax
        cross join lateral jsonb_array_elements(
          coalesce(pax.assigned_seats,'[]'::jsonb)) s
       where pax.id = any(v_pax)
         and coalesce(s->>'busId','') <> ''
       order by 1, 2, 3
    loop
      exit when v_remaining <= 0;
      v_due  := public.baseline_seat_due_paise(
                  v_seat.passenger_id, v_seat.bus_id, v_seat.seat_id);
      v_apply := least(v_remaining, greatest(v_due, 0));
      if v_apply > 0 then
        insert into public.collections (
          tour_id, bus_id, passenger_id, seat_id,
          amount_due, amount_received, amount_online, amount_refunded,
          note, collected_by
        )
        values (
          c.tour_id, v_seat.bus_id, v_seat.passenger_id, v_seat.seat_id,
          v_due / 100.0, v_apply / 100.0, v_apply / 100.0, 0,
          'UPI advance' || case when c.upi_ref is null then ''
                                else ' ref ' || c.upi_ref end,
          'online'
        )
        on conflict (passenger_id, bus_id, seat_id) where deleted_at is null
        do update set
          amount_received = public.collections.amount_received
                            + excluded.amount_received,
          amount_online   = public.collections.amount_online
                            + excluded.amount_online,
          note = case
                   when coalesce(btrim(public.collections.note), '') = ''
                     then excluded.note
                   else public.collections.note || ' · ' || excluded.note
                 end,
          updated_at = now();
        v_remaining := v_remaining - v_apply;
      end if;
    end loop;
  end if;

  -- Whatever reached no seat stays with the payer of record — and is now
  -- REMEMBERED, so seating the rider later moves it onto the seat (§2/§3).
  if v_remaining > 0 then
    select o_entry into v_entry from public.backfill_post(
      c.tour_id, 'online_payment', 'claim:' || c.id,
      c.claimed_at, v_remaining,
      'bank.gateway', null, null,
      'ar.rider',     null, c.passenger_id,
      'payment_claims', c.id, 'upi_advance',
      coalesce(p_note, 'UPI advance (unapplied remainder)' ||
        case when c.upi_ref is null then '' else ' ref ' || c.upi_ref end)
    );
  end if;

  update public.payment_claims
     set status = 'confirmed',
         reviewed_at = now(),
         reviewed_by = auth.uid(),
         review_note = p_note,
         finance_entry_id = v_entry,
         unapplied_paise = greatest(v_remaining, 0),
         updated_at = now()
   where id = p_claim_id;

  return v_entry;
end $$;

revoke all on function public.confirm_payment_claim(uuid, text) from public;
grant execute on function public.confirm_payment_claim(uuid, text) to authenticated;


-- ── 5. Riders already seated whose advance is stranded ───────
select public.apply_claim_remainders(x.passenger_id)
  from (
    select distinct pc.passenger_id
      from public.payment_claims pc
     where pc.status = 'confirmed'
       and pc.unapplied_paise > 0
       and pc.passenger_id is not null
  ) x;


-- ============================================================
-- VERIFY
-- 1. Nothing stranded on a seated rider:
--      select pc.id, pc.unapplied_paise, p.assigned_seats
--        from payment_claims pc join passengers p on p.id = pc.passenger_id
--       where pc.status = 'confirmed' and pc.unapplied_paise > 0
--         and jsonb_array_length(coalesce(p.assigned_seats,'[]')) > 0;
--    Rows here are seats already fully paid (an overpayment to refund).
-- 2. Ledger unchanged per rider: finance_rider_balance before = after.
-- ============================================================
