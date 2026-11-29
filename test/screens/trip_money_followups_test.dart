import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:occubusbooking/controllers/money_controller.dart';
import 'package:occubusbooking/controllers/tour_controller.dart';
import 'package:occubusbooking/design/ugam.dart';
import 'package:occubusbooking/models/bus_details.dart';
import 'package:occubusbooking/models/bus_type.dart';
import 'package:occubusbooking/models/passenger.dart';
import 'package:occubusbooking/models/money_summary.dart';
import 'package:occubusbooking/models/payment_claim.dart';
import 'package:occubusbooking/models/seat_assignment.dart';
import 'package:occubusbooking/models/seat_layout.dart';
import 'package:occubusbooking/models/tour.dart';
import 'package:occubusbooking/routes/app_routes.dart';
import 'package:occubusbooking/screens/tour_detail_screen.dart';
import 'package:occubusbooking/screens/trip_money_screen.dart';

/// `tr()` renders raw keys here (EasyLocalization is not initialised).

class _FakeTourController extends TourController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _FakeMoneyController extends MoneyController {
  String? fakeLoadedTourId;
  final List<String> loads = [];

  /// When set, [loadForTour] stays in flight until it completes.
  Completer<void>? hold;

  @override
  String? get loadedTourId => fakeLoadedTourId;

  @override
  Future<void> loadForTour(String tourId) async {
    loads.add(tourId);
    await hold?.future;
  }

  @override
  Future<void> refreshForTour(String tourId) async {}

  /// Per-bus summaries the test wants painted (the fake holds no loaded tour,
  /// so the real roll-up would see rent 0 for every bus).
  BusMoneySummary Function(String busId)? summaryFor;

  @override
  List<BusMoneySummary> summariesForBuses(Iterable<String> busIds) {
    final f = summaryFor;
    if (f == null) return super.summariesForBuses(busIds);
    return [for (final id in busIds) f(id)];
  }
}

Tour _tour(String id, {double rent = 0}) => Tour(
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
      busPrice: rent,
      layout: BusLayout.generate(busType: BusType.sleeper, totalSeats: 30),
    ),
  ],
  passengers: [
    Passenger(
      id: 'p1',
      tourId: id,
      name: 'Riya',
      phone: '9876543210',
      assignedSeats: [SeatAssignment(busId: 'b-$id', seatId: 'A1')],
    ),
  ],
);

_FakeMoneyController _setUp({
  required String loaded,
  double rent = 0,
  bool claim = false,
}) {
  final tours = Get.put<TourController>(_FakeTourController());
  tours.tours.assignAll([_tour('tA', rent: rent), _tour('tB', rent: rent)]);
  final money = _FakeMoneyController()..fakeLoadedTourId = loaded;
  money.loadedOnce.value = true;
  if (claim) {
    money.paymentClaims.assignAll([
      PaymentClaim(
        id: 'c1',
        tourId: 'tA',
        amountRupees: 500,
        payerName: 'Asha',
        status: PaymentClaimStatus.pending,
        claimedAt: DateTime(2026, 6, 1),
      ),
    ]);
  }
  Get.put<MoneyController>(money);
  return money;
}

Widget _app(Widget home) => GetMaterialApp(
  theme: ThemeData(brightness: Brightness.dark),
  home: home,
);

