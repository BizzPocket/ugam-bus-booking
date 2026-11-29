import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:occubusbooking/design/components/ugam_count_text.dart';
import 'package:occubusbooking/design/components/ugam_enter.dart';

String _fmt(num n) => 'v${n.round()}';

Widget _host(Widget child, {bool disableAnimations = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Scaffold(body: child),
  ),
);

void main() {
  group('UgamCountText', () {
    testWidgets('shows the final value on the first build', (tester) async {
      await tester.pumpWidget(
        _host(const UgamCountText(value: 1200, format: _fmt)),
      );
      expect(find.text('v1200'), findsOneWidget);
    });

    testWidgets('jumps to the new value when animations are disabled', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const UgamCountText(value: 100, format: _fmt),
          disableAnimations: true,
        ),
      );
      await tester.pumpWidget(
        _host(
          const UgamCountText(value: 900, format: _fmt),
          disableAnimations: true,
        ),
      );
      // No intermediate frame: the final figure is there immediately.
      expect(find.text('v900'), findsOneWidget);
    });

    testWidgets('tweens through intermediate values when animations are on', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const UgamCountText(value: 0, format: _fmt)),
      );
      await tester.pumpWidget(
        _host(const UgamCountText(value: 1000, format: _fmt)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('v1000'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('v1000'), findsOneWidget);
    });
  });

  group('UgamEnter', () {
    Finder enterOpacity() => find.descendant(
      of: find.byType(UgamEnter),
      matching: find.byType(Opacity),
    );

    testWidgets('animates inside a fresh scope', (tester) async {
      await tester.pumpWidget(
        _host(
          const UgamEnterScope(
            child: UgamEnter(child: SizedBox(width: 10, height: 10)),
          ),
        ),
      );
      expect(enterOpacity(), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('does not animate without a scope', (tester) async {
      await tester.pumpWidget(
        _host(const UgamEnter(child: SizedBox(width: 10, height: 10))),
      );
      expect(enterOpacity(), findsNothing);
    });

    testWidgets('does not animate when animations are disabled', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const UgamEnterScope(
            child: UgamEnter(child: SizedBox(width: 10, height: 10)),
          ),
          disableAnimations: true,
        ),
      );
      expect(enterOpacity(), findsNothing);
    });

    testWidgets('does not animate a child built after the scope window', (
      tester,
    ) async {
      Widget tree({required bool withChild}) => _host(
        UgamEnterScope(
          window: const Duration(milliseconds: 5),
          child: withChild
              ? const UgamEnter(child: SizedBox(width: 10, height: 10))
              : const SizedBox(),
        ),
      );
      await tester.pumpWidget(tree(withChild: false));
      // The scope's clock is the real wall clock, not the test's fake one.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pumpWidget(tree(withChild: true));

      expect(enterOpacity(), findsNothing);
    });
  });
}
