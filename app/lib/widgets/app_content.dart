import 'package:flutter/material.dart';

/// Layout breakpoints for the app, in logical pixels.
///
/// Phone-first: the bottom-navigation layouts are sized for [compact], and
/// wider viewports get a capped, centred content column instead of cards
/// stretched to 1200px. Dashboards that need a rail already branch at
/// [expanded] themselves.
abstract final class AppBreakpoints {
  /// Portrait phones and small foldables — a single column.
  static const double compact = 600;

  /// Tablets and resizable desktop windows.
  static const double medium = 900;

  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compact;

  static bool isMedium(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    return width >= compact && width < medium;
  }

  static bool isExpanded(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= medium;
}

/// Centres a screen's content column and caps its width.
///
/// Use it as the body's outermost widget (or inside an `Expanded`) so lists,
/// forms and cards stay readable on tablets, foldables and desktop windows
/// without changing the phone layout at all. On a phone the constraint is
/// wider than the screen, so it is a no-op.
///
/// Also home to [scaledHeight] for fixed-height boxes that hold text — rails
/// and tile rows grow with the user's text scale instead of clipping.
class AppContent extends StatelessWidget {
  const AppContent({
    super.key,
    required this.child,
    this.maxWidth = 720,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;

  /// Widest the content column may get. 720 keeps list rows scannable.
  final double maxWidth;

  /// Where the column sits when the viewport is wider than [maxWidth].
  final AlignmentGeometry alignment;

  /// Grows a fixed-height box by the user's text scale factor.
  ///
  /// Font scaling is a requirement, not a preference: a 280px card rail that
  /// clips at 1.5× has to get taller. Capped at 1.6× because beyond that the
  /// cards on screen would be unrecognisable — layouts should still avoid
  /// hard heights for text-heavy content.
  static double scaledHeight(BuildContext context, double base) {
    final double factor =
        (MediaQuery.maybeOf(context)?.textScaler.scale(1) ?? 1.0).clamp(
          1.0,
          1.6,
        );
    return base * factor;
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
