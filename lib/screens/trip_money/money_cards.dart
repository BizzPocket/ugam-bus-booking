part of '../trip_money_screen.dart';

/// Pending chart soft-holds — Pay later locks seats without UPI confirm.
class _SeatHoldsCard extends StatelessWidget {
  final List<Map<String, dynamic>> holds;
  final MoneyController money;
  final UgamColorSet c;

  const _SeatHoldsCard({
    required this.holds,
    required this.money,
    required this.c,
  });

  static String _holdKey(String id) => 'hold-pay-later:$id';

  /// Guarded: a second tap while the finalize is still on a slow link would
  /// run it twice (two finalize attempts, a false "failed" toast on the loser).
  Future<void> _payLater(Map<String, dynamic> hold) async {
    final id = hold['id']?.toString();
    if (id == null || id.isEmpty) return;
    await InFlight.run(_holdKey(id), () async {
      try {
        await money.payLaterFinalizeHold(id);
        AppSnackBar.success(tr('tour_money_board.holds_finalized'));
      } catch (_) {
        AppSnackBar.error(tr('tour_money_board.holds_finalize_failed'));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return UgamCard.plain(
      tone: UgamCardTone.warm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('tour_money_board.holds_pending_title'),
            style: UgamText.bodyStrong.copyWith(color: c.ink),
          ),
          const SizedBox(height: 4),
          Text(
            tr('tour_money_board.holds_pending_body'),
            style: UgamText.caption.copyWith(color: c.ink2),
          ),
          const SizedBox(height: UgamSpacing.md),
          for (final hold in holds) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (hold['name']?.toString().trim().isNotEmpty ?? false)
                            ? hold['name'].toString()
                            : (hold['phone']?.toString() ?? '—'),
                        style: UgamText.bodyStrong.copyWith(color: c.ink),
                      ),
                      Text(
                        hold['phone']?.toString() ?? '',
                        style: UgamText.caption.copyWith(color: c.ink2),
                      ),
                      // WHICH berths this hold is blocking, and for how much
                      // longer. Without it "Pay later" was a decision made
                      // blind — the card showed only a name and a number.
                      Builder(
                        builder: (_) {
                          final seats = summariseHoldSeats(hold['seats']);
                          final until = DateTime.tryParse(
                            hold['expires_at']?.toString() ?? '',
                          );
                          final left = until?.difference(DateTime.now());
                          final parts = <String>[
                            if (seats.seatIds.isNotEmpty)
                              seats.seatIds.join(', '),
                            if (seats.berths > 0)
                              tr(
                                'tour_money_board.holds_berths',
                                namedArgs: {'n': '${seats.berths}'},
                              ),
                            if (left != null && !left.isNegative)
                              tr(
                                'tour_money_board.holds_time_left',
                                namedArgs: {
                                  'time': '${left.inMinutes}:'
                                      '${left.inSeconds.remainder(60).toString().padLeft(2, '0')}',
                                },
                              ),
                          ];
                          if (parts.isEmpty) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              parts.join(' · '),
                              style: UgamText.caption.copyWith(color: c.ink3),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Obx(
                  () => UgamButton(
                    label: tr('tour_money_board.holds_pay_later'),
                    kind: UgamButtonKind.tonal,
                    loading: InFlight.isBusy(
                      _holdKey(hold['id']?.toString() ?? ''),
                    ),
                    onPressed: () => _payLater(hold),
                  ),
                ),
              ],
            ),
            if (hold != holds.last) const SizedBox(height: UgamSpacing.md),
          ],
        ],
      ),
    );
  }
}

/// Pending UPI advance claims — confirm posts ledger money; reject leaves fare due.
class _UpiClaimsCard extends StatelessWidget {
  final List<PaymentClaim> claims;
  final Tour tour;
  final MoneyController money;
  final UgamColorSet c;

  const _UpiClaimsCard({
    required this.claims,
    required this.tour,
    required this.money,
    required this.c,
  });

  String _labelFor(PaymentClaim claim) {
    if (claim.passengerId != null) {
      final p = tour.passengers.firstWhereOrNull((x) => x.id == claim.passengerId);
      if (p != null) return p.name;
    }
    final name = claim.payerName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final phone = claim.payerPhone?.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return tr('tour_money_board.upi_unknown_payer');
  }

  /// ONE key per claim for both buttons: confirm and reject are exclusive, so
  /// neither may start while the other (or a second copy of itself) is still
  /// in flight — a double-tapped confirm posted the advance to the ledger twice.
  static String _claimKey(PaymentClaim claim) => 'upi-claim:${claim.id}';

