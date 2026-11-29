import 'package:flutter/material.dart';

import '../tokens.dart';

/// A headline number that tweens from its PREVIOUS value to the new one when
/// the value changes. The first build shows the final value with no
/// animation. Opacity/transform are not involved; only the text string
/// changes, once per frame during the short tween.
class UgamCountText extends StatefulWidget {
  const UgamCountText({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final num value;
  final String Function(num) format;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  State<UgamCountText> createState() => _UgamCountTextState();
}

class _UgamCountTextState extends State<UgamCountText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: UgamMotion.count,
  );
  late num _from = widget.value;
  late num _to = widget.value;

  @override
  void didUpdateWidget(UgamCountText old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _from = _to = widget.value;
      _c.value = 1;
      return;
    }
    // Start from what is currently on screen so a mid-tween change is smooth.
    _from = _current;
    _to = widget.value;
    _c.forward(from: 0);
  }

  num get _current {
    if (!_c.isAnimating) return _to;
    final t = UgamMotion.easeOut.transform(_c.value);
    return _from + (_to - _from) * t;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  TextStyle? _style(BuildContext context) {
    final base = widget.style ?? DefaultTextStyle.of(context).style;
    return base.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = _style(context);
    Text build(num v) => Text(
      widget.format(v),
      style: style,
      textAlign: widget.textAlign,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => build(_current),
    );
  }
}
