import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:occubusbooking/controllers/money_controller.dart';
import 'package:occubusbooking/controllers/tour_controller.dart';
import 'package:occubusbooking/models/bus_details.dart';
import 'package:occubusbooking/models/bus_handover.dart';
import 'package:occubusbooking/models/bus_type.dart';
import 'package:occubusbooking/models/collection.dart';
import 'package:occubusbooking/models/expense.dart';
import 'package:occubusbooking/models/seat_layout.dart';
import 'package:occubusbooking/models/tour.dart';
import 'package:occubusbooking/design/components/ugam_button.dart';
import 'package:occubusbooking/design/components/ugam_list_row.dart';
import 'package:occubusbooking/design/components/ugam_swipe_action.dart';
import 'package:occubusbooking/models/pnl_confidence.dart';
import 'package:occubusbooking/screens/trip_money_screen.dart';
import 'package:occubusbooking/widgets/money_loading_skeleton.dart';

/// Test double for [TourController] — skips the real network load + realtime
/// wiring so the board can read `tours` without a live Supabase graph.
class _FakeTourController extends TourController {
  @override
  // ignore: must_call_super
  void onInit() {
    // Intentionally empty: no _loadTours / RealtimeService lookup.
  }
}

/// Test double for [MoneyController] — overrides [loadForTour] (called from
/// the screen's post-frame init) to a no-op so it never touches SyncService.
/// Aggregation helpers are inherited unchanged and operate on the seeded
/// `collections` / `expenses` / `handovers` obs lists.
class _FakeMoneyController extends MoneyController {
  bool refreshedCalled = false;
  String? refreshedTourId;

  /// The screen only paints figures for the tour the controller reports as
  /// loaded; these tests model "t1 is loaded and read once".
  String? fakeLoadedTourId = 't1';

  _FakeMoneyController() {
    loadedOnce.value = true;
  }

  @override
  String? get loadedTourId => fakeLoadedTourId;

  @override
  Future<void> loadForTour(String tourId) async {
    // No-op: the test seeds the obs lists directly.
  }

  // Overridden (rather than left to the real implementation, which calls
  // `Get.find<SyncService>()`) so pull-to-refresh wiring can be asserted
  // without standing up a fake SyncService.
  @override
  Future<void> refreshForTour(String tourId) async {
    refreshedCalled = true;
    refreshedTourId = tourId;
  }
}

Bus _bus(String id, String name) => Bus(
      id: id,
      name: name,
      busType: 'Sleeper',
      layout: BusLayout.generate(busType: BusType.sleeper, totalSeats: 30),
    );

Tour _fakeTour() => Tour(
      id: 't1',
      title: 'Dwarka Yatra',
      fromCity: 'Surat',
      toCity: 'Dwarka',
      departureDate: DateTime(2026, 7, 1),
      pricePerSeat: 1200,
      buses: [
        _bus('b1', 'Bus 1'),
        _bus('b2', 'Bus 2'),
      ],
    );

Widget _harness() => GetMaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: const TripMoneyScreen(
        tourId: 't1',
        initialSection: TripMoneySection.buses,
      ),
    );