  Future<void> _confirm(PaymentClaim claim) async {
    await InFlight.run(_claimKey(claim), () async {
      try {
        await money.confirmPaymentClaim(claim.id);
        AppSnackBar.success(tr('tour_money_board.upi_confirmed'));
      } catch (_) {
        AppSnackBar.error(tr('tour_money_board.upi_confirm_failed'));
      }
    });
  }

  Future<void> _reject(PaymentClaim claim) async {
    await InFlight.run(_claimKey(claim), () async {
      try {
        await money.rejectPaymentClaim(claim.id);
        AppSnackBar.info(tr('tour_money_board.upi_rejected'));
      } catch (_) {
        AppSnackBar.error(tr('tour_money_board.upi_reject_failed'));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return UgamCard.plain(
      tone: UgamCardTone.warm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('tour_money_board.upi_pending_title'),
            style: UgamText.bodyStrong.copyWith(color: c.ink),
          ),
          const SizedBox(height: 4),
          Text(
            tr('tour_money_board.upi_pending_body'),
            style: UgamText.caption.copyWith(color: c.ink2),
          ),
          const SizedBox(height: UgamSpacing.md),
          for (final claim in claims) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _labelFor(claim),
                        style: UgamText.bodyStrong.copyWith(color: c.ink),
                      ),
                      Text(
                        [
                          Formatters.formatMoneyInr(claim.amountRupees),
                          if (claim.upiRef != null && claim.upiRef!.isNotEmpty)
                            tr('tour_money_board.upi_ref',
                                namedArgs: {'ref': claim.upiRef!}),
                        ].join(' · '),
                        style: UgamText.caption.copyWith(color: c.ink2),
                      ),
                    ],
                  ),
                ),
                Obx(
                  () => UgamButton(
                    label: tr('tour_money_board.upi_confirm'),
                    kind: UgamButtonKind.goodTonal,
                    loading: InFlight.isBusy(_claimKey(claim)),
                    onPressed: () => _confirm(claim),
                  ),
                ),
                const SizedBox(width: UgamSpacing.sm),
                Obx(
                  () => UgamButton(
                    label: tr('tour_money_board.upi_reject'),
                    kind: UgamButtonKind.ghost,
                    // Disabled (not spinning) while its sibling confirms.
                    onPressed: InFlight.isBusy(_claimKey(claim))
                        ? null
                        : () => _reject(claim),
                  ),
                ),
              ],
            ),
            if (claim != claims.last) const SizedBox(height: UgamSpacing.md),
          ],
        ],
      ),
    );
  }
}

// ─── Orphan (unassigned-bus) money ──────────────────────────────────────────

/// Money recorded against a bus that is no longer on this tour.
///
/// The rows above are drawn one-per-bus from `tour.buses`, while the totals
/// capsule folds EVERY row carrying the tour id — so without this card the
/// per-bus figures silently stop adding up to the total and nothing on screen
/// says why. The money is deliberately still counted in the totals (it is real
/// cash and real cost); this card only names the remainder, in the same
/// surface-don't-hide spirit as the per-bus detached-cash card.
class _OrphanMoneyCard extends StatelessWidget {
  final TourMoneySummary summary;
  final UgamColorSet c;

  const _OrphanMoneyCard({required this.summary, required this.c});

  @override
  Widget build(BuildContext context) {
    final lines = <String>[
      if (summary.orphanExpenses.abs() > 0.005)
        tr(
          'tour_money_board.orphan_expenses',
          namedArgs: {'n': Formatters.formatMoneyInr(summary.orphanExpenses)},
        ),
      if (summary.orphanCollected.abs() > 0.005)
        tr(
          'tour_money_board.orphan_collected',
          namedArgs: {'n': Formatters.formatMoneyInr(summary.orphanCollected)},
        ),
      if (summary.orphanIncome.abs() > 0.005)
        tr(
          'tour_money_board.orphan_income',
          namedArgs: {'n': Formatters.formatMoneyInr(summary.orphanIncome)},
        ),
    ];

    return UgamCard.plain(
      padding: const EdgeInsets.all(UgamSpacing.lg),
      tone: UgamCardTone.warm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.help_outline_rounded, size: 16, color: c.warm),
              const SizedBox(width: UgamSpacing.sm),
              Expanded(
                child: Text(
                  tr('tour_money_board.orphan_title'),
                  style: UgamText.titleS.copyWith(color: c.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: UgamSpacing.sm),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                line,
                style: UgamText.tabular(
                  UgamText.caption.copyWith(color: c.ink2),
                ),
              ),
            ),
          const SizedBox(height: UgamSpacing.xs),
          Text(
            tr('tour_money_board.orphan_body'),
            style: UgamText.caption.copyWith(color: c.ink3),
          ),
        ],
      ),
    );
  }
}
