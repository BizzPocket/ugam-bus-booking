import 'package:flutter/material.dart';

import '../tokens.dart';
import 'ugam_tappable.dart';

/// A full-width divided row — the flat-and-sharp replacement for a card per
/// list item. No fill, no radius, no shadow; 12px vertical padding and a 1px
/// bottom hairline in the `border` colour.
///
/// * [child] — the row content (laid out edge to edge; the caller owns any
///   horizontal inset, normally the screen's 16px side padding).
/// * [onTap] — when set the row is tappable with the shared [UgamTappable]
///   press + haptic behaviour. Null renders it inert.
/// * [showDivider] — pass false for the last item in a list. [UgamRowList]
///   does this for you.
/// * [padding] — defaults to 12px vertical, 0 horizontal.
///
/// Use inside a [UgamRowList] rather than a hand-built `Column`, so the last
/// item's divider is handled in one place.
class UgamListRow extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool showDivider;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  const UgamListRow({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.showDivider = true,
    this.padding = const EdgeInsets.symmetric(vertical: UgamSpacing.md),
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = UgamColors.of(context);
    final body = DecoratedBox(
      decoration: BoxDecoration(
        border: showDivider
            ? Border(bottom: BorderSide(color: c.border, width: 1))
            : null,
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null && onLongPress == null) return body;
    return UgamTappable(
      onTap: onTap,
      onLongPress: onLongPress,
      semanticLabel: semanticLabel,
      // A full-width row barely moves under the finger; the card default of
      // 0.97 would visibly shrink the whole line.
      pressedScale: 0.99,
      child: body,
    );
  }
}

/// Lays out [children] top to bottom as divided rows. Every child gets a
/// hairline under it except the last. Children are usually [UgamListRow]s, but
/// any widget works: it is wrapped so the divider is drawn for it.
///
/// A child that is a [UgamListRow] has its `showDivider` overridden by the
/// list (true, except the last item).
class UgamRowList extends StatelessWidget {
  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;

  const UgamRowList({
    super.key,
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
  });

  @override
  Widget build(BuildContext context) {
    final c = UgamColors.of(context);
    final last = children.length - 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAxisAlignment,
      children: [
        for (var i = 0; i < children.length; i++)
          _withDivider(c, children[i], i != last),
      ],
    );
  }

  Widget _withDivider(UgamColorSet c, Widget w, bool divider) {
    if (w is UgamListRow) {
      return UgamListRow(
        key: w.key,
        onTap: w.onTap,
        onLongPress: w.onLongPress,
        showDivider: divider,
        padding: w.padding,
        semanticLabel: w.semanticLabel,
        child: w.child,
      );
    }
    if (!divider) return w;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border, width: 1)),
      ),
      child: w,
    );
  }
}
