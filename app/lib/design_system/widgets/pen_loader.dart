import 'dart:ui' show PathMetric;

import 'package:flutter/widgets.dart';

import '../app_motion.dart';

/// BOTA's loader: the Ribbon B written as one pen line (stem up, top
/// curve, then the bottom loop), held for a beat with its fold, then wiped
/// from the start and written again. Matches the approved prototype
/// ("pen-line loader", FOUNDATIONS). With Reduce motion it shows the whole
/// mark, still.
class PenLoader extends StatefulWidget {
  const PenLoader({super.key, this.size = 72, this.semanticsLabel = 'Loading'});

  final double size;
  final String semanticsLabel;

  @override
  State<PenLoader> createState() => _PenLoaderState();
}

class _PenLoaderState extends State<PenLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduceMotionOf(context)) {
      _c
        ..stop()
        ..value = 0.5;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.semanticsLabel,
      liveRegion: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (BuildContext context, _) {
          final double v = _c.value;
          // 0–0.45 write, 0.45–0.6 hold, 0.6–1 wipe from the start.
          final double head = Curves.easeInOut.transform(
            (v / 0.45).clamp(0.0, 1.0),
          );
          final double tail = Curves.easeInOut.transform(
            ((v - 0.6) / 0.4).clamp(0.0, 1.0),
          );
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _PenPainter(tail: tail, head: head),
          );
        },
      ),
    );
  }
}

class _PenPainter extends CustomPainter {
  _PenPainter({required this.tail, required this.head});

  /// Where the drawn part starts and ends along the whole mark, 0 to 1.
  final double tail;
  final double head;

  /// The stem takes the first 62 % of the line, the loop the rest.
  static const double _split = 0.62;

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

  static final Path _loop = Path()
    ..moveTo(46, 51)
    ..lineTo(58.25, 51)
    ..arcToPoint(
      const Offset(58.25, 73.5),
      radius: const Radius.circular(11.25),
    )
    ..lineTo(36, 73.5);

  static final Path _fold = Path()
    ..moveTo(52.75, 51.3)
    ..lineTo(46, 51.3)
    ..cubicTo(39, 51.3, 31, 54.5, 23, 61);

  static const Color _violet = Color(0xFF914DE6);
  static const Color _light = Color(0xFFD2BDF6);
  static const Color _deep = Color(0xFF8442DD);

  Paint _stroke(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..color = c;

  /// Draws the part of [path] between fractions [a] and [b] of its length.
  void _part(Canvas canvas, Path path, double a, double b, Paint paint) {
    if (b - a < 0.001) return;
    for (final PathMetric m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(m.length * a, m.length * b), paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    double local(double x, double from, double to) =>
        ((x - from) / (to - from)).clamp(0.0, 1.0);

    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(36.5, 0, 70, 100));
    _part(
      canvas,
      _loop,
      local(tail, _split, 1),
      local(head, _split, 1),
      _stroke(_light, 11),
    );
    canvas.restore();

    _part(
      canvas,
      _stem,
      local(tail, 0, _split),
      local(head, 0, _split),
      _stroke(_violet, 11.8)..strokeJoin = StrokeJoin.round,
    );

    // The fold shows only while the whole mark is on screen.
    if (head >= 0.999 && tail <= 0.001) {
      canvas.save();
      canvas.clipRect(const Rect.fromLTWH(24.8, 0, 80, 100));
      canvas.drawPath(_fold, _stroke(_violet, 11.8));
      canvas.restore();
      canvas.save();
      canvas.clipRect(const Rect.fromLTWH(24.8, 0, 11.8, 100));
      canvas.drawPath(_fold, _stroke(_deep, 11.8));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PenPainter old) => old.tail != tail || old.head != head;
}

/// The Ribbon B drawn up to [progress] (0 to 1) as one pen line: the pull
/// to refresh writes it as the finger moves (FOUNDATIONS, "Branded loader").
class PenMark extends StatelessWidget {
  const PenMark({super.key, required this.progress, this.size = 28});

  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _PenPainter(tail: 0, head: progress.clamp(0.0, 1.0)),
  );
}
