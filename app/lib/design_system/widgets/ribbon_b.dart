import 'package:flutter/widgets.dart';

/// The BOTA Ribbon B, drawn from the logo spec on its 100-unit grid
/// (docs/design/FOUNDATIONS.md, "Logo: the Ribbon B").
///
/// One ribbon: the stem and top bowl in [front], folding across the stem
/// (the part over the stem in [fold]) and running behind it as the [loop].
class RibbonB extends StatelessWidget {
  const RibbonB({
    super.key,
    this.size = 100,
    this.front = const Color(0xFF914DE6),
    this.loop = const Color(0xFFD2BDF6),
    this.fold = const Color(0xFF8442DD),
  });

  final double size;
  final Color front;
  final Color loop;
  final Color fold;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _RibbonBPainter(front, loop, fold),
  );
}

class _RibbonBPainter extends CustomPainter {
  _RibbonBPainter(this.front, this.loop, this.fold);

  final Color front;
  final Color loop;
  final Color fold;

  static final Path _loop = Path()
    ..moveTo(36, 51)
    ..lineTo(58.25, 51)
    ..arcToPoint(
      const Offset(58.25, 73.5),
      radius: const Radius.circular(11.25),
    )
    ..lineTo(36, 73.5);

  static final Path _stem = Path()
    ..moveTo(30.7, 79)
    ..lineTo(30.7, 36.2)
    ..arcToPoint(const Offset(39.7, 27.2), radius: const Radius.circular(9))
    ..lineTo(52.75, 27.2)
    ..arcToPoint(
      const Offset(52.75, 51.3),
      radius: const Radius.circular(12.05),
    )
    ..lineTo(46, 51.3);

  static final Path _fold = Path()
    ..moveTo(52.75, 51.3)
    ..lineTo(46, 51.3)
    ..cubicTo(39, 51.3, 31, 54.5, 23, 61);

  Paint _stroke(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..color = c;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    // The loop runs behind the stem: only its part right of the stem shows.
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(36.5, 0, 70, 100));
    canvas.drawPath(_loop, _stroke(loop, 11));
    canvas.restore();

    canvas.drawPath(_stem, _stroke(front, 11.8)..strokeJoin = StrokeJoin.round);

    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(24.8, 0, 80, 100));
    canvas.drawPath(_fold, _stroke(front, 11.8));
    canvas.restore();
    // Where the fold crosses the stem it takes the fold colour.
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(24.8, 0, 11.8, 100));
    canvas.drawPath(_fold, _stroke(fold, 11.8));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RibbonBPainter old) =>
      old.front != front || old.loop != loop || old.fold != fold;
}
