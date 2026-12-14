part of '../trip_money_screen.dart';

/// What the money view paints: either one full-height [state] (loading, error,
/// not found, no buses) or the section [children].
class _TripMoneyBody {
  final Widget? state;
  final List<Widget> children;

  const _TripMoneyBody.state(Widget this.state) : children = const [];
  const _TripMoneyBody.children(this.children) : state = null;
}

/// True only when the money load failed AND nothing is already held — so a
/// transient read failure shows a retry instead of an all-zero figure. Reads
/// the money obs, so it stays reactive inside the calling [Obx].
bool _showLoadError(MoneyController money) =>
    money.loadFailed.value &&
    money.collections.isEmpty &&
    money.expenses.isEmpty &&
    money.handovers.isEmpty &&
    money.incomes.isEmpty;

String _handlerName(Tour tour, String? id) {
  if (id == null) return tr('trip_pnl.no_handler');
  final p = tour.passengers.firstWhereOrNull((x) => x.id == id);
  final n = p?.name.trim() ?? '';
  return n.isEmpty ? tr('trip_pnl.no_handler') : n;
}

String _busCount(int n) => n == 1
    ? tr('trip_pnl.bus_one')
    : tr('trip_pnl.bus_many', namedArgs: {'n': '$n'});

/// True when this bus has no rent entered — "Rent ₹0" is exactly the ambiguity
/// that lets a missing cost pass for a free bus, so it is said in words.
bool _rentMissing(Bus bus) => bus.busPrice <= 0;

/// "Rent ₹X · Malik ₹Y", or "rent not set" for a bus without rent — "Rent ₹0"
/// is the ambiguity that lets a missing cost pass for a free bus.
String _busPnlSubtitle(Bus bus, BusMoneySummary s) {
  if (_rentMissing(bus)) return tr('trip_pnl.rent_not_set');
  final rent = tr(
    'trip_pnl.rent',
    namedArgs: {'n': Formatters.formatMoneyInr(bus.busPrice)},
  );
  if (s.busMalikPayable <= 0.005) return rent;
  final malik = tr(
    'trip_pnl.malik_remaining',
    namedArgs: {'n': Formatters.formatMoneyInr(s.busMalikPayable)},
  );
  return '$rent · $malik';
}

/// Indexes (into [summaries]) of the buses the Dues section lists: any bus
/// that needs action OR has money to collect or to return. Decided here from
/// the summary's own fields, so a refund-only bus is not dropped.
List<int> _duesBusIndexes(
  MoneyController money,
  List<Bus> buses,
  List<BusMoneySummary> summaries,
) {
  const eps = 0.005;
  return [
    for (var i = 0; i < buses.length; i++)
      if (money.stateForBusSummary(summaries[i]) == BusMoneyState.actionNeeded ||
          summaries[i].toCollectTotal > eps ||
          summaries[i].toReturnTotal > eps)
        i,
  ];
}

/// Every bus drill-down and the Add-bus CTA push the same way the old money
/// screens did: Cupertino via GetX.
void _go(Widget Function() page) =>
    Get.to(page, transition: Transition.cupertino);

void _openBusLedger(Tour tour, Bus bus) =>
    _go(() => BusScreen(tour: tour, bus: bus, initialTab: BusTab.ledger));

/// Shortcut straight into the bus's riders (collect) tab.
void _collectForBus(Tour tour, Bus bus) =>
    _go(() => BusScreen(tour: tour, bus: bus, initialTab: BusTab.riders));

