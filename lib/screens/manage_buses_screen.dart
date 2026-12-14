import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../design/ugam_route.dart';
import 'tour_detail_screen.dart';

/// Compatibility shim: bus management now lives in Tour detail's Buses tab.
/// The seating screens still push this entry point, so it opens the trip's
/// detail screen on that tab instead of showing a second bus list.
class ManageBusesScreen extends StatelessWidget {
  final String tourId;

  const ManageBusesScreen({super.key, required this.tourId});

  @override
  Widget build(BuildContext context) =>
      TourDetailScreen(tourId: tourId, initialTab: TourDetailTab.buses);
}

/// Open the trip's Buses tab from a seating screen.
///
/// Those screens are usually reached FROM this trip's Tour detail, so pushing
/// another Tour detail stacks a duplicate on every tap. If one for [tourId] is
/// already in the navigator we would push into, go back to it and select its
/// Buses tab; otherwise push a new one exactly as the call sites used to.
///
/// [rootNavigator] true (the default) matches the `Get.to` call sites; false
/// matches the screens that push into their own nested navigator.
Future<void> openTripBuses(
  BuildContext context,
  String tourId, {
  bool rootNavigator = true,
}) async {
  final navigator = Navigator.of(context, rootNavigator: rootNavigator);
  final reused = TourDetailScreen.popBackAndSelect(
    tourId: tourId,
    navigator: navigator,
    tab: TourDetailTab.buses,
  );
  if (reused) return;
  if (rootNavigator) {
    await Get.to(() => ManageBusesScreen(tourId: tourId));
  } else {
    await navigator.push(
      ugamRoute(builder: (context) => ManageBusesScreen(tourId: tourId)),
    );
  }
}
