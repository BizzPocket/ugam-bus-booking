import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../components/content_block_view.dart';
import '../controllers/money_controller.dart';
import '../controllers/tour_controller.dart';
import '../design/ugam.dart';
import '../models/bus_details.dart';
import '../models/money_summary.dart';
import '../models/payment_claim.dart';
import '../models/pnl_confidence.dart';
import '../models/tour.dart';
import '../services/chart_hold_status.dart';
import '../utils/app_nav.dart';
import '../utils/app_snackbar.dart';
import '../utils/formatters.dart';
import '../utils/in_flight.dart';
import '../widgets/money_loading_skeleton.dart';
import 'add_bus_screen.dart';
import 'bus_screen.dart';
import 'tour_detail_screen.dart';

part 'trip_money/bus_money_row.dart';
part 'trip_money/money_cards.dart';
part 'trip_money/sections.dart';
part 'trip_money/totals_capsule.dart';
part 'trip_money/trip_pnl_cards.dart';

/// The three questions a trip's money answers, one section each.
enum TripMoneySection { profit, dues, buses }

/// TRIP MONEY — the one home for a trip's money.
///
/// * Profit: did the trip make money (trip net + per-handler breakdown);
/// * Dues: what is still to collect / settle (UPI claims, seat holds, the
///   to-collect totals and the buses that need action);
/// * Buses: every bus's money row with its own profit underneath.
///
/// Read-only over [MoneyController]'s aggregation helpers. [TripMoneyView] and
/// [SliverTripMoneyView] are the same content in a box and a sliver (Tour
/// detail's Money tab embeds the sliver); [TripMoneyTotalsBar] is the sticky
/// tour-totals capsule both hosts pin at the bottom.
class TripMoneyScreen extends StatefulWidget {
  final String tourId;
  final TripMoneySection initialSection;

  /// Shows an app-bar action that opens the full Tour detail for this trip
  /// (seat history, passengers, activity). Set by entry points that used to
  /// land on Tour detail, e.g. the Finance report.
  final bool showTripDetailsLink;

  const TripMoneyScreen({
    super.key,
    required this.tourId,
    this.initialSection = TripMoneySection.profit,
    this.showTripDetailsLink = false,
  });

  @override
  State<TripMoneyScreen> createState() => _TripMoneyScreenState();
}

class _TripMoneyScreenState extends State<TripMoneyScreen> {
  late TripMoneySection _section = widget.initialSection;
  Worker? _loadingWorker;
  bool _reloadInFlight = false;

  /// Another surface (e.g. the dashboard hero's delayed load) can switch the
  /// controller to a different tour after this screen opened, which would pin
  /// the skeleton forever. When that happens and we are the visible route,
  /// load this tour again. Guarded by [_reloadInFlight]; it only reacts to the
  /// load flag settling, so it cannot loop.
  void _reloadIfDisplaced() {
    if (!mounted || _reloadInFlight) return;
    final money = Get.find<MoneyController>();
    if (money.isLoading.value || money.loadedTourId == widget.tourId) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _reloadInFlight = true;
    money.loadForTour(widget.tourId).catchError((_) {}).whenComplete(() {
      _reloadInFlight = false;
    });
  }

