part of '../tour_detail_screen.dart';

// ─── BUSES TAB ────────────────────────────────────────────────────────

class _BusesTab extends StatelessWidget {
  final Tour tour;
  final UgamColorSet c;

  const _BusesTab({required this.tour, required this.c});

  @override
  Widget build(BuildContext context) {
    if (tour.buses.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: UgamSpacing.lg),
          // "No buses" only once the roster has actually answered: an archived
          // tour still hydrating (or whose hydrate failed) is not empty.
          child: TourRosterGate(
            tourId: tour.id,
            loading: const Column(
              children: [
                UgamSkeleton(height: 72, radius: UgamRadius.card),
                SizedBox(height: UgamSpacing.md),
                UgamSkeleton(height: 96, radius: UgamRadius.card),
              ],
            ),
            empty: Column(
              children: [
                // Same reason the non-empty branch gives: the layout is frozen,
                // so there is no Add-bus button and the agent is told why.
                if (!tour.status.allowsLayoutEdit) ...[
                  UgamCaveat(
                    message: tr('manage_buses.layout_locked_body'),
                    icon: Icons.lock_outline_rounded,
                    tone: UgamCaveatTone.info,
                  ),
                  const SizedBox(height: UgamSpacing.md),
                ],
                UgamEmpty(
            icon: Icons.directions_bus_outlined,
            title: tr('tour_detail.no_buses_title'),
            body: tr('tour_detail.no_buses_body'),
            // Same rule the old Manage-buses empty state used: a locked or
            // completed trip freezes the bus layout, so the wizard would run
            // and the controller would refuse at save. No CTA, no dead end.
            cta: tour.status.allowsLayoutEdit
                ? UgamCTA(
                    label: tr('tour_detail.add_bus'),
                    leadingIcon: Icons.add_rounded,
                    onPressed: () => Navigator.of(context).push(
                      ugamRoute(
                        builder: (context) => AddBusScreen(tourId: tour.id),
                      ),
                    ),
                  )
                : null,
                ),
              ],
            ),
          ),
        ),
      );
    }

    // ONE add-bus affordance per screen: the sticky bottom CTA owns "Add
    // another bus" (see _StickyAction case 2). The previously-duplicated inline
    // _AddBusTile is intentionally omitted here so the entry isn't doubled.
    // THE seat meter ([SeatMeter]) — whole seats, never a percentage, and the
    // same "x / n" the header vitals, dashboard and manage buses show.
    final meter = Get.find<TourController>().seatMeterFor(tour);
    final occupied = meter.occupied;
    final capacity = meter.capacity;
    final admin = _BusAdmin(tour.id);
    final driversSet = tour.buses.where((b) => b.driverName.trim().isNotEmpty).length;

    return SliverList(
      delegate: SliverChildListDelegate.fixed([
        Row(
          children: [
            Expanded(
              child: UgamCard.plain(
                padding: const EdgeInsets.all(UgamSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      capacity == 0 ? '—' : '$occupied/$capacity',
                      style: UgamText.tabular(UgamText.titleM.copyWith(color: c.ink)),
                    ),
                    Text(tr('tour_detail.fleet_filled_label'),
                        style: UgamText.eyebrow.copyWith(color: c.ink2)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: UgamSpacing.sm),
            Expanded(
              child: UgamCard.plain(
                padding: const EdgeInsets.all(UgamSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('tour_detail.fleet_drivers', namedArgs: {
                        'set': '$driversSet',
                        'total': '${tour.buses.length}',
                      }),
                      style: UgamText.tabular(
                        UgamText.titleM.copyWith(
                          color: driversSet == tour.buses.length ? c.ink : c.danger,
                        ),
                      ),
                    ),
                    Text(tr('tour_detail.fleet_drivers_label'),
                        style: UgamText.eyebrow.copyWith(color: c.ink2)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: UgamSpacing.md),
        // Why the Add-bus CTA and the per-bus duplicate / delete entries are
        // gone: the layout freezes at Lock & notify. A caveat strip rather than
        // silently removing them. Information, not an alarm — a locked tour is
        // the normal state after Lock & notify.
        if (!tour.status.allowsLayoutEdit) ...[
          UgamCaveat(
            message: tr('manage_buses.layout_locked_body'),
            icon: Icons.lock_outline_rounded,
            tone: UgamCaveatTone.info,
          ),
          const SizedBox(height: UgamSpacing.md),
        ],
        // Live map. Only while the trip is actually running: handlers may only
        // push positions on a locked tour (migration 047), so before lock there
        // is nothing to plot and the entry would just disappoint.
        if (tour.status == TourStatus.locked) ...[
          UgamCTA(
            label: tr('tracking.map_open'),
            leadingIcon: Icons.map_outlined,
            onPressed: () => Navigator.of(context).push(
              ugamRoute(
                builder: (_) =>
                    LiveMapScreen(tourId: tour.id, buses: tour.buses),
              ),
            ),
          ),
          const SizedBox(height: UgamSpacing.md),
        ],
        for (final (i, bus) in tour.buses.indexed) ...[
          _ManagedBusCard(
            showDivider: i != tour.buses.length - 1,
            c: c,
            bus: bus,
            // THE seat meter's per-bus slice: leg-aware, whole seats.
            busCap: meter.byBus[bus.id],
            // Only used when the engine has no slice for this bus (no layout
            // yet): the old tab card's single-sourced "filled / total" chip.
            fallbackFilled: tour.occupiedBerthsFor(bus.id),
            fallbackCapacity: bus.totalSeats,
            handlerName: bus.handlerPassengerId == null
                ? null
                : tour.passengers
                      .firstWhereOrNull((p) => p.id == bus.handlerPassengerId)
                      ?.displayName,
            // Tapping a bus opens its seat chart directly — the most common
            // action. `Bus.tourId` is nullable and not always populated, so
            // fall back to the enclosing tour's id (as BusStatusScreen does).
            onOpen: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).push(
                ugamRoute(
                  builder: (context) => BusStatusScreen(
                    tourId:
                        bus.tourId?.isNotEmpty == true ? bus.tourId! : tour.id,
                    busId: bus.id,
                  ),
                ),
              );
            },
            onMore: () => admin._openBusMenu(context, tour, bus),
            onHandler: () => admin._openHandlerPicker(context, tour, bus),
          ),
        ],
      ]),
    );
  }
}
