import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:occubusbooking/controllers/tour_controller.dart';
import 'package:occubusbooking/models/bus_details.dart';
import 'package:occubusbooking/models/bus_type.dart';
import 'package:occubusbooking/models/seat_layout.dart';
import 'package:occubusbooking/models/tour.dart';
import 'package:occubusbooking/models/tour_status.dart';
import 'package:occubusbooking/screens/add_bus_screen.dart';
import 'package:occubusbooking/screens/tour_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Buses tab is the one home for bus management: it carries the per-bus
/// menu the standalone Manage-buses screen used to own, and it must never offer
/// "Add another bus" on a trip whose layout is frozen.

class _FakeTourController extends TourController {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> ensureTourReadyForSeating(String tourId) async {}

  // The roster has answered: an empty bus list is the truth, not "loading".
  @override
  TourRosterState rosterStateOf(String tourId) {
    tours.length; // touch the observable so the Obx stays valid
    return TourRosterState.ready;
  }
}

Bus _bus() => Bus(
      id: 'b1',
      name: 'Bus 1',
      busType: 'Sleeper',
      layout: BusLayout.generate(busType: BusType.sleeper, totalSeats: 30),
    );

Tour _tour(TourStatus status, {bool noBuses = false}) => Tour(
      id: 't1',
      title: 'Dwarka Yatra',
      fromCity: 'Surat',
      toCity: 'Dwarka',
      departureDate: DateTime(2026, 7, 1),
      pricePerSeat: 1200,
      status: status,
      buses: noBuses ? [] : [_bus()],
    );

Widget _harness(TourDetailTab tab) => EasyLocalization(
      supportedLocales: const [Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      child: Builder(
        builder: (context) => GetMaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          localizationsDelegates: context.localizationDelegates,
          supportedLocales: context.supportedLocales,
          locale: context.locale,
          home: TourDetailScreen(tourId: 't1', initialTab: tab),
        ),
      ),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await EasyLocalization.ensureInitialized();
  });

  tearDown(Get.reset);

  Future<void> mount(
    WidgetTester tester,
    TourStatus status, {
    TourDetailTab tab = TourDetailTab.buses,
    bool noBuses = false,
  }) async {
    tester.view.physicalSize = const Size(600, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ctrl = _FakeTourController();
    Get.put<TourController>(ctrl);
    ctrl.tours.assignAll([_tour(status, noBuses: noBuses)]);
    await tester.runAsync(() async {
      await tester.pumpWidget(_harness(tab));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('initialTab: buses opens on the Buses tab', (tester) async {
    await mount(tester, TourStatus.collecting);

    // Fleet summary cards are Buses-tab content; Overview has none of them.
    expect(find.text(tr('tour_detail.fleet_filled_label')), findsOneWidget);
    expect(find.text(tr('tour_detail.fleet_drivers_label')), findsOneWidget);
  });

  testWidgets('the default tab is still Overview', (tester) async {
    await mount(tester, TourStatus.collecting, tab: TourDetailTab.overview);

    expect(find.text(tr('tour_detail.fleet_filled_label')), findsNothing);
  });

  testWidgets('the bus card menu opens the per-bus actions', (tester) async {
    await mount(tester, TourStatus.collecting);

    // The header has its own overflow icon; the bus card's carries this label.
    await tester.tap(
        find.bySemanticsLabel(tr('manage_buses.menu_more')).hitTestable());
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(
          of: sheet, matching: find.text(tr('manage_buses.menu_edit'))),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: sheet, matching: find.text(tr('manage_buses.menu_duplicate'))),
      findsOneWidget,
      reason: 'layout is still editable, so duplicate is offered',
    );
  });

  testWidgets('an editable trip offers "Add another bus"', (tester) async {
    await mount(tester, TourStatus.collecting);

    expect(find.text(tr('tour_detail.add_another_bus')), findsOneWidget);
    expect(find.text(tr('manage_buses.layout_locked_body')), findsNothing);
  });

  testWidgets('a locked trip has no "Add another bus", and says why',
      (tester) async {
    await mount(tester, TourStatus.locked);

    expect(find.text(tr('tour_detail.add_another_bus')), findsNothing,
        reason: 'the wizard would run and the controller refuse at save');
    expect(find.text(tr('manage_buses.layout_locked_body')), findsOneWidget);
  });

  testWidgets('a locked trip with zero buses says why and has no Add bus',
      (tester) async {
    await mount(tester, TourStatus.locked, noBuses: true);

    expect(find.text(tr('manage_buses.layout_locked_body')), findsOneWidget);
    expect(find.text(tr('tour_detail.add_bus')), findsNothing);
    expect(find.text(tr('tour_detail.add_another_bus')), findsNothing);
  });

  testWidgets('an editable trip with zero buses still offers Add bus',
      (tester) async {
    await mount(tester, TourStatus.collecting, noBuses: true);

    expect(find.text(tr('tour_detail.add_bus')), findsOneWidget);
    expect(find.text(tr('manage_buses.layout_locked_body')), findsNothing);
  });

  testWidgets('addBus next action on a locked zero-bus trip opens the Buses '
      'tab, not the wizard', (tester) async {
    await mount(tester, TourStatus.locked,
        tab: TourDetailTab.overview, noBuses: true);

    await tester.tap(find.text(tr('tour_detail.action_add_bus_title')));
    await tester.pumpAndSettle();

    expect(find.byType(AddBusScreen), findsNothing);
    expect(find.text(tr('manage_buses.layout_locked_body')), findsOneWidget);
  });
}
