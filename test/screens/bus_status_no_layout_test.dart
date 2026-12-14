import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:occubusbooking/controllers/tour_controller.dart';
import 'package:occubusbooking/design/ugam.dart';
import 'package:occubusbooking/models/bus_details.dart';
import 'package:occubusbooking/models/passenger.dart';
import 'package:occubusbooking/models/request_line.dart';
import 'package:occubusbooking/models/seat_assignment.dart';
import 'package:occubusbooking/models/seat_type.dart';
import 'package:occubusbooking/models/tour.dart';
import 'package:occubusbooking/screens/bus_status_screen.dart';

/// The Charts tab used to be the only screen that could repair or build a
/// missing seat map. Now BusStatusScreen does, with the product rule intact: a
/// bus with riders seated has LOST its layout and is only ever offered
/// "Restore" (building a new one renumbers every seat and unassigns them).
class _FakeTourController extends TourController {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> ensureTourReadyForSeating(String tourId) async {}

  bool loaded = true;

  @override
  bool layoutsLoadedFor(String tourId) => loaded;
}

Tour _tour({required int seated, bool withLines = true}) => Tour(
      id: 't1',
      title: 'Test Yatra',
      fromCity: 'Surat',
      toCity: 'Dwarka',
      departureDate: DateTime(2026, 7, 1),
      pricePerSeat: 1200,
      buses: [Bus(id: 'b1', name: 'Bus 1', busType: 'Sleeper')],
      passengers: [
        for (var i = 0; i < seated; i++)
          Passenger(
            id: 'p$i',
            tourId: 't1',
            name: 'Rider $i',
            phone: '+91900000000$i',
            requestLines: withLines
                ? [RequestLine(seatType: SeatType.singleSofa, qty: 1)]
                : const [],
            assignedSeats: [SeatAssignment(busId: 'b1', seatId: 'S$i')],
          ),
      ],
    );

Future<void> _pump(WidgetTester tester, Tour tour,
    {bool loaded = true}) async {
  final ctrl = _FakeTourController()..loaded = loaded;
  Get.put<TourController>(ctrl);
  ctrl.tours.assignAll([tour]);
  await tester.binding.setSurfaceSize(const Size(1200, 2600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(GetMaterialApp(
    theme: ThemeData(brightness: Brightness.dark),
    home: const BusStatusScreen(tourId: 't1', busId: 'b1'),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  tearDown(Get.reset);

  testWidgets('layout lost with riders seated: Restore, never Create',
      (tester) async {
    await _pump(tester, _tour(seated: 3));
    expect(find.text('charts.recover_layout'), findsOneWidget);
    expect(find.text('charts.create_layout'), findsNothing);
  });

  testWidgets('no layout and nobody seated: Build', (tester) async {
    await _pump(tester, _tour(seated: 0));
    expect(find.text('charts.create_layout'), findsOneWidget);
    expect(find.text('charts.recover_layout'), findsNothing);
  });

  testWidgets('seated rider with empty request lines: still Restore',
      (tester) async {
    await _pump(tester, _tour(seated: 1, withLines: false));
    expect(find.text('charts.recover_layout'), findsOneWidget);
    expect(find.text('charts.create_layout'), findsNothing);
  });

  testWidgets('layouts not loaded yet: loading state, neither button',
      (tester) async {
    await _pump(tester, _tour(seated: 0), loaded: false);
    expect(find.text('charts.recover_layout'), findsNothing);
    expect(find.text('charts.create_layout'), findsNothing);
    expect(find.byType(UgamSkeleton), findsWidgets);
  });
}