void main() {
  tearDown(Get.reset);

  void tallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Finder duesCount(String n) => find.descendant(
    of: find.byType(UgamTabPills),
    matching: find.text(n),
  );

  group('Dues pill count', () {
    testWidgets('a pending claim shows on the Dues pill while on Profit', (
      tester,
    ) async {
      tallSurface(tester);
      _setUp(loaded: 'tA', claim: true);

      await tester.pumpWidget(_app(const TripMoneyScreen(tourId: 'tA')));
      await tester.pump();

      expect(find.text('trip_money.section_dues'), findsOneWidget);
      expect(duesCount('1'), findsOneWidget);
    });

    testWidgets('no count when nothing is pending', (tester) async {
      tallSurface(tester);
      _setUp(loaded: 'tA');

      await tester.pumpWidget(_app(const TripMoneyScreen(tourId: 'tA')));
      await tester.pump();

      expect(find.text('trip_money.section_dues'), findsOneWidget);
      expect(duesCount('0'), findsNothing);
      expect(duesCount('1'), findsNothing);
    });
  });

  group('standalone screen recovers from a displaced controller', () {
    testWidgets('reloads its tour when another tour is loaded and idle', (
      tester,
    ) async {
      tallSurface(tester);
      final money = _setUp(loaded: 'tA');

      await tester.pumpWidget(_app(const TripMoneyScreen(tourId: 'tB')));
      await tester.pump();
      expect(money.loads, ['tB']); // the initial load

      // Another surface loads a different tour, then goes idle again.
      money.isLoading.value = true;
      await tester.pump();
      money.isLoading.value = false;
      await tester.pump();
      await tester.pump();

      expect(money.loads, ['tB', 'tB']);
    });

    testWidgets('does not re-trigger while a load is in flight', (
      tester,
    ) async {
      tallSurface(tester);
      final money = _setUp(loaded: 'tA');
      money.hold = Completer<void>();

      await tester.pumpWidget(_app(const TripMoneyScreen(tourId: 'tB')));
      await tester.pump();
      expect(money.loads, ['tB']);

      for (var i = 0; i < 3; i++) {
        money.isLoading.value = true;
        await tester.pump();
        money.isLoading.value = false;
        await tester.pump();
        await tester.pump();
      }
      expect(money.loads, ['tB'], reason: 'the first load is still in flight');

      money.hold!.complete();
      await tester.pump();
    });

    testWidgets('a stuck skeleton still pulls to refresh', (tester) async {
      tallSurface(tester);
      _setUp(loaded: 'tA');

      await tester.pumpWidget(_app(const TripMoneyScreen(tourId: 'tB')));
      await tester.pump();

      expect(find.byType(RefreshIndicator), findsOneWidget);
    });
  });

  group('Buses section footer', () {
    testWidgets('shows rent, owner remaining and the seat count', (
      tester,
    ) async {
      tallSurface(tester);
      final money = _setUp(loaded: 'tA', rent: 20000);
      money.summaryFor = (id) => BusMoneySummary(
        busId: id,
        collected: 0,
        expensesTotal: 0,
        handedOver: 0,
        toReturnTotal: 0,
        toCollectTotal: 0,
        busRent: 20000,
        busMalikPayable: 15000,
      );

      await tester.pumpWidget(
        _app(
          const TripMoneyScreen(
            tourId: 'tA',
            initialSection: TripMoneySection.buses,
          ),
        ),
      );
      await tester.pump();

      expect(
        find.textContaining('trip_pnl.rent'),
        findsOneWidget,
        reason: 'rent subtitle',
      );
      expect(find.textContaining('trip_pnl.malik_remaining'), findsOneWidget);
      expect(find.textContaining('tour_detail.seats_count'), findsOneWidget);
      expect(find.textContaining('trip_pnl.rent_not_set'), findsNothing);
    });

    testWidgets('a bus without rent says so and still shows seats', (
      tester,
    ) async {
      tallSurface(tester);
      _setUp(loaded: 'tA');

      await tester.pumpWidget(
        _app(
          const TripMoneyScreen(
            tourId: 'tA',
            initialSection: TripMoneySection.buses,
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('trip_pnl.rent_not_set'), findsOneWidget);
      expect(find.textContaining('tour_detail.seats_count'), findsOneWidget);
    });
  });

  group('Trip details link', () {
    testWidgets('absent by default', (tester) async {
      tallSurface(tester);
      _setUp(loaded: 'tA');

      await tester.pumpWidget(_app(const TripMoneyScreen(tourId: 'tA')));
      await tester.pump();

      expect(find.byTooltip('trip_money.open_trip'), findsNothing);
    });

    testWidgets('present when asked, and opens Tour detail', (tester) async {
      tallSurface(tester);
      _setUp(loaded: 'tA');

      await tester.pumpWidget(
        _app(const TripMoneyScreen(tourId: 'tA', showTripDetailsLink: true)),
      );
      await tester.pump();

      expect(find.byTooltip('trip_money.open_trip'), findsOneWidget);
      await tester.tap(find.byTooltip('trip_money.open_trip'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(TourDetailScreen), findsOneWidget);
      final pushed = tester.widget<TourDetailScreen>(
        find.byType(TourDetailScreen),
      );
      expect(pushed.tourId, 'tA');
      // Drain any errors the real detail screen raises without its deps; the
      // push itself is what this test asserts.
      tester.takeException();
    });
  });

  group('Dues list', () {
    testWidgets('"nothing due" shows only with no money either way', (
      tester,
    ) async {
      tallSurface(tester);
      _setUp(loaded: 'tA');

      await tester.pumpWidget(
        _app(
          const TripMoneyScreen(
            tourId: 'tA',
            initialSection: TripMoneySection.dues,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('trip_money.dues_none'), findsOneWidget);
    });
  });

  testWidgets('Dues lists a bus that only owes a refund', (tester) async {
    tallSurface(tester);
    final money = _setUp(loaded: 'tA');
    money.summaryFor = (id) => BusMoneySummary(
      busId: id,
      collected: 0,
      expensesTotal: 0,
      handedOver: 0,
      toReturnTotal: 300,
      toCollectTotal: 0,
    );

    await tester.pumpWidget(
      _app(
        const TripMoneyScreen(
          tourId: 'tA',
          initialSection: TripMoneySection.dues,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('bus-money-row-b-tA')), findsOneWidget);
    expect(find.text('trip_money.dues_none'), findsNothing);
    // The listed bus counts toward the Dues pill.
    expect(duesCount('1'), findsOneWidget);
  });

  group('TripMoneyTotalsBar', () {
    testWidgets('paints nothing while another tour is loaded', (tester) async {
      tallSurface(tester);
      _setUp(loaded: 'tA');

      await tester.pumpWidget(
        _app(const Scaffold(body: TripMoneyTotalsBar(tourId: 'tB'))),
      );
      await tester.pump();
      expect(find.textContaining('₹'), findsNothing);
      expect(find.byType(Container), findsNothing);
    });

    testWidgets('paints for the loaded tour', (tester) async {
      tallSurface(tester);
      _setUp(loaded: 'tA');

      await tester.pumpWidget(
        _app(const Scaffold(body: TripMoneyTotalsBar(tourId: 'tA'))),
      );
      await tester.pump();
      expect(find.textContaining('₹'), findsWidgets);
    });
  });

  group('AppRoutes.tourMoney', () {
    testWidgets('opens on Dues when no section argument is given', (
      tester,
    ) async {
      tallSurface(tester);
      _setUp(loaded: 'tA');

      await tester.pumpWidget(
        GetMaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          getPages: AppRoutes.routes,
          home: const SizedBox(),
        ),
      );
      Get.toNamed(AppRoutes.tourMoney, arguments: {'tourId': 'tA'});
      await tester.pumpAndSettle();

      final screen = tester.widget<TripMoneyScreen>(
        find.byType(TripMoneyScreen),
      );
      expect(screen.initialSection, TripMoneySection.dues);
      expect(find.text('tour_detail.money_expected'), findsOneWidget);
    });
  });
}