void main() {
  tearDown(Get.reset);

  // The board renders its bus rows in a lazy ListView, so a default phone-size
  // viewport only builds the first bus row before the fold. We grow the test
  // surface so BOTH bus rows are laid out and assertable in one paint.
  //
  // EasyLocalization is not initialised in tests, so every tr() (incl. the
  // status labels, which use namedArgs) renders as its RAW KEY — we assert
  // those keys, not English. Money figures come from Formatters.formatMoneyInr
  // which uses en_IN grouping → "₹1,000", "₹1,500" (with the thousands comma).
  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('renders one row per bus + the tour-totals capsule',
      (tester) async {
    useTallSurface(tester);
    final tours = _FakeTourController();
    final money = _FakeMoneyController();
    Get.put<TourController>(tours);
    Get.put<MoneyController>(money);
    tours.tours.assignAll([_fakeTour()]);

    // Bus 1: collected 1000, expense 200 → expected handover 800, none handed
    // over yet → action needed (outstanding 800).
    money.collections.assignAll([
      Collection(
        tourId: 't1',
        busId: 'b1',
        passengerId: 'p1',
        seatId: 'A1',
        amountDue: 1000,
        amountReceived: 1000,
      ),
      // Bus 2: collected 500, fully handed over → settled.
      Collection(
        tourId: 't1',
        busId: 'b2',
        passengerId: 'p2',
        seatId: 'B1',
        amountDue: 500,
        amountReceived: 500,
      ),
    ]);
    money.expenses.assignAll([
      Expense(tourId: 't1', busId: 'b1', label: 'Fuel', amount: 200),
    ]);
    money.handovers.assignAll([
      BusHandover(
        tourId: 't1',
        busId: 'b2',
        expectedAmount: 500,
        handedOverAmount: 500,
      ),
    ]);

    await tester.pumpWidget(_harness());
    await tester.pump();

    // Header shows the tour title.
    expect(find.text('Dwarka Yatra'), findsOneWidget);

    // Both bus rows render (name + type).
    expect(find.text('Bus 1'), findsOneWidget);
    expect(find.text('Bus 2'), findsOneWidget);
    expect(find.text('Sleeper'), findsNWidgets(2));

    // Bus 1 needs action → it leads with the outstanding ₹800 as its action
    // figure (asserted below) and carries NO status word: the warm card tone +
    // the tinted figure already signal the attention state. Bus 2 is settled →
    // its status dot shows the "settled" label key.
    expect(find.text('tour_money_board.settled'), findsOneWidget);

    // Sticky totals capsule: collected 1500, expenses 200, net 1300, with the
    // tour still open (Bus 1's 800 outstanding). The capsule leads with the
    // OUTSTANDING HANDOVER label + an "open" status dot — that dot proves the
    // capsule rendered.
    expect(find.text('tour_money_board.open'), findsOneWidget);
    expect(find.text('₹1,500'), findsOneWidget); // total collected
    expect(find.text('₹1,300'), findsOneWidget); // net
    // Outstanding handover (Bus 1's 800) appears as the bus headline AND the
    // tour-totals outstanding line.
    expect(find.text('₹800'), findsWidgets);
  });

  testWidgets('classifier marks a bus with no activity as neutral',
      (tester) async {
    useTallSurface(tester);
    final tours = _FakeTourController();
    final money = _FakeMoneyController();
    Get.put<TourController>(tours);
    Get.put<MoneyController>(money);
    tours.tours.assignAll([_fakeTour()]);
    // No collections/expenses/handovers seeded → both buses are neutral.

    await tester.pumpWidget(_harness());
    await tester.pump();

    // Both bus rows show the neutral "no activity" status label key.
    expect(find.text('tour_money_board.no_activity'), findsNWidgets(2));
    // Totals capsule reports 0 outstanding — scoped to the HANDOVER, since a
    // square handover says nothing about fares still to collect.
    expect(find.text('tour_money_board.handover_settled'), findsOneWidget);
  });

  // A bus that has fares still to collect is the NORMAL state on departure
  // morning, so it stays untinted and lets the figure carry the weight
  // typographically. `danger` is rationed for "something needs you"; spending
  // it on the everyday state teaches a handler to scroll past red. An
  // outstanding HANDOVER is a real open obligation, so that one keeps `warm`.
  testWidgets('bus rows are flat list rows (no card tint) in both states',
      (tester) async {
    useTallSurface(tester);
    final tours = _FakeTourController();
    final money = _FakeMoneyController();
    Get.put<TourController>(tours);
    Get.put<MoneyController>(money);
    tours.tours.assignAll([_fakeTour()]);

    money.collections.assignAll([
      // Bus 1: billed 5000 but nothing received → revenue outstanding, no
      // handover expected yet → actionNeeded via "to collect" (untinted).
      Collection(
        tourId: 't1',
        busId: 'b1',
        passengerId: 'p1',
        seatId: 'A1',
        amountDue: 5000,
        amountReceived: 0,
      ),
      // Bus 2: fully collected 5000, none handed over → handover due (warm).
      Collection(
        tourId: 't1',
        busId: 'b2',
        passengerId: 'p2',
        seatId: 'B1',
        amountDue: 5000,
        amountReceived: 5000,
      ),
    ]);

    await tester.pumpWidget(_harness());
    await tester.pump();

    // Flat-and-sharp restyle: bus money rows are divided UgamListRows, not
    // tinted cards; the state now shows in the figure's colour only.
    expect(
      tester.widget<UgamListRow>(
        find.byKey(const ValueKey('bus-money-row-b1')),
      ),
      isA<UgamListRow>(),
    );
    expect(
      tester.widget<UgamListRow>(
        find.byKey(const ValueKey('bus-money-row-b2')),
      ),
      isA<UgamListRow>(),
    );
  });

  testWidgets('Profit section shows the trip outcome headline + net figure',
      (tester) async {
    useTallSurface(tester);
    final tours = _FakeTourController();
    final money = _FakeMoneyController();
    Get.put<TourController>(tours);
    Get.put<MoneyController>(money);
    tours.tours.assignAll([_fakeTour()]);
    money.collections.assignAll([
      Collection(
        tourId: 't1',
        busId: 'b1',
        passengerId: 'p1',
        seatId: 'A1',
        amountDue: 1000,
        amountReceived: 1000,
      ),
    ]);

    await tester.pumpWidget(const GetMaterialApp(
      home: TripMoneyScreen(tourId: 't1'),
    ));
    await tester.pump();

    // The trip-total card's outcome headline matches the computed sign and
    // whether the figure is still a projection.
    final summary = money.tourSummary();
    final projected = PnlConfidence.of(summary, tours.tours.first.status)
        .isProjected;
    final key = switch ((summary.totalNetBilled >= 0, projected)) {
      (true, true) => 'trip_pnl.net_projected',
      (true, false) => 'trip_pnl.net_profit',
      (false, true) => 'trip_pnl.net_projected_loss',
      (false, false) => 'trip_pnl.net_loss',
    };
    expect(find.text(key), findsOneWidget);
  });

  testWidgets('shows the loading skeleton on first load, not an all-₹0 board',
      (tester) async {
    useTallSurface(tester);
    final tours = _FakeTourController();
    final money = _FakeMoneyController();
    Get.put<TourController>(tours);
    Get.put<MoneyController>(money);
    tours.tours.assignAll([_fakeTour()]);
    // isLoading true + loadedOnce still false (its default) is the exact
    // first-fetch state the gate targets — before any row has ever landed.
    money.loadedOnce.value = false;
    money.isLoading.value = true;

    await tester.pumpWidget(_harness());
    await tester.pump();

    expect(find.byType(MoneyLoadingSkeleton), findsOneWidget);
    // The real board rows must not render underneath the skeleton.
    expect(find.text('Bus 1'), findsNothing);
  });

  testWidgets(
      'a same-tour refresh (loadedOnce true) keeps the board, no skeleton',
      (tester) async {
    useTallSurface(tester);
    final tours = _FakeTourController();
    final money = _FakeMoneyController();
    Get.put<TourController>(tours);
    Get.put<MoneyController>(money);
    tours.tours.assignAll([_fakeTour()]);
    // Seed real data and mark the tour as already loaded once...
    money.collections.assignAll([
      Collection(
        tourId: 't1',
        busId: 'b1',
        passengerId: 'p1',
        seatId: 'A1',
        amountDue: 1000,
        amountReceived: 1000,
      ),
    ]);
    money.loadedOnce.value = true;

    await tester.pumpWidget(_harness());
    await tester.pump();

    // ...then start a background refresh: isLoading flips true again, but
    // loadedOnce is still true, so the `&& !loadedOnce` clause must suppress
    // the skeleton and keep the existing board on screen.
    money.isLoading.value = true;
    await tester.pump();

    expect(find.byType(MoneyLoadingSkeleton), findsNothing);
    expect(find.text('Bus 1'), findsOneWidget);
  });

  testWidgets('pull-to-refresh calls refreshForTour for this tour',
      (tester) async {
    useTallSurface(tester);
    final tours = _FakeTourController();
    final money = _FakeMoneyController();
    Get.put<TourController>(tours);
    Get.put<MoneyController>(money);
    tours.tours.assignAll([_fakeTour()]);

    await tester.pumpWidget(_harness());
    await tester.pump();

    final indicator =
        tester.widget<RefreshIndicator>(find.byType(RefreshIndicator));
    await indicator.onRefresh();

    expect(money.refreshedCalled, isTrue);
    expect(money.refreshedTourId, 't1');
  });

  // A full-width button stacked under every row is a web card-with-CTA-footer
  // idiom: it doubles the row's height, and puts a second tap target inside a
  // row that is itself tappable. On a phone the action belongs ON the row.
  group('bus row is a mobile list row, not a web card', () {
    Finder rowFor(String busId) =>
        find.byKey(ValueKey('bus-money-row-$busId'));

    testWidgets('stacks no full-width button under the row', (tester) async {
      useTallSurface(tester);
      Get.put<TourController>(_FakeTourController()).tours
          .assignAll([_fakeTour()]);
      Get.put<MoneyController>(_FakeMoneyController());

      await tester.pumpWidget(_harness());
      await tester.pump();

      expect(
        find.descendant(of: rowFor('b1'), matching: find.byType(UgamButton)),
        findsNothing,
      );
    });

    testWidgets('carries the collect action on the row itself',
        (tester) async {
      useTallSurface(tester);
      Get.put<TourController>(_FakeTourController()).tours
          .assignAll([_fakeTour()]);
      Get.put<MoneyController>(_FakeMoneyController());

      await tester.pumpWidget(_harness());
      await tester.pump();

      expect(find.byKey(const ValueKey('bus-collect-b1')), findsOneWidget);
      expect(find.byKey(const ValueKey('bus-collect-b2')), findsOneWidget);
    });

    testWidgets('offers swipe-to-collect as an accelerator', (tester) async {
      useTallSurface(tester);
      Get.put<TourController>(_FakeTourController()).tours
          .assignAll([_fakeTour()]);
      Get.put<MoneyController>(_FakeMoneyController());

      await tester.pumpWidget(_harness());
      await tester.pump();

      expect(find.byType(UgamSwipeAction), findsNWidgets(2));
    });
  });
}
