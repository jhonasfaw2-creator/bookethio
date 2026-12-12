import 'package:flutter/material.dart';

/// Motion tokens for BOTA.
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

  // ── BOTA curves (same cubic-béziers as the HTML prototypes) ─────────────
  /// Emphasized decelerate: things arriving on screen. M3 "emphasized
  /// decelerate" (m3.material.io/styles/motion/easing-and-duration).
  static const Curve emDec = Cubic(0.05, 0.7, 0.1, 1);

  /// Emphasized accelerate: things leaving the screen.
  static const Curve emAcc = Cubic(0.3, 0, 0.8, 0.15);

  /// Standard: moves within a screen.
  static const Curve std = Cubic(0.2, 0, 0, 1);

  // ── Springs (SwiftUI-style duration + bounce) ───────────────────────────
  /// Snappy, low bounce: presses, toggles, chips. Like SwiftUI `.snappy`.
  static final SpringDescription springSnappy =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 500),
        bounce: 0.15,
      );

  /// Livelier: sheets, selected rings, the success tick.
  static final SpringDescription springBouncy =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 400),
        bounce: 0.3,
      );

  /// Under Reduce motion every move becomes a short fade (≤150 ms).
  static const Duration reducedFade = Duration(milliseconds: 150);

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
