import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../controllers/money_controller.dart';
import '../../controllers/tour_controller.dart';
import '../../design/ugam.dart';
import '../../models/tour.dart';
import '../../screens/trip_money_screen.dart';

/// Money tab — the same Profit / Dues / Buses view the standalone
/// [TripMoneyScreen] shows, embedded as a sliver. The sticky totals capsule is
/// raised by Tour detail's bottom action ([TripMoneyTotalsBar]).
class TourMoneyTab extends StatefulWidget {
  final Tour tour;
  final UgamColorSet c;

  const TourMoneyTab({super.key, required this.tour, required this.c});

  @override
  State<TourMoneyTab> createState() => _TourMoneyTabState();
}

class _TourMoneyTabState extends State<TourMoneyTab> {
  TripMoneySection _section = TripMoneySection.profit;

  @override
  void initState() {
    super.initState();
    if (Get.isRegistered<MoneyController>()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Tour detail hydrates on open; this joins the in-flight request and
        // covers a tab mounted before it lands.
        if (Get.isRegistered<TourController>()) {
          // ignore: unawaited_futures
          Get.find<TourController>()
              .ensureTourHydrated(widget.tour.id)
              .catchError((_) {});
        }
        Get.find<MoneyController>().loadForTour(widget.tour.id);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<MoneyController>() ||
        !Get.isRegistered<TourController>()) {
      return SliverToBoxAdapter(
        child: UgamEmpty(
          icon: Icons.account_balance_wallet_outlined,
          title: tr('tour_detail.money_empty_title'),
          body: tr('tour_detail.money_empty_body'),
        ),
      );
    }
    return SliverTripMoneyView(
      tourId: widget.tour.id,
      section: _section,
      onSectionChanged: (s) => setState(() => _section = s),
    );
  }
}
