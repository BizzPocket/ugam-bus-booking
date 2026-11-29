import 'package:flutter/material.dart';

import '../tokens.dart';

/// Place at the top of a screen. Records when the screen opened so that
/// [UgamEnter] children only animate if they mount within [window] of it —
/// rows scrolled into view later (lazy lists) appear instantly.
class UgamEnterScope extends StatefulWidget {
  const UgamEnterScope({
    super.key,
    required this.child,
    this.window = const Duration(milliseconds: 600),
  });

  final Widget child;
  final Duration window;

  @override
  State<UgamEnterScope> createState() => _UgamEnterScopeState();
}

class _UgamEnterScopeState extends State<UgamEnterScope> {
  late final DateTime _opened = DateTime.now();

  @override
  Widget build(BuildContext context) =>
      _EnterData(opened: _opened, window: widget.window, child: widget.child);
}

class _EnterData extends InheritedWidget {
  const _EnterData({
    required this.opened,
    required this.window,
    required super.child,
  });

  final DateTime opened;
  final Duration window;

  @override
  bool updateShouldNotify(_EnterData old) => false;
}

/// Fades + rises its child once when first mounted. Skips entirely when
/// animations are disabled, when no [UgamEnterScope] is above, or when
/// mounted after the scope's window (lazy-list rows scrolled in later).
class UgamEnter extends StatefulWidget {
  const UgamEnter({super.key, required this.child, this.index = 0});

  final Widget child;

  /// Position in the group; adds a small stagger, capped at [maxStagger].
  final int index;

  static const int maxStagger = 6;
  static const Duration step = Duration(milliseconds: 40);
  static const double rise = 8;

  @override
  State<UgamEnter> createState() => _UgamEnterState();
}

class _UgamEnterState extends State<UgamEnter>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;
  Animation<double>? _curve;
  bool _decided = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_decided) return;
    _decided = true;
    if (MediaQuery.disableAnimationsOf(context)) return;
    final data = context.getInheritedWidgetOfExactType<_EnterData>();
    if (data == null) return;
    if (DateTime.now().difference(data.opened) > data.window) return;
    final stagger = UgamEnter.step *
        (widget.index < 0
            ? 0
            : (widget.index > UgamEnter.maxStagger
                  ? UgamEnter.maxStagger
                  : widget.index));
    final total = UgamMotion.enter + stagger;
    final c = AnimationController(vsync: this, duration: total);
    _c = c;
    _curve = CurvedAnimation(
      parent: c,
      curve: Interval(
        stagger.inMicroseconds / total.inMicroseconds,
        1,
        curve: UgamMotion.easeOut,
      ),
    );
    c.forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = _curve;
    if (curve == null) return widget.child;
    return AnimatedBuilder(
      animation: curve,
      child: widget.child,
      builder: (_, child) {
        final t = curve.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * UgamEnter.rise),
            child: child,
          ),
        );
      },
    );
  }
}
