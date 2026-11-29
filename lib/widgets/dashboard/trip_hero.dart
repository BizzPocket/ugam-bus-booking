import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../controllers/money_controller.dart';
import '../../controllers/tour_controller.dart';
import '../../design/ugam.dart';
import '../../models/money_summary.dart';
import '../../models/tour.dart';
import '../../models/pnl_confidence.dart';
import '../../models/tour_status.dart';
import '../../screens/create_tour_screen.dart';
import '../../screens/tour_detail_screen.dart';
import '../../screens/trip_money_screen.dart';
import '../../utils/formatters.dart';
import '../../utils/passenger_display.dart';
import '../../utils/tour_capacity.dart';
import '../cash_so_far_line.dart';

/// Dashboard hero — "both, stacked". A tour picker, then one card that reads
/// top-to-bottom: route · phase / the single most-urgent action (the only
/// accent-eligible line) / a money strip / a pax · seats-left · open footer.
/// No giant vanity figure. Loads the selected tour's money so the strip and
/// the settlement attention branch reflect live numbers.
class DashboardTripHero extends StatefulWidget {
  final UgamColorSet c;
  const DashboardTripHero({super.key, required this.c});

  @override
  State<DashboardTripHero> createState() => _DashboardTripHeroState();
}

class _DashboardTripHeroState extends State<DashboardTripHero> {
  String? _selectedId;
  String? _moneyLoadedFor;
  String? _readyRequestedFor;

  List<Tour> _upcoming(List<Tour> tours) {
    // Active (non-completed) tours, soonest departure first. We don't drop
    // already-departed tours — an agent still manages a trip up to and around
    // its run date, so the "nearest" trip stays relevant after departure.
    return tours.where((t) => t.status != TourStatus.completed).toList()
      ..sort((a, b) => a.departureDate.compareTo(b.departureDate));
  }

  /// Phase label: "Phase {step}/{total}" off the tour's lifecycle status.
  String _phaseLabel(Tour tour) => tr('dashboard.phase_step', namedArgs: {
        'step': '${tour.status.stepIndex + 1}',
        'total': '${TourStatus.totalSteps}',
      });