/// Builds the money content for [tourId]. MUST be called inside an [Obx]: it
/// reads the money and tour observables.
///
/// Figures are painted only when the roster is ready AND the controller holds
/// THIS tour's money (`loadedTourId`), never the previously loaded tour's.
_TripMoneyBody _tripMoneyBody(
  BuildContext context, {
  required String tourId,
  required TripMoneySection section,
  required ValueChanged<TripMoneySection> onSectionChanged,
  required bool sliver,
}) {
  // The box skeleton is itself a ListView; a sliver host gets a fixed block.
  final Widget skeleton = sliver
      ? const UgamSkeleton(height: 184, radius: UgamRadius.card)
      : const MoneyLoadingSkeleton();
  final c = UgamColors.of(context);
  final tours = Get.find<TourController>();
  final money = Get.find<MoneyController>();
  final tour = tours.getTour(tourId);

  if (tour == null) {
    return _TripMoneyBody.state(
      UgamEmpty(
        icon: Icons.search_off_rounded,
        title: tr('tour_money_board.tour_not_found'),
        cta: !sliver
            ? UgamCTA(
                label: tr('app.action.back'),
                leadingIcon: Icons.arrow_back_rounded,
                onPressed: () => AppNav.pop(context),
              )
            : null,
      ),
    );
  }

  // Roster first: an archived tour starts empty, and its summaries are wrong
  // (rent terms default, no orphan detection) until it hydrates. Same states
  // as [TourRosterGate], read here so the sliver form can share them.
  switch (tours.rosterStateOf(tourId)) {
    case TourRosterState.loading:
      return _TripMoneyBody.state(skeleton);
    case TourRosterState.failed:
      return _TripMoneyBody.state(
        UgamEmpty.error(onRetry: () => tours.retryTourHydration(tourId)),
      );
    case TourRosterState.ready:
      break;
  }

  // `isLoading` is read first so this Obx re-runs when the load starts and
  // lands (`loadedTourId` itself is not Rx).
  final loading = money.isLoading.value;
  final loaded = money.loadedOnce.value;
  if (money.loadedTourId == tourId && !loading && _showLoadError(money)) {
    return _TripMoneyBody.state(
      UgamEmpty.error(onRetry: () => money.loadForTour(tourId)),
    );
  }
  if (money.loadedTourId != tourId || !loaded) {
    return _TripMoneyBody.state(skeleton);
  }

  final buses = tour.buses;
  if (buses.isEmpty) {
    // "No buses YET" is a setup gap, not a zero P&L: offer the action that
    // closes it.
    return _TripMoneyBody.state(
      UgamEmpty(
        icon: Icons.directions_bus_outlined,
        title: tr('tour_money_board.no_buses'),
        cta: UgamCTA(
          label: tr('add_bus.title'),
          leadingIcon: Icons.add_rounded,
          onPressed: () => _go(() => AddBusScreen(tourId: tour.id)),
        ),
      ),
    );
  }

  // Touch the money lists so the Obx re-renders on any change.
  final tourSummary = money.tourSummary();
  final summaries = money.summariesForBuses(buses.map((b) => b.id));

  // Pending work lives behind the Dues pill, so the pill carries its count:
  // claims + seat holds + buses the Dues section lists. Null (no badge) at 0.
  final pendingCount =
      money.pendingClaims.length +
      money.pendingSeatHolds.length +
      _duesBusIndexes(money, buses, summaries).length;

  final pills = UgamEnter(
    child: Padding(
      padding: const EdgeInsets.only(bottom: UgamSpacing.lg),
      child: UgamTabPills(
        currentIndex: section.index,
        onChanged: (i) => onSectionChanged(TripMoneySection.values[i]),
        items: [
          UgamTabItem(label: tr('trip_money.section_profit')),
          UgamTabItem(
            label: tr('trip_money.section_dues'),
            count: pendingCount > 0 ? pendingCount : null,
          ),
          UgamTabItem(label: tr('trip_money.section_buses')),
        ],
      ),
    ),
  );

  final children = switch (section) {
    TripMoneySection.profit => _profitSection(
        tour,
        money,
        tourSummary,
        c,
      ),
    TripMoneySection.dues => _duesSection(
        tour,
        money,
        tourSummary,
        summaries,
        c,
      ),
    TripMoneySection.buses => _busesSection(
        tour,
        money,
        tourSummary,
        summaries,
        c,
      ),
  };
  return _TripMoneyBody.children([pills, ...children]);
}

