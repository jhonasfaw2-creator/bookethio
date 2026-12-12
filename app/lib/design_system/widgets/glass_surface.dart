import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Frosted glass for floating bars: the tab bar, the sticky booking footer,
/// the toast. Same recipe as `.glass` in the prototypes: 24 px blur, white
/// at 72 %, a light top sheen, an inner white edge and a soft violet-black
/// shadow.
///
/// Background blur is costly on budget Android phones, so [lite] (or
/// [GlassSurface.preferLite] for the whole app) swaps it for an almost
/// opaque white with the same edge and shadow. Flutter's own guidance is to
/// keep [BackdropFilter] areas small and few
/// (docs.flutter.dev/perf/best-practices#use-saveLayer-thoughtfully).
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(31)),
    this.lite,
    this.dark = false,
  });

  final Widget child;
  final BorderRadius borderRadius;

  /// Force the no-blur look for this surface. Null follows [preferLite].
  final bool? lite;

  /// Dark glass (toasts): rgba(28,28,34,.8) instead of white.
  final bool dark;

  /// App-wide switch for the no-blur look; set once at start-up on phones
  /// that struggle (or from a setting).
  static bool preferLite = false;

  @override
  Widget build(BuildContext context) {
    final bool useLite = lite ?? preferLite;
    final Color tint = dark
        ? (useLite ? const Color(0xF21C1C22) : const Color(0xCC1C1C22))
        : (useLite ? const Color(0xF5FFFFFF) : const Color(0xB8FFFFFF));

    final Widget body = DecoratedBox(
      decoration: BoxDecoration(
        color: tint,
        borderRadius: borderRadius,
        // Inner white edge, then the hairline that separates glass from page.
        border: Border.all(
          color: dark ? const Color(0x1FFFFFFF) : const Color(0x66FFFFFF),
          width: 1,
        ),
      ),
      child: DecoratedBox(
        // The top sheen: white .55 fading out by the middle.
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const <Color>[Color(0x14FFFFFF), Color(0x00FFFFFF)]
                : const <Color>[Color(0x8CFFFFFF), Color(0x00FFFFFF)],
            stops: const <double>[0, 0.48],
          ),
        ),
        child: child,
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x1A000000), spreadRadius: 0.5),
          BoxShadow(
            color: Color(0x241E0A3C),
            blurRadius: 30,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: useLite
            ? body
            : BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: body,
              ),
      ),
    );
  }
}
