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
import 'package:occubusbooking/design/ugam.dart';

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
