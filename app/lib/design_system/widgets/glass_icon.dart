import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import '../bota_icons.dart';

/// The categories (and two tab glyphs) that have a glass icon.
///
/// Colours are light → mid → dark of one hue, copied from the approved Home
/// prototype. These are the only colours allowed outside violet/ink/white
/// (owner, 2026-12-12: "category glass icons keep their own colours").
enum GlassKind {
  barber(Color(0xFF9DB4D3), Color(0xFF41597E), Color(0xFF1B2B45)),
  beauty(Color(0xFFF9A8D4), Color(0xFFE0468F), Color(0xFF7A1747)),
  spa(Color(0xFF86E3C0), Color(0xFF14A877), Color(0xFF0B5640)),
  clinic(Color(0xFF9CC6FF), Color(0xFF3B7BEA), Color(0xFF173B85)),
  dental(Color(0xFF8DE6F2), Color(0xFF12A5C2), Color(0xFF0D5566)),
  fitness(Color(0xFFFFC28F), Color(0xFFF36F1E), Color(0xFF7A300B)),
  car(Color(0xFFB4B8FF), Color(0xFF5F5BEA), Color(0xFF2A2780)),
  photo(Color(0xFFFFA9B6), Color(0xFFEE4560), Color(0xFF7E1426)),
  tutor(Color(0xFFFFE08A), Color(0xFFF0A21A), Color(0xFF74440A)),
  all(Color(0xFFD9C4F7), Color(0xFF914DE6), Color(0xFF3F1A73)),
  home(Color(0xFFD9C4F7), Color(0xFF914DE6), Color(0xFF3F1A73)),
  book(Color(0xFFD9C4F7), Color(0xFF914DE6), Color(0xFF3F1A73));

  const GlassKind(this.light, this.mid, this.dark);

  final Color light;
  final Color mid;
  final Color dark;

  /// Phosphor "fill" glyph (MIT, phosphoricons.com).
  IconData get glyph => switch (this) {
    GlassKind.barber => BotaIcons.scissors,
    GlassKind.beauty => BotaIcons.hairDryer,
    GlassKind.spa => BotaIcons.flowerLotus,
    GlassKind.clinic => BotaIcons.stethoscope,
    GlassKind.dental => BotaIcons.tooth,
    GlassKind.fitness => BotaIcons.barbell,
    GlassKind.car => BotaIcons.car,
    GlassKind.photo => BotaIcons.camera,
    GlassKind.tutor => BotaIcons.graduationCap,
    GlassKind.all => BotaIcons.squaresFour,
    GlassKind.home => BotaIcons.house,
    GlassKind.book => BotaIcons.calendarCheck,
  };
}

/// Layered glass icon: a tilted colour tile behind, a frosted pane in front,
/// a solid glyph on the pane. A one-to-one port of the prototypes' `gIcon`
/// SVG (64-unit grid, shown through the 3,2 → 61,60 window).
class BotaGlassIcon extends StatelessWidget {
  const BotaGlassIcon(
    this.kind, {
    super.key,
    this.size = 56,
    this.lite = false,
    this.semanticLabel,
  });

  final GlassKind kind;
  final double size;

  /// Skip the blur behind the pane (budget phones, long lists).
  final bool lite;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final Widget icon = RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: _GlassIconPainter(kind, lite),
      ),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: icon);
    return Semantics(label: semanticLabel, image: true, child: icon);
  }
}

class _GlassIconPainter extends CustomPainter {
  _GlassIconPainter(this.kind, this.lite);

  final GlassKind kind;
  final bool lite;

  static const Rect _back = Rect.fromLTWH(21, 5, 36, 36);
  static const Rect _front = Rect.fromLTWH(7, 17, 40, 40);

