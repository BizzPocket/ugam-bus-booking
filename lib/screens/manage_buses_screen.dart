import 'package:flutter/widgets.dart';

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
