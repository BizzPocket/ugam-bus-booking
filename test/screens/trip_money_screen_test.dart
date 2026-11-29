import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:occubusbooking/controllers/money_controller.dart';
import 'package:occubusbooking/controllers/tour_controller.dart';
import 'package:occubusbooking/models/bus_details.dart';
import 'package:occubusbooking/models/bus_type.dart';
import 'package:occubusbooking/models/collection.dart';
import 'package:occubusbooking/models/seat_layout.dart';
import 'package:occubusbooking/models/tour.dart';
import 'package:occubusbooking/screens/trip_money_screen.dart';

/// `tr()` renders raw keys here (EasyLocalization is not initialised).

class _FakeTourController extends TourController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _FakeMoneyController extends MoneyController {
  String? fakeLoadedTourId;

  @override
  String? get loadedTourId => fakeLoadedTourId;

  @override
  Future<void> loadForTour(String tourId) async {}
}

Tour _tour(String id) => Tour(
  id: id,
  title: 'Trip $id',
  fromCity: 'Surat',
  toCity: 'Dwarka',
  departureDate: DateTime(2026, 7, 1),
  pricePerSeat: 1200,
  buses: [
    Bus(
      id: 'b-$id',
      name: 'Bus $id',
      busType: 'Sleeper',
      layout: BusLayout.generate(busType: BusType.sleeper, totalSeats: 30),
    ),
  ],
);

_FakeMoneyController _setUp({required String loaded}) {
  final tours = Get.put<TourController>(_FakeTourController());
  tours.tours.assignAll([_tour('tA'), _tour('tB')]);
  final money = _FakeMoneyController()..fakeLoadedTourId = loaded;
  money.loadedOnce.value = true;
  money.collections.assignAll([
    Collection(
      tourId: 'tA',
      busId: 'b-tA',
      passengerId: 'p1',
      seatId: 'A1',
      amountDue: 4321,
      amountReceived: 1000,
    ),
  ]);
  Get.put<MoneyController>(money);
  return money;
}

Widget _app(String tourId) => GetMaterialApp(
  theme: ThemeData(brightness: Brightness.dark),
  home: TripMoneyScreen(tourId: tourId),
);

void main() {
  tearDown(Get.reset);

  void tallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('opens on Profit with the trip-profit headline', (tester) async {
    tallSurface(tester);
    _setUp(loaded: 'tA');

    await tester.pumpWidget(_app('tA'));
    await tester.pump();

    // Nothing is collected-in-full yet, so the headline is the projected form
    // (or plain profit/loss); exactly one trip-total headline is on screen.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Text &&
            RegExp(
              r'^trip_pnl\.net_(profit|projected|loss|projected_loss)$',
            ).hasMatch(w.data ?? ''),
      ),
      findsOneWidget,
    );
    // The Dues-only and Buses-only content is not on screen.
    expect(find.byKey(const ValueKey('bus-money-row-b-tA')), findsNothing);
    expect(find.text('tour_detail.money_expected'), findsNothing);
  });

  testWidgets('Dues shows the to-collect card; Buses shows the row + profit', (
    tester,
  ) async {
    tallSurface(tester);
    _setUp(loaded: 'tA');

    await tester.pumpWidget(_app('tA'));
    await tester.pump();

    await tester.tap(find.text('trip_money.section_dues'));
    await tester.pump();
    expect(find.text('tour_detail.money_expected'), findsOneWidget);
    expect(find.text('tour_detail.money_due'), findsWidgets);

    await tester.tap(find.text('trip_money.section_buses'));
    await tester.pump();
    expect(find.byKey(const ValueKey('bus-money-row-b-tA')), findsOneWidget);
    expect(find.text('trip_money.bus_profit'), findsOneWidget);
    expect(find.text('tour_detail.money_expected'), findsNothing);
  });

  testWidgets('paints no figure while another tour\'s money is loaded', (
    tester,
  ) async {
    tallSurface(tester);
    _setUp(loaded: 'tA');

    await tester.pumpWidget(_app('tB'));
    await tester.pump();

    expect(find.textContaining('₹'), findsNothing);
    expect(find.textContaining('trip_pnl.net_'), findsNothing);
    expect(find.text('trip_money.section_profit'), findsNothing);
  });
}
