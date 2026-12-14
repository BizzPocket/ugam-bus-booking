// test/visual/render_gallery_test.dart
//
// VISUAL CHECK for the flat-and-sharp shape language. SKIPPED unless
// `UGAM_RENDER=1`. When enabled it renders a phone-sized (390 wide @2x; tall enough, 1500, to show the whole gallery in one frame) gallery
// of the design-system core in the real light theme and the real dark theme,
// with the real bundled fonts, and writes one PNG per theme into
// `UGAM_RENDER_DIR`.
//
// UGAM_RENDER=1 UGAM_RENDER_DIR=/some/dir \
//   flutter test test/visual/render_gallery_test.dart

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart' as ez;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:occubusbooking/controllers/auth_controller.dart';
import 'package:occubusbooking/controllers/finance_controller.dart';
import 'package:occubusbooking/controllers/inbox_controller.dart';
import 'package:occubusbooking/controllers/money_controller.dart';
import 'package:occubusbooking/controllers/theme_controller.dart';
import 'package:occubusbooking/controllers/tour_controller.dart';
import 'package:occubusbooking/design/ugam.dart';
import 'package:occubusbooking/models/bus_details.dart';
import 'package:occubusbooking/models/bus_type.dart';
import 'package:occubusbooking/models/collection.dart';
import 'package:occubusbooking/models/passenger.dart';
import 'package:occubusbooking/models/request_line.dart';
import 'package:occubusbooking/models/seat_layout.dart';
import 'package:occubusbooking/models/seat_type.dart';
import 'package:occubusbooking/models/tour.dart';
import 'package:occubusbooking/models/tour_status.dart';
import 'package:occubusbooking/screens/bus_screen.dart';
import 'package:occubusbooking/screens/dashboard_screen.dart';
import 'package:occubusbooking/screens/main_shell.dart';
import 'package:occubusbooking/screens/requests_screen.dart';
import 'package:occubusbooking/screens/settings_screen.dart';
import 'package:occubusbooking/screens/tour_detail_screen.dart';
import 'package:occubusbooking/screens/tours_screen.dart';
import 'package:occubusbooking/screens/trip_money_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

final bool _enabled = Platform.environment['UGAM_RENDER'] == '1';

Future<void> _loadFont(String family, List<String> assets) async {
  final loader = FontLoader(family);
  for (final a in assets) {
    loader.addFont(rootBundle.load(a));
  }
  await loader.load();
}