// ─── Profit ─────────────────────────────────────────────────────────────────

List<Widget> _profitSection(
  Tour tour,
  MoneyController money,
  TourMoneySummary total,
  UgamColorSet c,
) {
  final handlers = money.handlerSummaries();
  return [
    // Operator-facing slot: settlement reminders, a note about a rate change,
    // guidance during an incident. Content only — every figure below is
    // computed from the ledger and must never come from a document.
    const ContentSlot(ContentSlots.adminMoneyTop, role: 'admin'),
    UgamEnter(
      child: _TripTotalCard(
        total: total,
        confidence: PnlConfidence.of(total, tour.status),
        c: c,
      ),
    ),
    if (handlers.isNotEmpty) ...[
      const SizedBox(height: UgamSpacing.xl),
      UgamSectionLabel(tr('trip_pnl.by_handler')),
      const SizedBox(height: UgamSpacing.md),
      for (final (i, h) in handlers.indexed)
        UgamEnter(
          index: i + 1,
          child: Padding(
            padding: const EdgeInsets.only(bottom: UgamSpacing.md),
            child: _PnlCard(
              title: _handlerName(tour, h.handlerPassengerId),
              subtitle: _busCount(h.busIds.length),
              revenueBilled: h.revenueBilled,
              collected: h.collected,
              costs: h.expensesTotal,
              income: h.income,
              detachedCash: h.detachedCash,
              detachedCashKey: 'trip_pnl.detached_cash_handler',
              netBilled: h.netBilled,
              netCollected: h.netCollected,
              c: c,
            ),
          ),
        ),
    ],
  ];
}

// ─── Dues ───────────────────────────────────────────────────────────────────

List<Widget> _duesSection(
  Tour tour,
  MoneyController money,
  TourMoneySummary summary,
  List<BusMoneySummary> summaries,
  UgamColorSet c,
) {
  final buses = tour.buses;
  final actionable = _duesBusIndexes(money, buses, summaries);
  final claims = money.pendingClaims;
  final holds = money.pendingSeatHolds;
  const eps = 0.005;
  // Said only when truly nothing is owed either way: the to-collect and
  // to-return totals are both zero and there is no claim or hold.
  final nothingDue =
      claims.isEmpty &&
      holds.isEmpty &&
      summary.totalToCollect <= eps &&
      summary.totalToReturn <= eps;

  return [
    if (claims.isNotEmpty) ...[
      UgamEnter(
        child: _UpiClaimsCard(claims: claims, tour: tour, money: money, c: c),
      ),
      const SizedBox(height: UgamSpacing.md),
    ],
    if (holds.isNotEmpty) ...[
      UgamEnter(
        index: 1,
        child: _SeatHoldsCard(holds: holds.toList(), money: money, c: c),
      ),
      const SizedBox(height: UgamSpacing.md),
    ],
    UgamEnter(
      index: 2,
      child: _ToCollectCard(summary: summary, claimCount: claims.length, c: c),
    ),
    const SizedBox(height: UgamSpacing.lg),
    if (nothingDue && actionable.isEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: UgamSpacing.lg),
        child: Center(
          child: Text(
            tr('trip_money.dues_none'),
            textAlign: TextAlign.center,
            style: UgamText.body.copyWith(color: c.ink2),
          ),
        ),
      )
    else
      for (final (n, i) in actionable.indexed)
        UgamEnter(
          index: n + 3,
          child: Padding(
            padding: EdgeInsets.zero,
            child: _BusMoneyRow(
              showDivider: n != actionable.length - 1,
              bus: buses[i],
              summary: summaries[i],
              state: money.stateForBusSummary(summaries[i]),
              onTap: () => _openBusLedger(tour, buses[i]),
              onCollect: () => _collectForBus(tour, buses[i]),
              c: c,
            ),
          ),
        ),
  ];
}

// ─── Buses ──────────────────────────────────────────────────────────────────

