import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Motion policy of the whole app. Decorative motion is off when the phone asks
/// for it (Remove animations) or when easy-read mode is on.
class AppMotion extends InheritedWidget {
  const AppMotion({super.key, required this.reduced, required super.child});

  final bool reduced;

  static bool reducedOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppMotion>();
    return (scope?.reduced ?? false) || MediaQuery.maybeDisableAnimationsOf(context) == true;
  }

  @override
  bool updateShouldNotify(AppMotion oldWidget) => reduced != oldWidget.reduced;
}

/// Durations and curves used everywhere, so motion feels like one system.
abstract final class AppDurations {
  static const fast = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 260);
  static const slow = Duration(milliseconds: 420);
  static const enter = Curves.easeOutCubic;
  static const exit = Curves.easeInCubic;
}

extension EntranceMotion on Widget {
  /// Fades and lifts the widget in once, staggered by [index].
  /// Used for the first appearance of a screen's content, not on every rebuild.
  Widget entrance(BuildContext context, {int index = 0, double offset = 0.06}) {
    if (AppMotion.reducedOf(context)) return this;
    return animate(delay: Duration(milliseconds: 40 + 55 * index))
        .fadeIn(duration: AppDurations.medium, curve: AppDurations.enter)
        .slideY(begin: offset, end: 0, duration: AppDurations.slow, curve: AppDurations.enter);
  }
}

/// Presses a little into the screen while the finger is down, so a tap feels
/// physical. Wraps buttons and rows that already handle the tap themselves.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.scale = 0.97});

  final Widget child;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reducedOf(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: _down ? const Duration(milliseconds: 90) : AppDurations.medium,
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Transition of the full-screen routes (analysis, result, screenshot, about):
/// the new screen rises a little while it fades in; nothing moves when motion is reduced.
Widget riseTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (AppMotion.reducedOf(context)) return child;
  final curved = CurvedAnimation(
    parent: animation,
    curve: AppDurations.enter,
    reverseCurve: AppDurations.exit,
  );
  return FadeTransition(
    opacity: curved,
    child: SlideTransition(
      position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
      child: child,
    ),
  );
}
