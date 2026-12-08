import 'package:flutter/material.dart';

/// Motion tokens for Ethio Booking.
///
/// One duration and one curve set for the whole app so transitions read as a
/// single product rather than a pile of per-screen choices. Everything that
/// animates should read its timing from here.
///
/// Every helper honours the OS "reduce motion" setting ([reduceMotionOf]).
@immutable
final class AppMotion {
  const AppMotion._();

  /// 150ms — press feedback, chip and toggle ticks.
  static const Duration fast = Duration(milliseconds: 150);

  /// 250ms — the default: fades, state swaps, small reveals.
  static const Duration base = Duration(milliseconds: 250);

  /// 350ms — page transitions and other full-screen moves.
  static const Duration slow = Duration(milliseconds: 350);

  /// Standard easing for anything entering or leaving the screen.
  static const Curve standard = Curves.easeOutCubic;

  /// Symmetric easing for elements that move within a screen.
  static const Curve emphasized = Curves.easeInOutCubic;

  /// True when the platform asks for reduced motion.
  static bool reduceMotionOf(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  /// [duration], or zero when the user asked for reduced motion — callers
  /// pass the result straight to an animation so reduce-motion skips the
  /// transition instead of playing a shorter one.
  static Duration durationOf(BuildContext context, Duration duration) =>
      reduceMotionOf(context) ? Duration.zero : duration;

  /// Wraps [child] so it scales down slightly while pressed, giving tactile
  /// active feedback on every tap. Honours reduce-motion.
  ///
  /// Usage:
  /// ```dart
  /// PressFeedback(
  ///   onTap: () {},
  ///   child: YourCardWidget(),
  /// )
  /// ```
  static Widget pressFeedback({
    required VoidCallback onTap,
    required Widget child,
    double pressedScale = 0.97,
  }) {
    return _PressFeedbackStateful(
      onTap: onTap,
      pressedScale: pressedScale,
      child: child,
    );
  }
}

class _PressFeedbackStateful extends StatefulWidget {
  const _PressFeedbackStateful({
    required this.onTap,
    required this.pressedScale,
    required this.child,
  });

  final VoidCallback onTap;
  final double pressedScale;
  final Widget child;

  @override
  State<_PressFeedbackStateful> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<_PressFeedbackStateful> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.durationOf(context, AppMotion.fast);
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: duration,
        curve: AppMotion.standard,
        child: widget.child,
      ),
    );
  }
}
