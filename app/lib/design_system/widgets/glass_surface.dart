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
    this.shadow = true,
  });

  final Widget child;
  final BorderRadius borderRadius;

  /// Force the no-blur look for this surface. Null follows [preferLite].
  final bool? lite;

  /// Dark glass (toasts): rgba(28,28,34,.8) instead of white.
  final bool dark;

  /// Soft shadow around the glass; off for strips glued to an edge.
  final bool shadow;

  /// App-wide switch for the no-blur look: the "Reduce effects" setting
  /// on the You tab. Every glass surface redraws when it changes.
  static final ValueNotifier<bool> liteNotifier = ValueNotifier<bool>(false);

  static bool get preferLite => liteNotifier.value;
  static set preferLite(bool value) => liteNotifier.value = value;

  @override
  Widget build(BuildContext context) {
    if (lite != null) return _build(lite!);
    return ValueListenableBuilder<bool>(
      valueListenable: liteNotifier,
      builder: (BuildContext context, bool useLite, Widget? _) =>
          _build(useLite),
    );
  }

  Widget _build(bool useLite) {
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

    // Shadows are painted only outside the shape: Flutter's BoxShadow also
    // fills under the box, which would show through the see-through glass
    // as a grey slab (CSS box-shadow never draws under the element).
    return CustomPaint(
      painter: shadow ? _OutsideShadowPainter(borderRadius) : null,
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

class _OutsideShadowPainter extends CustomPainter {
  _OutsideShadowPainter(this.radius);

  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect shape = radius.toRRect(Offset.zero & size);
    final Path outside = Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(60)),
      Path()..addRRect(shape),
    );
    canvas.save();
    canvas.clipPath(outside);
    // Hairline that separates glass from the page.
    canvas.drawRRect(
      shape.inflate(0.5),
      Paint()..color = const Color(0x1A000000),
    );
    // Soft violet-black drop shadow.
    canvas.drawRRect(
      shape.shift(const Offset(0, 10)),
      Paint()
        ..color = const Color(0x241E0A3C)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OutsideShadowPainter old) => old.radius != radius;
}
