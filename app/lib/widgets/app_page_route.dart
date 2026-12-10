import 'package:flutter/material.dart';

import '../design_system/app_motion.dart';

/// The app's standard page transition: the incoming screen fades in while
/// sliding up a few pixels, so pushes read as one continuous surface instead
/// of a hard cut or a platform-specific slide.
///
/// Use this everywhere instead of `MaterialPageRoute` so navigation timing
/// stays consistent, and so the OS "reduce motion" setting disables the
/// transition for users who ask for it.
class AppPageRoute<T> extends PageRouteBuilder<T> {
  AppPageRoute({required this.builder, super.settings, super.fullscreenDialog})
    : super(
        transitionDuration: _durationFor(AppMotion.slow),
        reverseTransitionDuration: _durationFor(AppMotion.fast),
        pageBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
            ) => builder(context),
        transitionsBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
              Widget child,
            ) {
              if (AppMotion.reduceMotionOf(context)) return child;

              final Animation<double> curved = CurvedAnimation(
                parent: animation,
                curve: AppMotion.standard,
                reverseCurve: Curves.easeInCubic,
              );

              return FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.02),
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                ),
              );
            },
      );

  /// Builds the destination screen — the same contract as `routes` builders.
  final WidgetBuilder builder;

  /// Route durations are fixed at construction, so the platform flag is read
  /// here rather than from a context: with reduce-motion the route settles
  /// instantly instead of holding the navigator for 350ms.
  static Duration _durationFor(Duration preferred) {
    final bool reduced = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    return reduced ? Duration.zero : preferred;
  }
}