  /// Draws the tilted back tile: rotated 14° about (39, 23), gradient
  /// top-left → bottom-right in the tile's own frame.
  void _paintBack(Canvas canvas, Paint paint) {
    canvas.save();
    canvas.translate(39, 23);
    canvas.rotate(14 * math.pi / 180);
    canvas.translate(-39, -23);
    paint.shader = ui.Gradient.linear(_back.topLeft, _back.bottomRight, <Color>[
      kind.light,
      kind.mid,
    ]);
    canvas.drawRRect(
      RRect.fromRectAndRadius(_back, const Radius.circular(11)),
      paint,
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Map the 58-unit window (3,2)-(61,60) of the 64-unit grid onto [size].
    final double k = size.width / 58;
    canvas.scale(k);
    canvas.translate(-3, -2);

    _paintBack(canvas, Paint()..isAntiAlias = true);

    // Soft shadow of the pane.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(9, 21, 40, 40),
        const Radius.circular(12),
      ),
      Paint()
        ..color = kind.dark.withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    // Frosted pane: tint, blurred copy of the back tile, white wash.
    final RRect pane = RRect.fromRectAndRadius(
      _front,
      const Radius.circular(12),
    );
    canvas.save();
    canvas.clipRRect(pane);
    canvas.drawRRect(pane, Paint()..color = kind.light.withValues(alpha: 0.22));
    if (lite) {
      // No blur: the tile at 55 % (paint alpha scales the gradient).
      _paintBack(canvas, Paint()..color = const Color(0x8C000000));
    } else {
      canvas.saveLayer(
        _front.inflate(8),
        Paint()
          ..imageFilter = ui.ImageFilter.blur(sigmaX: 3.2 * k, sigmaY: 3.2 * k),
      );
      _paintBack(canvas, Paint());
      canvas.restore();
    }
    canvas.drawRRect(pane, Paint()..color = const Color(0x80FFFFFF));
    canvas.restore();

    // Light edge: white → 20 % → 60 % along the diagonal, then a faint
    // hairline in the dark shade.
    const Rect edge = Rect.fromLTWH(7.5, 17.5, 39, 39);
    canvas.drawRRect(
      RRect.fromRectAndRadius(edge, const Radius.circular(11.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = ui.Gradient.linear(
          edge.topLeft,
          edge.bottomRight,
          const <Color>[
            Color(0xFFFFFFFF),
            Color(0x33FFFFFF),
            Color(0x99FFFFFF),
          ],
          const <double>[0, 0.55, 1],
        ),
    );
    canvas.drawRRect(
      pane,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = kind.dark.withValues(alpha: 0.08),
    );

    // Glyph: 24 units square at (15, 25), centred on the pane.
    final IconData g = kind.glyph;
    final TextPainter tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(g.codePoint),
        style: TextStyle(
          fontFamily: g.fontFamily,
          package: g.fontPackage,
          fontSize: 24,
          height: 1,
          color: kind.dark,
        ),
      ),
    )..layout();
    tp.paint(canvas, Offset(27 - tp.width / 2, 37 - tp.height / 2));
    tp.dispose();
  }

  @override
  bool shouldRepaint(_GlassIconPainter old) =>
      old.kind != kind || old.lite != lite;
}

/// The glass icon for a category, from its name or icon key ("Barbershop",
/// "medical", "Car wash"…). Unknown kinds get the violet "all" icon.
GlassKind glassKindFor(String text) {
  final String t = text.toLowerCase();
  bool has(List<String> words) => words.any(t.contains);
  if (has(<String>['barber'])) return GlassKind.barber;
  if (has(<String>['dent', 'teeth', 'tooth'])) return GlassKind.dental;
  if (has(<String>['spa', 'massage', 'wellness'])) return GlassKind.spa;
  if (has(<String>['beauty', 'salon', 'nail', 'hair', 'makeup', 'lash'])) {
    return GlassKind.beauty;
  }
  if (has(<String>['clinic', 'medical', 'health', 'doctor', 'physio'])) {
    return GlassKind.clinic;
  }
  if (has(<String>['fitness', 'gym', 'yoga', 'train'])) {
    return GlassKind.fitness;
  }
  if (RegExp(r'\bcar\b|auto').hasMatch(t)) return GlassKind.car;
  if (has(<String>['photo', 'studio', 'camera'])) return GlassKind.photo;
  if (has(<String>['tutor', 'lesson', 'school', 'class'])) {
    return GlassKind.tutor;
  }
  return GlassKind.all;
}