Widget _gallery(Brightness brightness, GlobalKey boundary) {
  final theme = brightness == Brightness.dark
      ? UgamTheme.dark()
      : UgamTheme.light();
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    home: Builder(
      builder: (context) {
        final c = UgamColors.of(context);
        return RepaintBoundary(
          key: boundary,
          child: Material(
            color: c.bg,
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 56, 16, 0),
                children: [
                  Text('Trips', style: UgamText.display.copyWith(color: c.ink)),
                  const SizedBox(height: 16),
                  const UgamSectionLabel('Upcoming this week'),
                  const SizedBox(height: 4),
                  UgamTabPills(
                    items: const [
                      UgamTabItem(label: 'Requests', count: 12),
                      UgamTabItem(label: 'Confirmed', count: 31),
                      UgamTabItem(label: 'Money'),
                    ],
                    currentIndex: 0,
                    onChanged: (_) {},
                  ),
                  const SizedBox(height: 16),
                  UgamCTA(label: 'Confirm seats', onPressed: () {}),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: UgamButton(
                          label: 'Message',
                          kind: UgamButtonKind.neutral,
                          expand: true,
                          onPressed: () {},
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: UgamButton(
                          label: 'Collect',
                          kind: UgamButtonKind.tonal,
                          expand: true,
                          onPressed: () {},
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  UgamSelectorPills(
                    padding: EdgeInsets.zero,
                    items: const [
                      UgamSelectorItem(label: 'All', count: 24),
                      UgamSelectorItem(label: 'Pending', count: 5),
                      UgamSelectorItem(label: 'Paid'),
                    ],
                    currentIndex: 0,
                    onChanged: (_) {},
                  ),
                  const SizedBox(height: 12),
                  const UgamInput(label: 'Passenger name', hint: 'Full name'),
                  const SizedBox(height: 8),
                  const UgamSearchField(hint: 'Search passengers'),
                  const SizedBox(height: 16),
                  const UgamStatTile(
                    icon: Icons.payments_outlined,
                    value: '₹42,500',
                    label: 'Still to collect',
                    variant: UgamStatVariant.neutral,
                  ),
                  const SizedBox(height: 4),
                  UgamRowList(
                    children: [
                      for (final n in ['Asha Patel', 'Rohan Mehta', 'Kiran Shah'])
                        UgamListRow(
                          onTap: () {},
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  n,
                                  style: UgamText.bodyStrong.copyWith(color: c.ink),
                                ),
                              ),
                              Text(
                                'Seat 4B',
                                style: UgamText.caption.copyWith(color: c.ink2),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  UgamCapacityMeter.tourCounts(
                    capacity: 52,
                    goOccupied: 38,
                    retOccupied: 31,
                  ),
                  const SizedBox(height: 12),
                  const UgamCaveat(message: '3 riders have not paid the advance'),
                  const SizedBox(height: 8),
                  const SizedBox(
                    height: 190,
                    child: UgamEmpty(
                      icon: Icons.event_seat_outlined,
                      title: 'No requests yet',
                      body: 'New booking requests will show up here.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

void main() {
  final dir = Platform.environment['UGAM_RENDER_DIR'];

  testWidgets(
    'render gallery: light + dark PNGs',
    (tester) async {
      expect(dir, isNotNull, reason: 'set UGAM_RENDER_DIR');
      TestWidgetsFlutterBinding.ensureInitialized();
      EasyLocalization.logger.enableBuildModes = const [];
      Localization.load(
        const Locale('en'),
        translations: ez.Translations(
          Map<String, dynamic>.from(
            // ignore: avoid_dynamic_calls
            _readJson('assets/translations/en.json'),
          ),
        ),
        ignorePluralRules: true,
      );

      await _loadFont('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
      await _loadFont('Inter', ['assets/fonts/Inter-Variable.ttf']);
      await _loadFont('Sora', ['assets/fonts/Sora-Variable.ttf']);
      await _loadFont('NotoSansGujarati', [
        'assets/fonts/NotoSansGujarati-Regular.ttf',
      ]);
      await _loadFont('NotoSansDevanagari', [
        'assets/fonts/NotoSansDevanagari-Regular.ttf',
      ]);

      tester.view.physicalSize = const Size(390 * 2, 1250 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);

      Directory(dir!).createSync(recursive: true);

      for (final b in [Brightness.light, Brightness.dark]) {
        final key = GlobalKey();
        // Tear the previous theme's tree down so no AnimatedContainer is
        // still easing from the other theme's colours.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(_gallery(b, key));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        final bytes = await tester.runAsync<Uint8List>(() async {
          final ro =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await ro.toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          return data!.buffer.asUint8List();
        });
        File('$dir/gallery_${b.name}.png').writeAsBytesSync(bytes!);
      }
    },
    skip: !_enabled,
  );
  _screenTests();
}


// ─── Real screens fed by fakes ──────────────────────────────────────────────

class _FakeTourController extends TourController {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> ensureTourReadyForSeating(String tourId) async {}

  @override
  TourRosterState rosterStateOf(String tourId) {
    tours.length; // keep the Obx valid
    return TourRosterState.ready;
  }
}

class _FakeAuth extends AuthController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _FakeTheme extends ThemeController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _FakeInbox extends InboxController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _FakeFinance extends FinanceController {
  @override
  Future<void> refreshIfStale() async {}
  @override
  Future<void> ensureLoaded() async {}
}

class _FakeMoneyController extends MoneyController {
  @override
  String? get loadedTourId => 't1';

  @override
  Future<void> loadForTour(String tourId) async {}

  @override
  Future<void> loadSettlementSnapshots(Iterable<String> tourIds) async {}
}

Bus _bus(String id, String name, {int seats = 30, String driver = ''}) => Bus(
  id: id,
  name: name,
  busType: 'Sleeper',
  driverName: driver,
  driverPhone: driver.isEmpty ? '' : '+919800000001',
  layout: BusLayout.generate(busType: BusType.sleeper, totalSeats: seats),
);

Passenger _pax(
  String id,
  String name, {
  int qty = 1,
  SeatType type = SeatType.seater,
  String? note,
  bool confirmed = false,
}) => Passenger(
  id: id,
  tourId: 't1',
  name: name,
  phone: '+9190000000$id',
  requestLines: [RequestLine(seatType: type, qty: qty)],
  note: note,
  isConfirmed: confirmed,
);

const _names = [
  'Asha Patel',
  'Rohan Mehta',
  'Kiran Shah',
  'Meera Desai',
  'Jignesh Trivedi',
];

Tour _detailTour() => Tour(
  id: 't1',
  title: 'Dwarka Yatra',
  fromCity: 'Surat',
  toCity: 'Dwarka',
  departureDate: DateTime(2026, 7, 1),
  pricePerSeat: 1200,
  status: TourStatus.collecting,
  buses: [
    _bus('b1', 'Bus 1', driver: 'Ramesh Bhai'),
    _bus('b2', 'Bus 2', seats: 36),
  ],
  passengers: [
    for (var i = 0; i < _names.length; i++)
      _pax(
        '$i',
        _names[i],
        qty: i == 1 ? 2 : 1,
        type: i == 1 ? SeatType.doubleSofa : SeatType.seater,
        note: i == 0 ? 'Window seat if possible' : null,
        confirmed: i == 2,
      ),
  ],
);

List<Tour> _threeTours() => [
  Tour(
    id: 'a',
    title: 'Dwarka Yatra',
    fromCity: 'Surat',
    toCity: 'Dwarka',
    departureDate: DateTime(2099, 7, 1),
    pricePerSeat: 1200,
    status: TourStatus.collecting,
    buses: [_bus('b1', 'Bus 1')],
    passengers: [for (var i = 0; i < 3; i++) _pax('$i', _names[i])],
  ),
  Tour(
    id: 'b',
    title: 'Somnath Weekend',
    fromCity: 'Ahmedabad',
    toCity: 'Somnath',
    departureDate: DateTime(2099, 8, 14),
    pricePerSeat: 900,
    status: TourStatus.planning,
  ),
  Tour(
    id: 'c',
    title: 'Ambaji and Palanpur',
    fromCity: 'Vadodara',
    toCity: 'Ambaji',
    departureDate: DateTime(2099, 9, 2),
    pricePerSeat: 700,
    status: TourStatus.locked,
    buses: [_bus('b3', 'Bus 1', seats: 36)],
  ),
];

bool _fontsReady = false;
Future<void> _prepare() async {
  if (_fontsReady) return;
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  await EasyLocalization.ensureInitialized();
  await _loadFont('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
  await _loadFont('Inter', ['assets/fonts/Inter-Variable.ttf']);
  await _loadFont('Sora', ['assets/fonts/Sora-Variable.ttf']);
  await _loadFont('NotoSansGujarati', [
    'assets/fonts/NotoSansGujarati-Regular.ttf',
  ]);
  await _loadFont('NotoSansDevanagari', [
    'assets/fonts/NotoSansDevanagari-Regular.ttf',
  ]);
  _fontsReady = true;
}

Widget _screenApp(Brightness b, GlobalKey key, Widget home) => EasyLocalization(
  supportedLocales: const [Locale('en')],
  path: 'assets/translations',
  fallbackLocale: const Locale('en'),
  startLocale: const Locale('en'),
  child: Builder(
    builder: (context) => GetMaterialApp(
      debugShowCheckedModeBanner: false,
      theme: b == Brightness.dark ? UgamTheme.dark() : UgamTheme.light(),
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      builder: (ctx, child) => RepaintBoundary(key: key, child: child),
      home: home,
    ),
  ),
);

/// Mounts [screen] in both themes at 390 logical px wide and writes
/// `<dir>/<name>_light.png` / `_dark.png`. [setUp] seeds the Get controllers
/// (they are reset between themes); [act] runs after the first settle.
Future<void> _shootScreen(
  WidgetTester tester,
  String dir,
  String name, {
  required double height,
  required void Function() setUp,
  required Widget Function() screen,
  Future<void> Function(WidgetTester)? act,
}) async {
  tester.view.physicalSize = Size(390 * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  for (final b in [Brightness.light, Brightness.dark]) {
    Get.reset();
    setUp();
    final key = GlobalKey();
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await tester.pumpWidget(_screenApp(b, key, screen()));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    if (act != null) await act(tester);
    final bytes = await tester.runAsync<Uint8List>(() async {
      final ro =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await ro.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    File('$dir/${name}_${b.name}.png').writeAsBytesSync(bytes!);
    await tester.pumpWidget(const SizedBox());
  }
  Get.reset();
}

void _screenTests() {
  final dir = Platform.environment['UGAM_RENDER_DIR'];

  void seedTours(List<Tour> tours) {
    final ctrl = _FakeTourController();
    Get.put<TourController>(ctrl);
    ctrl.tours.assignAll(tours);
  }

  testWidgets('screen: trips list', (tester) async {
    await _prepare();
    Directory(dir!).createSync(recursive: true);
    await _shootScreen(
      tester,
      dir,
      'screen_trips',
      height: 760,
      setUp: () => seedTours(_threeTours()),
      screen: () => const ToursScreen(),
    );
  }, skip: !_enabled);

  testWidgets('screen: tour detail riders', (tester) async {
    await _prepare();
    Directory(dir!).createSync(recursive: true);
    await _shootScreen(
      tester,
      dir,
      'screen_riders',
      height: 1100,
      setUp: () => seedTours([_detailTour()]),
      screen: () => const TourDetailScreen(
        tourId: 't1',
        initialTab: TourDetailTab.passengers,
      ),
    );
  }, skip: !_enabled);

  testWidgets('screen: tour detail buses', (tester) async {
    await _prepare();
    Directory(dir!).createSync(recursive: true);
    await _shootScreen(
      tester,
      dir,
      'screen_buses',
      height: 900,
      setUp: () => seedTours([_detailTour()]),
      screen: () => const TourDetailScreen(
        tourId: 't1',
        initialTab: TourDetailTab.buses,
      ),
    );
  }, skip: !_enabled);

  testWidgets('screen: requests', (tester) async {
    await _prepare();
    Directory(dir!).createSync(recursive: true);
    await _shootScreen(
      tester,
      dir,
      'screen_requests',
      height: 900,
      setUp: () => seedTours([_detailTour()]),
      screen: () => const RequestsScreen(),
      act: (t) async {
        await t.tap(find.text('Rohan Mehta'));
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 400));
        }
      },
    );
  }, skip: !_enabled);

  testWidgets('screen: trip money profit', (tester) async {
    await _prepare();
    Directory(dir!).createSync(recursive: true);
    await _shootScreen(
      tester,
      dir,
      'screen_trip_money',
      height: 1000,
      setUp: () {
        seedTours([_detailTour()]);
        final money = _FakeMoneyController();
        money.loadedOnce.value = true;
        money.collections.assignAll([
          Collection(
            tourId: 't1',
            busId: 'b1',
            passengerId: '0',
            seatId: 'A1',
            amountDue: 1200,
            amountReceived: 1200,
          ),
          Collection(
            tourId: 't1',
            busId: 'b1',
            passengerId: '1',
            seatId: 'A2',
            amountDue: 2400,
            amountReceived: 1000,
          ),
        ]);
        Get.put<MoneyController>(money);
      },
      screen: () => const TripMoneyScreen(tourId: 't1'),
    );
  }, skip: !_enabled);

  void seedMoney() {
    final money = _FakeMoneyController();
    money.loadedOnce.value = true;
    money.collections.assignAll([
      Collection(
        tourId: 't1',
        busId: 'b1',
        passengerId: '0',
        seatId: 'A1',
        amountDue: 1200,
        amountReceived: 1200,
      ),
      Collection(
        tourId: 't1',
        busId: 'b1',
        passengerId: '1',
        seatId: 'A2',
        amountDue: 2400,
        amountReceived: 1000,
      ),
    ]);
    Get.put<MoneyController>(money);
  }

  testWidgets('screen: dashboard', (tester) async {
    await _prepare();
    Directory(dir!).createSync(recursive: true);
    await _shootScreen(
      tester,
      dir,
      'screen_dashboard',
      height: 900,
      setUp: () {
        seedTours([_detailTour()]);
        seedMoney();
        Get.put<AuthController>(_FakeAuth());
        Get.put<InboxController>(_FakeInbox());
        Get.put<ShellController>(ShellController());
      },
      screen: () => const DashboardScreen(),
    );
  }, skip: !_enabled);

  testWidgets('screen: bus riders', (tester) async {
    await _prepare();
    Directory(dir!).createSync(recursive: true);
    await _shootScreen(
      tester,
      dir,
      'screen_bus_riders',
      height: 900,
      setUp: () {
        seedTours([_detailTour()]);
        seedMoney();
      },
      screen: () {
        final t = _detailTour();
        return BusScreen(
          tour: t,
          bus: t.buses.first,
          initialTab: BusTab.riders,
        );
      },
    );
  }, skip: !_enabled);

  testWidgets('screen: settings', (tester) async {
    await _prepare();
    Directory(dir!).createSync(recursive: true);
    await _shootScreen(
      tester,
      dir,
      'screen_settings',
      height: 1000,
      setUp: () {
        seedTours([_detailTour()]);
        final auth = _FakeAuth();
        auth.userPhone.value = '9876543210';
        Get.put<AuthController>(auth);
        Get.put<ThemeController>(_FakeTheme());
        final fin = _FakeFinance();
        fin.loadedOnce.value = true;
        Get.put<FinanceController>(fin);
      },
      screen: () => const SettingsScreen(),
    );
  }, skip: !_enabled);
}

Map<String, dynamic> _readJson(String path) =>
    (jsonDecodeFile(path));

Map<String, dynamic> jsonDecodeFile(String path) =>
    // ignore: avoid_dynamic_calls
    Map<String, dynamic>.from(_decode(File(path).readAsStringSync()) as Map);

Object? _decode(String s) => const _Json().decode(s);

class _Json {
  const _Json();
  Object? decode(String s) => json.decode(s);
}