List<Widget> _busesSection(
  Tour tour,
  MoneyController money,
  TourMoneySummary summary,
  List<BusMoneySummary> summaries,
  UgamColorSet c,
) {
  final buses = tour.buses;
  return [
    for (var i = 0; i < buses.length; i++)
      UgamEnter(
        index: i,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: i == buses.length - 1 && !summary.hasOrphanMoney
                ? null
                : Border(bottom: BorderSide(color: c.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BusMoneyRow(
                showDivider: false,
                bus: buses[i],
                summary: summaries[i],
                state: money.stateForBusSummary(summaries[i]),
                onTap: () => _openBusLedger(tour, buses[i]),
                onCollect: () => _collectForBus(tour, buses[i]),
                c: c,
              ),
              _BusProfitFooter(
                tour: tour,
                bus: buses[i],
                summary: summaries[i],
                c: c,
              ),
            ],
          ),
        ),
      ),
    // Money sitting on a bus this tour no longer lists. It IS inside the
    // totals capsule, so without this row the per-bus figures visibly fail to
    // add up to the total.
    if (summary.hasOrphanMoney) _OrphanMoneyCard(summary: summary, c: c),
  ];
}

/// The bus's own profit (billed fares − rent − expenses) under its money row,
/// plus a plain-words note when the rent was never entered.
class _BusProfitFooter extends StatelessWidget {
  final Tour tour;
  final Bus bus;
  final BusMoneySummary summary;
  final UgamColorSet c;

  const _BusProfitFooter({
    required this.tour,
    required this.bus,
    required this.summary,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: UgamSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _NetLine(
            label: tr('trip_money.bus_profit'),
            value: summary.netBilled,
            c: c,
          ),
          const SizedBox(height: UgamSpacing.xs),
          // Rent (or "rent not set"), owner remaining, and the berth count —
          // the per-bus detail the old by-bus card and Money tab carried.
          Wrap(
            children: [
              Text(
                _busPnlSubtitle(bus, summary),
                style: UgamText.caption.copyWith(color: c.ink2),
              ),
              Text(
                ' · ${tr('tour_detail.seats_count', namedArgs: {'n': '${tour.occupiedBerthsFor(bus.id)}'})}',
                style: UgamText.caption.copyWith(color: c.ink2),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── To-collect totals ──────────────────────────────────────────────────────

/// Expected / collected / still-to-collect / pending-claims for the whole trip.
class _ToCollectCard extends StatelessWidget {
  final TourMoneySummary summary;
  final int claimCount;
  final UgamColorSet c;

  const _ToCollectCard({
    required this.summary,
    required this.claimCount,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    return UgamCard.plain(
      elev: true,
      padding: const EdgeInsets.all(UgamSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('tour_detail.money_expected'),
            style: UgamText.caption.copyWith(color: c.ink2),
          ),
          const SizedBox(height: 4),
          Text(
            Formatters.formatMoneyInr(summary.totalRevenueBilled),
            style: UgamText.tabular(UgamText.titleL.copyWith(color: c.ink)),
          ),
          const SizedBox(height: UgamSpacing.md),
          Row(
            children: [
              _MoneyStat(
                c: c,
                label: tr('tour_detail.money_collected'),
                value: Formatters.formatMoneyInr(summary.totalCollected),
                color: c.good,
              ),
              _MoneyStat(
                c: c,
                label: tr('tour_detail.money_due'),
                value: Formatters.formatMoneyInr(summary.totalToCollect),
                color: c.accent,
              ),
              _MoneyStat(
                c: c,
                label: tr('tour_detail.money_claims'),
                value: '$claimCount',
                color: c.ink2,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MoneyStat extends StatelessWidget {
  final UgamColorSet c;
  final String label;
  final String value;
  final Color color;

  const _MoneyStat({
    required this.c,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: UgamText.eyebrow.copyWith(color: color)),
          Text(
            value,
            style: UgamText.tabular(UgamText.bodyStrong.copyWith(color: c.ink)),
          ),
        ],
      ),
    );
  }
}
