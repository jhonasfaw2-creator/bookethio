import 'dart:ui' show PathMetric;

import 'package:flutter/widgets.dart';

import 'film_time.dart';

/// The Ribbon B as the splash writes it on violet: the stem and top bowl
/// draw in one stroke, the fold appears, then the loop slides out from
/// behind the stem (FOUNDATIONS, "First launch", beat 0.00 s).
class LaunchMark extends StatelessWidget {
  const LaunchMark({super.key, required this.time, this.size = 112});

  final FilmTime time;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _MarkPainter(
      stem: time.at(0.05, 0.45, FilmTime.dec),
      fold: time.at(0.42, 0.12),
      loopX: -40 * (1 - time.spring(0.5, springSettle)),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.stem, required this.fold, required this.loopX});

  /// How much of the stem stroke is drawn, 0 to 1.
  final double stem;

  /// Opacity of the fold.
  final double fold;

  /// Where the loop is, in mark units (−40 is hidden behind the stem).
  final double loopX;

  static const Color _front = Color(0xFFFFFFFF);
  static const Color _loopColor = Color(0xFFD9C4F7);
  static const Color _foldOverStem = Color(0xFFEBE1FB);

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
    canvas.translate(loopX, 0);
    canvas.drawPath(_loop, _stroke(_loopColor, 11));
    canvas.restore();

    if (stem > 0.001) {
      final Paint p = _stroke(_front, 11.8)..strokeJoin = StrokeJoin.round;
      for (final PathMetric m in _stem.computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * stem), p);
      }
    }

    if (fold > 0.001) {
      canvas.save();
      canvas.clipRect(const Rect.fromLTWH(24.8, 0, 80, 100));
      canvas.drawPath(_fold, _stroke(_front.withValues(alpha: fold), 11.8));
      canvas.restore();
      canvas.save();
      canvas.clipRect(const Rect.fromLTWH(24.8, 0, 11.8, 100));
      canvas.drawPath(
        _fold,
        _stroke(_foldOverStem.withValues(alpha: fold), 11.8),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.stem != stem || old.fold != fold || old.loopX != loopX;
}

/// "Bota" in Sora 700, each letter rising through a mask 40 ms apart.
class LaunchWord extends StatelessWidget {
  const LaunchWord({super.key, required this.time, this.start = 1.0});

  final FilmTime time;
  final double start;

  static const TextStyle style = TextStyle(
    fontFamily: 'Sora',
    fontVariations: <FontVariation>[FontVariation('wght', 700)],
    fontWeight: FontWeight.w700,
    fontSize: 42,
    height: 52 / 42,
    letterSpacing: -1.6,
    color: Color(0xFFFFFFFF),
  );

  @override
  Widget build(BuildContext context) {
    const String word = 'Bota';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int i = 0; i < word.length; i++)
          ClipRect(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: FractionalTranslation(
                translation: Offset(
                  0,
                  time.reduceMotion
                      ? 0
                      : 1.15 *
                            (1 - time.at(start + 0.04 * i, 0.5, FilmTime.dec)),
                ),
                child: Opacity(
                  opacity: time.reduceMotion ? time.at(start, 0.15) : 1,
                  child: Text(word[i], style: style),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
