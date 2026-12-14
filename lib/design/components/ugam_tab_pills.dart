import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../text_styles.dart';
import '../tokens.dart';

// ── Tab geometry ────────────────────────────────────────────────────────
//
// FLAT AND SHARP: underlined text tabs. Labels sit in a row ~20px apart; the
// selected one is primary ink with a 2px underline in primary ink; a 1px
// hairline runs under the whole row. Natural-width tabs — when the row is wider
// than the space it scrolls horizontally, so no label is ever ellipsised.
//
// These constants are the SINGLE source of truth for how wide a tab needs to be:
// [UgamTabPills._fits] measures with them and [_TabSegment] renders with them.

/// Gap between two tabs.
const double _tabGap = 20;

/// Height of the underline under the selected tab.
const double _underline = 2;

const double _iconSize = 14;
const double _iconGap = 5;
const double _countGap = 5;

/// The label's TYPE, with no colour on it: colour is decided per tab at paint
/// time and has no effect on metrics.
final TextStyle _labelType = UgamText.tab.copyWith(fontSize: 13.5);

/// Ditto for the count badge.
final TextStyle _countType =
    UgamText.tabular(UgamText.caption.copyWith(fontWeight: FontWeight.w700));

/// Underlined text tabs (the class keeps its historical name so no call site
/// changes). Supports 2-5 tabs.
///
/// Tabs are laid out left-aligned at their natural width with a 20px gap. The
/// "fits or scrolls" decision is MEASURED, not counted: if the natural widths
/// plus gaps fit the available width the row is a plain [Row]; otherwise it is
/// a horizontal scroll strip, so a long Gujarati label or a user-data label is
/// always rendered whole. The decision is re-made on every layout.
class UgamTabPills extends StatelessWidget {
  final List<UgamTabItem> items;
  final int currentIndex;
  final ValueChanged<int> onChanged;

  const UgamTabPills({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onChanged,
  }) : assert(items.length >= 2 && items.length <= 5);

  @override
  Widget build(BuildContext context) {
    final c = UgamColors.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final scrollable = !_fits(context, constraints.maxWidth);
        final tabs = <Widget>[];
        for (var i = 0; i < items.length; i++) {
          if (i > 0) tabs.add(const SizedBox(width: _tabGap));
          tabs.add(
            _TabSegment(
              item: items[i],
              active: i == currentIndex,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(i);
              },
            ),
          );
        }
        final row = Row(mainAxisSize: MainAxisSize.min, children: tabs);
        return Stack(
          children: [
            // The hairline under the whole row; the selected tab's 2px
            // underline paints over it.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 1,
              child: ColoredBox(color: c.border),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: scrollable
                  ? SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: row,
                    )
                  : row,
            ),
          ],
        );
      },
    );
  }

  /// True when every tab at its natural width, plus the gaps, fits [maxWidth].
  bool _fits(BuildContext context, double maxWidth) {
    // Unbounded width — a horizontal scroller. Scrolling is the only answer.
    if (!maxWidth.isFinite) return false;

    // Resolved exactly the way `Text` resolves its own style — merged onto the
    // ambient `DefaultTextStyle` — so this measures the string the renderer
    // will actually draw rather than an approximation of it.
    final base = DefaultTextStyle.of(context).style;
    final labelStyle = base.merge(_labelType);
    final countStyle = base.merge(_countType);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);

    var total = _tabGap * (items.length - 1);
    for (final item in items) {
      total += _measureWidth(item.label, labelStyle, scaler, direction);
      // `Icon` does not apply text scaling unless the ambient IconTheme asks
      // for it, and this app's does not, so the glyph is a flat 14pt.
      if (item.icon != null) total += _iconSize + _iconGap;
      if (item.count != null) {
        total +=
            _countGap + _measureWidth('${item.count}', countStyle, scaler, direction);
      }
    }
    return total <= maxWidth;
  }
}

/// The unwrapped width of [text] — the same number `RenderParagraph` reports as
/// its max intrinsic width, which is what the ellipsis decision is made against.
double _measureWidth(
  String text,
  TextStyle style,
  TextScaler scaler,
  TextDirection direction,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: direction,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

class UgamTabItem {
  final String label;
  final IconData? icon;
  final int? count;

  const UgamTabItem({required this.label, this.icon, this.count});
}

class _TabSegment extends StatelessWidget {
  final UgamTabItem item;
  final bool active;
  final VoidCallback onTap;

  const _TabSegment({
    required this.item,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = UgamColors.of(context);
    final ink = active ? c.ink : c.ink2;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      // 44pt tall hit box; the underline is the bottom 2px of it.
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: AnimatedContainer(
          duration: UgamMotion.tab,
          curve: UgamMotion.easeOut,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? c.ink : Colors.transparent,
                width: _underline,
              ),
            ),
          ),
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.icon != null) ...[
                Icon(item.icon, size: _iconSize, color: ink),
                const SizedBox(width: _iconGap),
              ],
              Text(
                item.label,
                maxLines: 1,
                softWrap: false,
                style: _labelType.copyWith(color: ink),
              ),
              if (item.count != null) ...[
                const SizedBox(width: _countGap),
                Text(
                  '${item.count}',
                  style: _countType.copyWith(color: active ? c.ink : c.ink3),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
