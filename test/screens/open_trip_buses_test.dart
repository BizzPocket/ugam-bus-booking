import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:occubusbooking/controllers/tour_controller.dart';
import 'package:occubusbooking/models/bus_details.dart';
import 'package:occubusbooking/models/bus_type.dart';
import 'package:occubusbooking/models/seat_layout.dart';
import 'package:occubusbooking/models/tour.dart';
import 'package:occubusbooking/screens/manage_buses_screen.dart';
import 'package:occubusbooking/screens/tour_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The seating screens reach "Manage buses" from a Tour detail. Tapping it
/// must go BACK to that Tour detail (on its Buses tab), never stack a second
/// one for the same trip.

class _FakeTourController extends TourController {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> ensureTourReadyForSeating(String tourId) async {}

  @override
  TourRosterState rosterStateOf(String tourId) => TourRosterState.ready;
}

Tour _tour() => Tour(
      id: 't1',
      title: 'Dwarka Yatra',
      fromCity: 'Surat',
      toCity: 'Dwarka',
      departureDate: DateTime(2026, 7, 1),
      pricePerSeat: 1200,
      buses: [
        Bus(
          id: 'b1',
          name: 'Bus 1',
          busType: 'Sleeper',
          layout: BusLayout.generate(busType: BusType.sleeper, totalSeats: 30),
        ),
      ],
    );

/// A stand-in for a seating screen: one button that calls the helper.
class _Dummy extends StatelessWidget {
  const _Dummy();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => openTripBuses(context, 't1'),
            child: const Text('manage-buses'),
          ),
        ),
      );
}

Widget _app(Widget home) => EasyLocalization(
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
          home: home,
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

  Future<void> mount(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(600, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ctrl = _FakeTourController();
    Get.put<TourController>(ctrl);
    ctrl.tours.assignAll([_tour()]);
    await tester.runAsync(() async {
      await tester.pumpWidget(_app(home));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('from Tour detail: pops back to it, one screen, Buses tab',
      (tester) async {
    await mount(tester, const TourDetailScreen(tourId: 't1'));
    expect(find.text(tr('tour_detail.fleet_filled_label')), findsNothing,
        reason: 'starts on Overview');

    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const _Dummy()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('manage-buses'));
    await tester.pumpAndSettle();

    expect(find.byType(TourDetailScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(_Dummy, skipOffstage: false), findsNothing);
    expect(find.text(tr('tour_detail.fleet_filled_label')), findsOneWidget);
  });

  testWidgets('no Tour detail in the stack: pushes one on the Buses tab',
      (tester) async {
    await mount(tester, const _Dummy());

    await tester.tap(find.text('manage-buses'));
    await tester.pumpAndSettle();

    expect(find.byType(TourDetailScreen), findsOneWidget);
    expect(find.text(tr('tour_detail.fleet_filled_label')), findsOneWidget);
  });
}
