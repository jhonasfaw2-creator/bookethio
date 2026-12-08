import 'package:flutter/material.dart';

import '../design_system/app_motion.dart';

/// Crossfades between a section's states (loading → loaded → empty → error).
///
/// [AnimatedSwitcher] only animates when the child's type or key changes, so
/// give each state a stable key (`ValueKey(HomeState.loading)` and so on).
/// The default layout is a top-aligned [Stack] so a short state (a skeleton)
/// and a tall one (a full list) don't jump vertically mid-swap.
///
/// Reduce-motion is honoured: the swap happens instantly.
class AnimatedSwap extends StatelessWidget {
  const AnimatedSwap({
    super.key,
    required this.child,
    this.duration = AppMotion.base,
    this.alignment = Alignment.topCenter,
  });

  /// The current state widget; key it by state so swaps animate.
  final Widget child;

  final Duration duration;

  /// Alignment of outgoing and incoming children during the crossfade.
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.durationOf(context, duration),
      switchInCurve: AppMotion.standard,
      switchOutCurve: AppMotion.standard,
      layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
        alignment: alignment,
        // Passthrough so a section keeps the width the list gave it; the
        // default loose fit would shrink full-width cards to their content.
        fit: StackFit.passthrough,
        children: <Widget>[...previous, ?current],
      ),
      transitionBuilder: (Widget child, Animation<double> animation) {
        final Animation<double> curved = CurvedAnimation(
          parent: animation,
          curve: AppMotion.standard,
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
      child: child,
    );
  }
}
