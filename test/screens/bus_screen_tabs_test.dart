import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:occubusbooking/controllers/money_controller.dart';
import 'package:occubusbooking/design/ugam.dart';
import 'package:occubusbooking/models/bus_details.dart';
import 'package:occubusbooking/models/bus_type.dart';
import 'package:occubusbooking/models/passenger.dart';
import 'package:occubusbooking/models/seat_assignment.dart';
import 'package:occubusbooking/models/seat_layout.dart';
import 'package:occubusbooking/models/tour.dart';
import 'package:occubusbooking/screens/bus_screen.dart';
import 'package:occubusbooking/widgets/money_loading_skeleton.dart';

/// No-op load so the screen's post-frame init never touches SyncService; the
/// test seeds the money obs lists directly. [refreshForTour] is likewise
/// overridden (rather than left to the real implementation, which calls
/// `Get.find<SyncService>()`) so pull-to-refresh wiring can be asserted
/// without standing up a fake SyncService.
class _FakeMoneyController extends MoneyController {
  /// The screens skeleton figures unless the controller holds THEIR tour.
  String? reportLoadedTourId = 't1';

  @override
  String? get loadedTourId => reportLoadedTourId;

  bool refreshedCalled = false;
  String? refreshedTourId;
  final List<String> loads = [];

  @override
  Future<void> loadForTour(String tourId) async {
    loads.add(tourId);
  }

  @override
  Future<void> refreshForTour(String tourId) async {
    refreshedCalled = true;
    refreshedTourId = tourId;
  }
}

Bus _bus() => Bus(
  id: 'b1',
  name: 'Vantara',
  busType: 'Sleeper',
  layout: BusLayout.generate(busType: BusType.sleeper, totalSeats: 30),
);

Passenger _passenger() => Passenger(
  tourId: 't1',
  name: 'Riya Shah',
  phone: '9876543210',
  assignedSeats: const [SeatAssignment(busId: 'b1', seatId: 'A1')],
);

Tour _tour() => Tour(
  id: 't1',
  title: 'Dwarka Yatra',
  fromCity: 'Surat',
  toCity: 'Dwarka',
  departureDate: DateTime(2026, 7, 1),
  pricePerSeat: 1200,
  buses: [_bus()],
  passengers: [_passenger()],
);

Widget _harness() => GetMaterialApp(
  theme: ThemeData(brightness: Brightness.dark),
  home: BusScreen(tour: _tour(), bus: _bus(), initialTab: BusTab.ledger),
);

void main() {
  tearDown(Get.reset);

  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  // tr() renders raw keys under test, so tab pills and the roster summary
  // are found by their keys.
  testWidgets('Riders pill switches Ledger to the roster and back', (
    tester,
  ) async {
    useTallSurface(tester);
    final money = _FakeMoneyController();
    Get.put<MoneyController>(money);
    money.loadedOnce.value = true;

    await tester.pumpWidget(_harness());
    await tester.pump();

    // Ledger is active: its cockpit shows, the roster does not.
    expect(find.text('bus_money.section_expenses'), findsOneWidget);
    expect(find.text('Riya Shah'), findsNothing);
    expect(find.text('collection.collected'), findsNothing);

    await tester.tap(find.text('bus_screen.tab_riders'));
    await tester.pump();
    await tester.pump();

    expect(find.text('collection.collected'), findsOneWidget);
    expect(find.text('Riya Shah'), findsOneWidget);
    expect(find.text('bus_money.section_expenses'), findsNothing);

    await tester.tap(find.text('bus_screen.tab_ledger'));
    await tester.pump();
    await tester.pump();

    expect(find.text('bus_money.section_expenses'), findsOneWidget);
    expect(find.text('collection.collected'), findsNothing);
  });

  testWidgets('tab round trips load the tour once and keep the Riders filter', (
    tester,
  ) async {
    useTallSurface(tester);
    final money = _FakeMoneyController();
    Get.put<MoneyController>(money);
    money.loadedOnce.value = true;

    await tester.pumpWidget(_harness());
    await tester.pump();
    expect(money.loads, ['t1']);

    // Ledger -> Riders -> pick the To-collect filter.
    await tester.tap(find.text('bus_screen.tab_riders'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('collection.filter_to_collect').last);
    await tester.pump();

    int ridersFilter() => tester
        .widgetList<UgamTabPills>(find.byType(UgamTabPills))
        .firstWhere((p) => p.items.first.label == 'collection.filter_all')
        .currentIndex;
    expect(ridersFilter(), 2);

    // Riders -> Ledger -> Riders: same State, same filter, no extra load.
    await tester.tap(find.text('bus_screen.tab_ledger'));
    await tester.pump();
    await tester.pump();
    expect(find.text('bus_money.section_expenses'), findsOneWidget);
    await tester.tap(find.text('bus_screen.tab_riders'));
    await tester.pump();
    await tester.pump();

    expect(ridersFilter(), 2);
    expect(money.loads, ['t1'], reason: 'one load for the whole screen');
  });

  testWidgets(
    'another tour displacing the controller: skeleton, no figures, ONE reload',
    (tester) async {
      useTallSurface(tester);
      final money = _FakeMoneyController();
      Get.put<MoneyController>(money);
      money.loadedOnce.value = true;
      money.reportLoadedTourId = 'other';

      await tester.pumpWidget(_harness());
      await tester.pump();
      expect(money.loads, ['t1']);

      // Figures belong to 'other': neither tab may paint them.
      expect(find.byType(MoneyLoadingSkeleton), findsOneWidget);
      expect(find.text('bus_money.section_expenses'), findsNothing);

      // The displacing load settles (flag flips true then false).
      money.isLoading.value = true;
      await tester.pump();
      money.isLoading.value = false;
      await tester.pump();
      await tester.pump();
      expect(money.loads, ['t1', 't1']);

      // Still displaced and idle, but no further flag change: no more loads.
      await tester.pump();
      expect(money.loads, ['t1', 't1']);

      // Once the controller holds this tour again the figures return.
      money.reportLoadedTourId = 't1';
      money.isLoading.value = true;
      await tester.pump();
      money.isLoading.value = false;
      await tester.pump();
      await tester.pump();
      expect(find.byType(MoneyLoadingSkeleton), findsNothing);
      expect(find.text('bus_money.section_expenses'), findsOneWidget);
      expect(money.loads, ['t1', 't1']);
    },
  );
}