  /// Make sure the selected tour's money is loaded so the strip + the money
  /// settlement attention branch have live numbers. Runs post-frame to avoid
  /// mutating controller state during build.
  void _ensureMoney(String tourId) {
    if (_moneyLoadedFor == tourId) return;
    _moneyLoadedFor = tourId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Defer past the tour cold-start wave on 2G — hero money strip must not
      // open 4–7 concurrent reads against the same radio as Phase 1/2.
      Future<void>.delayed(const Duration(milliseconds: 1600), () {
        if (!Get.isRegistered<MoneyController>()) return;
        // Tour may have switched while we waited.
        if (_moneyLoadedFor != tourId) return;
        Get.find<MoneyController>().loadForTour(tourId);
      });
    });
  }

  /// Layouts deferred on 2G cold start — warm the hero tour so the seat meter
  /// upgrades from the legacy approximation to the precise grid. Once per
  /// selected tour and post-frame: this used to run inside the `Obx` on every
  /// rebuild, so a failed read re-sent itself each time the dashboard ticked.
  void _ensureReady(String tourId) {
    if (_readyRequestedFor == tourId) return;
    _readyRequestedFor = tourId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !Get.isRegistered<TourController>()) return;
      Get.find<TourController>()
          .ensureTourReadyForSeating(tourId)
          .catchError((Object _) {});
    });
  }

  /// Re-read the hero tour's money after a failed load. [_ensureMoney] latches
  /// per tour, so without this the hero kept its failure until a tour switch.
  void _retryMoney(String tourId) {
    if (!Get.isRegistered<MoneyController>()) return;
    // ignore: unawaited_futures
    Get.find<MoneyController>().loadForTour(tourId);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final tourCtrl = Get.find<TourController>();
    final money = Get.find<MoneyController>();
    return Obx(() {
      final upcoming = _upcoming(tourCtrl.tours);
      if (upcoming.isEmpty) return _emptyHero(context, c);

      final tour =
          upcoming.where((t) => t.id == _selectedId).firstOrNull ??
              upcoming.first;
      _ensureMoney(tour.id);
      _ensureReady(tour.id);
      final cap = tourCtrl.capacityFor(tour);

      // Picker merged into the hero header — the separate picker card repeated
      // the route + phase the hero already shows, costing a whole card of
      // height. The header's switch button opens the same picker sheet when
      // more than one tour is active.
      return _heroCard(context, c, tour, cap, money, upcoming);
    });
  }

  /// The "both, stacked" hero card. While the agent is still filling the bus
  /// the lower panel is a seat-fill gauge; once the tour is locked AND its
  /// departure date has arrived it flips to an inline P&L breakdown. Card tap
  /// opens the tour workspace (or the full P&L screen in P&L mode).
  Widget _heroCard(BuildContext context, UgamColorSet c, Tour tour,
      TourCapacity cap, MoneyController money, List<Tour> all) {
    final dateStr = Formatters.formatDateShort(
      tour.departureDate,
      locale: context.locale.languageCode,
    );
    final blocker = _topAction(tour, cap);
    final isReturn = tour.isReturnPhase;
    final pnl = _isPnlMode(tour);
    // Only a SUCCESSFUL read is money to show. `loadedTourId` flips to the new
    // tour before its fetch, so reading the summary on that alone painted a
    // ₹0 P&L while loading — and kept it after a failed read, for good.
    final moneyHeld = money.loadedTourId == tour.id && money.loadedOnce.value;
    final m = moneyHeld ? money.tourSummary() : null;
    final moneyFailed = !moneyHeld &&
        money.loadedTourId == tour.id &&
        money.loadFailed.value &&
        !money.isLoading.value;

    return UgamCard.plain(
      padding: const EdgeInsets.all(UgamSpacing.xl),
      onTap: () => Navigator.of(context).push(
        ugamRoute(
          builder: (_) => pnl
              ? TripMoneyScreen(tourId: tour.id)
              : TourDetailScreen(tourId: tour.id),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Line 1 — route · phase. Return-phase badges the phase warm.
          Row(
            children: [
              Expanded(
                child: Text(
                  '${tour.fromCity} → ${tour.toCity}',
                  style: UgamText.titleM.copyWith(color: c.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: UgamSpacing.sm),
              UgamReqChip(
                label: isReturn
                    ? '${tr('dashboard.leg_return')} · ${_phaseLabel(tour)}'
                    : _phaseLabel(tour),
                variant:
                    isReturn ? UgamChipVariant.warm : UgamChipVariant.neutral,
              ),
              // Switch-trip affordance — only when more than one tour is active.
              // A nested tap target inside the (also-tappable) card: taps on the
              // chevron open the picker sheet; taps elsewhere open the tour.
              if (all.length > 1) ...[
                const SizedBox(width: UgamSpacing.xs),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openPicker(context, c, all),
                  child: Semantics(
                    label: tr('dashboard.choose_trip'),
                    button: true,
                    // Invisible 44 hit box around an unchanged 20pt glyph. Was
                    // 40, so a near-miss fell through to the card's own onTap
                    // and opened the tour workspace instead of the picker.
                    // Deliberately NOT UgamIconButton: its neutral tone paints
                    // a `cardElev` disc, which would add a visible chrome
                    // element to the hero that does not exist today.
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(Icons.unfold_more_rounded,
                          size: 20, color: c.ink2),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: UgamSpacing.xs),
          Text(dateStr, style: UgamText.caption.copyWith(color: c.ink3)),
          const SizedBox(height: UgamSpacing.md),
          // Line 2 — the SINGLE most-urgent action. The one accent-eligible
          // element in the hero (accent ink when there's a live blocker).
          Text(
            blocker.label,
            style: UgamText.titleS.copyWith(
              color: blocker.urgent ? c.accent : c.ink2,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: UgamSpacing.md),
          Container(height: 1, color: c.border),
          const SizedBox(height: UgamSpacing.md),
          // Lower panel: seat-fill gauge while filling, inline P&L once the
          // tour is locked and its departure date has arrived.
          if (pnl && moneyFailed)
            _moneyFailedLine(c, tour)
          else if (pnl)
            _pnlBreakdown(c, m, tour)
          else
            _seatGauge(c, tour, Get.find<TourController>().seatMeterFor(tour)),
          const SizedBox(height: UgamSpacing.md),
          // Footer — pax + open affordance.
          Row(
            children: [
              Text(
                tr('dashboard.pax',
                    namedArgs: {'count': '${tour.passengerCount}'}),
                style: UgamText.caption.copyWith(color: c.ink2),
              ),
              const Spacer(),
              // Name the tap's destination — the same card opens the full P&L
              // screen in P&L mode and the tour workspace otherwise, so the
              // footer says which before the finger commits.
              Text(
                pnl ? tr('dashboard.view_pnl') : tr('dashboard.open_trip'),
                style: UgamText.caption.copyWith(color: c.ink2),
              ),
              const SizedBox(width: UgamSpacing.xs),
              Icon(Icons.chevron_right_rounded, size: 20, color: c.ink2),
            ],
          ),
        ],
      ),
    );
  }

  /// P&L mode = the tour is locked AND its departure date has arrived (today or
  /// earlier). Before that, the agent is still filling the bus, so the hero
  /// stays operational.
  bool _isPnlMode(Tour tour) {
    if (tour.status != TourStatus.locked) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dep = DateTime(
        tour.departureDate.year, tour.departureDate.month,
        tour.departureDate.day);
    return !dep.isAfter(today);
  }

  /// Seat-fill gauge + people: the two-leg whole-seat capacity meter (Going /
  /// Return, each "placed / cap" + free), and how many passengers are
  /// waitlisted (left behind). No money here — the filling phase is about
  /// seats, not P&L.
  Widget _seatGauge(UgamColorSet c, Tour tour, SeatMeter meter) {
    if (!meter.hasBuses) {
      return Text(tr('dashboard.no_bus_added'),
          style: UgamText.caption.copyWith(color: c.ink3));
    }
    final behind = tour.passengers.where((p) => p.isWaitlisted).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UgamCapacityMeter.seats(meter, density: UgamMeterDensity.hero),
        if (behind > 0) ...[
          const SizedBox(height: UgamSpacing.sm),
          Row(
            children: [
              Icon(Icons.person_off_rounded, size: 14, color: c.warm),
              const SizedBox(width: UgamSpacing.xs),
              Flexible(
                child: Text(
                  tr('dashboard.left_behind', namedArgs: {'n': '$behind'}),
                  style: UgamText.caption.copyWith(color: c.warm),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// Net label for the inline P&L — a projected net is named as one so the
  /// dashboard never reports a forecast as money the trip has made.
  String _netLabel(bool isProfit, PnlConfidence confidence) {
    if (isProfit) {
      return confidence.isProjected
          ? tr('trip_pnl.net_projected')
          : tr('trip_pnl.net_profit');
    }
    return confidence.isProjected
        ? tr('trip_pnl.net_projected_loss')
        : tr('trip_pnl.net_loss');
  }

  /// Inline P&L: revenue / costs (/ income), the trip profit (billed) and the
  /// cash so far beneath it — the same [TripPnl] pair the Trip P&L screen, the
  /// money board and Finance print, so they agree.
  Widget _pnlBreakdown(UgamColorSet c, TourMoneySummary? m, Tour tour) {
    if (m == null) {
      // Money still loading — hold the three P&L lines' shape with a skeleton
      // instead of a bare "—" that reads as "no money on this trip".
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UgamSkeleton(height: 16, radius: 4),
          SizedBox(height: UgamSpacing.sm),
          UgamSkeleton(height: 16, radius: 4),
          SizedBox(height: UgamSpacing.sm),
          UgamSkeleton(height: 22, radius: 4),
        ],
      );
    }
    final profit = m.totalNetBilled;
    final isProfit = profit >= 0;
    final confidence = PnlConfidence.of(m, tour.status);
    // Same rule the Trip P&L hero and the money-board card apply: green means
    // a settled result, so a forecast or a cost-incomplete figure stays ink.
    final tone = !isProfit
        ? c.danger
        : (confidence.isProvisional ? c.ink : c.good);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _pnlLine(c, tr('trip_pnl.revenue'),
            Formatters.formatMoneyInr(m.totalRevenueBilled), c.ink),
        const SizedBox(height: UgamSpacing.sm),
        _pnlLine(c, tr('trip_pnl.costs'),
            Formatters.formatMoneyInr(m.totalExpenses), c.warm),
        if (m.totalIncome != 0) ...[
          const SizedBox(height: UgamSpacing.sm),
          _pnlLine(c, tr('bus_money.stat_income'),
              Formatters.formatMoneyInr(m.totalIncome), c.ink2),
        ],
        if (confidence.costsIncomplete) ...[
          const SizedBox(height: UgamSpacing.sm),
          UgamCaveat(
            message: m.busesMissingRent == 1
                ? tr('trip_pnl.rent_missing_one')
                : tr(
                    'trip_pnl.rent_missing_many',
                    namedArgs: {'n': '${m.busesMissingRent}'},
                  ),
          ),
        ],
        const SizedBox(height: UgamSpacing.md),
        Container(height: 1, color: c.border),
        const SizedBox(height: UgamSpacing.md),
        Row(
          children: [
            Expanded(
              child: Text(
                _netLabel(isProfit, confidence),
                style: UgamText.micro.copyWith(color: c.ink3),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: UgamSpacing.sm),
            Flexible(
              child: UgamCountText(
                value: profit.abs(),
                format: Formatters.formatMoneyInr,
                style: UgamText.tabular(UgamText.numXl.copyWith(color: tone)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        // The second of the trip's two figures ([TripPnl.cashSoFar]) — the
        // same number the money board, the Trip P&L and Finance print for it.
        const SizedBox(height: UgamSpacing.xs),
        Align(
          alignment: Alignment.centerRight,
          child: CashSoFarLine(value: m.totalNet),
        ),
      ],
    );
  }

  /// The P&L panel when the money read failed: say so and offer the retry,
  /// instead of a ₹0 revenue / ₹0 profit that reads as "this trip made nothing".
  Widget _moneyFailedLine(UgamColorSet c, Tour tour) {
    return Row(
      children: [
        Icon(Icons.cloud_off_rounded, size: 16, color: c.ink3),
        const SizedBox(width: UgamSpacing.sm),
        Expanded(
          child: Text(
            tr('errors.load_failed'),
            style: UgamText.caption.copyWith(color: c.ink2),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: UgamSpacing.sm),
        UgamButton(
          label: tr('actions.retry'),
          icon: Icons.refresh_rounded,
          kind: UgamButtonKind.ghost,
          onPressed: () => _retryMoney(tour.id),
        ),
      ],
    );
  }

  Widget _pnlLine(UgamColorSet c, String label, String value, Color tone) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: UgamText.caption.copyWith(color: c.ink2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: UgamSpacing.sm),
        Text(value,
            style: UgamText.tabular(UgamText.bodyStrong.copyWith(color: tone))),
      ],
    );
  }

  /// The single most-urgent action label for the hero line, derived from the
  /// same priority order as [DashboardScreen]'s attention list. `urgent` marks
  /// whether it's a live blocker (accent-eligible) vs an on-track affirmation.
  _HeroAction _topAction(Tour tour, TourCapacity cap) {
    final money = Get.find<MoneyController>();
    if (money.loadedTourId == tour.id) {
      final m = money.tourSummary();
      if (m.totalOutstandingHandover > 0.005) {
        final amount = Formatters.formatMoneyInr(m.totalOutstandingHandover);
        final handler = tour.handler?.displayName;
        return _HeroAction(
          handler != null && handler.isNotEmpty
              ? tr('dashboard.settle_from_handler',
                  namedArgs: {'amount': amount, 'handler': handler})
              : tr('dashboard.settle_amount', namedArgs: {'amount': amount}),
          urgent: true,
        );
      }
    }
    // A rider told about a seat that was then taken back. Ranked above the
    // seating branches on purpose: the removal ALSO makes their berths
    // unassigned, so `needsDecision` / `pendingSeatsToAssign` below would
    // answer "1 seat unassigned" and the stale-notification check further down
    // could never be reached for a withdrawal. Re-seating them does not undo
    // the wrong seat number already in their hand.
    if (tour.status == TourStatus.locked) {
      final stranded =
          tour.passengers.where((p) => p.seatsRemovedSinceNotified).length;
      if (stranded > 0) {
        return _HeroAction(
          tr('dashboard.attention_seat_removed',
              namedArgs: {'n': '$stranded'}),
          urgent: true,
        );
      }
    }
    if (tour.passengers.isNotEmpty && tour.buses.isEmpty) {
      return _HeroAction(
        tr('dashboard.attention_no_bus',
            namedArgs: {'n': '${tour.passengers.length}'}),
        urgent: true,
      );
    }
    if (tour.buses.isNotEmpty && cap.needsDecision > 0) {
      return _HeroAction(
        tr('dashboard.attention_seating_decisions',
            namedArgs: {'n': '${cap.needsDecision}'}),
        urgent: true,
      );
    }
    if (tour.buses.isNotEmpty && tour.pendingSeatsToAssign > 0) {
      return _HeroAction(
        tr('dashboard.attention_unassigned',
            namedArgs: {'n': '${tour.pendingSeatsToAssign}'}),
        urgent: true,
      );
    }
    // Locked tours: never claim "ready to lock". Surface re-notify first.
    // Asks the canonical [Passenger.notifiedSeatsAreStale] instead of the old
    // `assignedSeats.isNotEmpty && seatsChangedSinceNotified`, whose first half
    // was redundant and whose effect was to hide withdrawn-seat riders.
    // Withdrawals are answered by the higher-ranked block above, so this count
    // is seat MOVES only and its "seat change(s)" copy stays true.
    if (tour.status == TourStatus.locked) {
      final changed =
          tour.passengers.where((p) => p.notifiedSeatsAreStale).length;
      if (changed > 0) {
        return _HeroAction(
          tr('dashboard.attention_renotify', namedArgs: {'n': '$changed'}),
          urgent: true,
        );
      }
      return _HeroAction(tour.status.displayName, urgent: false);
    }
    if (tour.allSeatsAssigned && tour.handlerId == null) {
      return _HeroAction(tr('dashboard.attention_pick_handler'), urgent: true);
    }
    if (tour.allSeatsAssigned && tour.handlerId != null) {
      return _HeroAction(tr('dashboard.attention_ready_lock'), urgent: true);
    }
    // Nothing blocking — restate the phase, neutrally.
    return _HeroAction(tour.status.displayName, urgent: false);
  }

  Widget _emptyHero(BuildContext context, UgamColorSet c) {
    return UgamCard.plain(
      padding: const EdgeInsets.all(UgamSpacing.xl),
      child: Column(
        children: [
          Icon(Icons.explore_rounded, size: 30, color: c.ink3),
          const SizedBox(height: UgamSpacing.md),
          Text(tr('dashboard.no_upcoming_trips'),
              style: UgamText.titleM.copyWith(color: c.ink)),
          const SizedBox(height: UgamSpacing.lg),
          UgamCTA(
            label: tr('tours.empty.cta'),
            leadingIcon: Icons.add_rounded,
            onPressed: () => Navigator.of(context).push(
              ugamRoute(builder: (_) => const CreateTourScreen()),
            ),
          ),
        ],
      ),
    );
  }

  void _openPicker(BuildContext context, UgamColorSet c, List<Tour> all) {
    UgamSheet.show<void>(
      context,
      title: tr('dashboard.choose_trip'),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in all) ...[
            _PickerRow(
              tour: t,
              c: c,
              onTap: () {
                setState(() => _selectedId = t.id);
                Navigator.of(ctx).pop();
              },
            ),
            const SizedBox(height: UgamSpacing.sm),
          ],
        ],
      ),
    );
  }
}

/// The hero's single-action line: its text + whether it's a live blocker.
class _HeroAction {
  final String label;
  final bool urgent;
  const _HeroAction(this.label, {required this.urgent});
}

/// One row in the tour picker sheet — route, title + lifecycle step, and the
/// passenger count.
class _PickerRow extends StatelessWidget {
  final Tour tour;
  final UgamColorSet c;
  final VoidCallback onTap;
  const _PickerRow({required this.tour, required this.c, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final phase = tr('dashboard.picker_phase_suffix', namedArgs: {
      'step': '${tour.status.stepIndex + 1}',
      'total': '${TourStatus.totalSteps}',
    });
    return UgamCard.plain(
      elev: true,
      padding: const EdgeInsets.all(UgamSpacing.md),
      radius: UgamRadius.row,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${tour.fromCity} → ${tour.toCity}',
                    style: UgamText.titleS.copyWith(color: c.ink),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('${tour.title} $phase',
                    style: UgamText.caption.copyWith(color: c.ink3),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: UgamSpacing.sm),
          UgamReqChip(
            label: tr('dashboard.pax',
                namedArgs: {'count': '${tour.passengerCount}'}),
            variant: UgamChipVariant.neutral,
          ),
        ],
      ),
    );
  }
}