  @override
  void dispose() {
    _loadingWorker?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (Get.isRegistered<MoneyController>()) {
      _loadingWorker = ever<bool>(
        Get.find<MoneyController>().isLoading,
        (_) => WidgetsBinding.instance.addPostFrameCallback(
          (_) => _reloadIfDisplaced(),
        ),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // An archived tour opens with an empty roster; hydrate it alongside the
      // money read so the figures are never computed over a half-loaded trip.
      if (Get.isRegistered<TourController>()) {
        // ignore: unawaited_futures
        Get.find<TourController>()
            .ensureTourHydrated(widget.tourId)
            .catchError((_) {});
      }
      _reloadInFlight = true;
      Get.find<MoneyController>()
          .loadForTour(widget.tourId)
          .catchError((_) {})
          .whenComplete(() => _reloadInFlight = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tours = Get.find<TourController>();
    return UgamScaffold(
      body: UgamEnterScope(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Obx(() {
                final title = tours.getTour(widget.tourId)?.title ?? '';
                // The tour title is USER data and can be long in Gujarati; the
                // fixed screen name takes the title slot and the tour name
                // drops to the (roomier) subtitle.
                return UgamAppBar(
                  title: tr('trip_money.title'),
                  subtitle: title.isEmpty ? null : title,
                  actions: [
                    if (widget.showTripDetailsLink)
                      UgamAppBarAction(
                        icon: Icons.info_outline_rounded,
                        tooltip: tr('trip_money.open_trip'),
                        onTap: () => Get.to(
                          () => TourDetailScreen(tourId: widget.tourId),
                          transition: Transition.cupertino,
                        ),
                      ),
                  ],
                );
              }),
              Expanded(
                child: TripMoneyView(
                  tourId: widget.tourId,
                  section: _section,
                  onSectionChanged: (s) => setState(() => _section = s),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: TripMoneyTotalsBar(tourId: widget.tourId),
    );
  }
}

/// Box form of the trip-money content: pull-to-refresh + list.
class TripMoneyView extends StatelessWidget {
  final String tourId;
  final TripMoneySection section;
  final ValueChanged<TripMoneySection> onSectionChanged;

  const TripMoneyView({
    super.key,
    required this.tourId,
    required this.section,
    required this.onSectionChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = UgamColors.of(context);
    return Obx(() {
      final body = _tripMoneyBody(
        context,
        tourId: tourId,
        section: section,
        onSectionChanged: onSectionChanged,
        sliver: false,
      );
      final state = body.state;
      if (state != null) {
        // Scrollable inside the indicator so a stuck skeleton / error can be
        // pulled to refresh. Nested scrollables (the skeleton list) also count.
        return RefreshIndicator(
          color: c.ink2,
          notificationPredicate: (_) => true,
          onRefresh: () => Get.find<MoneyController>().refreshForTour(tourId),
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              child: SizedBox(height: box.maxHeight, child: state),
            ),
          ),
        );
      }
      return RefreshIndicator(
        // Chrome, not ownership — the pull spinner is neutral ink2 everywhere.
        color: c.ink2,
        onRefresh: () => Get.find<MoneyController>().refreshForTour(tourId),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            UgamSpacing.gutter,
            UgamSpacing.sm,
            UgamSpacing.gutter,
            UgamSpacing.xxl,
          ),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: body.children,
        ),
      );
    });
  }
}

/// Sliver form of the same content, for hosts that already own the scroll view
/// and its gutter padding (Tour detail's Money tab).
class SliverTripMoneyView extends StatelessWidget {
  final String tourId;
  final TripMoneySection section;
  final ValueChanged<TripMoneySection> onSectionChanged;

  const SliverTripMoneyView({
    super.key,
    required this.tourId,
    required this.section,
    required this.onSectionChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final body = _tripMoneyBody(
        context,
        tourId: tourId,
        section: section,
        onSectionChanged: onSectionChanged,
        sliver: true,
      );
      final state = body.state;
      if (state != null) return SliverToBoxAdapter(child: state);
      return SliverList(
        delegate: SliverChildListDelegate.fixed(body.children),
      );
    });
  }
}

/// The sticky tour-totals capsule. Hidden whenever it would contradict what
/// the body shows: no tour, no buses, a failed load, or figures not yet
/// loaded for THIS tour.
class TripMoneyTotalsBar extends StatelessWidget {
  final String tourId;

  const TripMoneyTotalsBar({super.key, required this.tourId});

  @override
  Widget build(BuildContext context) {
    final c = UgamColors.of(context);
    // Checked outside the Obx: an Obx that reads no observable is an error.
    if (!Get.isRegistered<MoneyController>() ||
        !Get.isRegistered<TourController>()) {
      return const SizedBox.shrink();
    }
    return Obx(() {
      final money = Get.find<MoneyController>();
      final tours = Get.find<TourController>();
      final tour = tours.getTour(tourId);
      final loading = money.isLoading.value;
      final loaded = money.loadedOnce.value;
      if (tour == null ||
          tour.buses.isEmpty ||
          _showLoadError(money) ||
          loading && !loaded ||
          !loaded ||
          money.loadedTourId != tourId ||
          tours.rosterStateOf(tourId) != TourRosterState.ready) {
        return const SizedBox.shrink();
      }
      return _TotalsCapsule(summary: money.tourSummary(), c: c);
    });
  }
}
