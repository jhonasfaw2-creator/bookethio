import 'dart:math' as math;
import 'dart:ui' show PathMetric, lerpDouble;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design_system/app_colors.dart';
import '../../design_system/app_motion.dart';
import '../../design_system/bota_icons.dart';
import '../../design_system/widgets/glass_icon.dart';
import '../../design_system/widgets/ribbon_b.dart';
import 'film_time.dart';
import 'launch_mark.dart';

const Color _violet = AppColors.primary;
const Color _deep = AppColors.primaryHover;
const Color _ink = AppColors.textPrimary;
const Color _grey = AppColors.textSecondary;
const Color _lilac = Color(0xFFD9C4F7);

/// The film's frame: an iPhone 14 screen in points. Everything is placed on
/// it as in the prototype, then scaled to fit the phone.
const Size kFilmFrame = Size(390, 844);

/// When the film loops, it starts again from the unfurl.
const double kFilmLoopFrom = 1.6;
const double kFilmEnd = 12.8;

/// The splash and welcome film for someone opening BOTA for the first time:
/// "one ribbon, one booking" (approved 2026-12-11; FOUNDATIONS, "First
/// launch"). The loop of the Ribbon B unrolls into a ribbon whose tip pulls
/// the screen from violet to white, then leads from finding a place to a
/// confirmed booking, with no cuts. It loops until the person taps
/// "Explore BOTA" or "Sign in", which work as soon as they appear.
///
/// The businesses, prices and times are sample content.
class WelcomeFilm extends StatefulWidget {
  const WelcomeFilm({
    super.key,
    required this.onExplore,
    required this.onSignIn,
    this.onBusiness,
    this.debugTime,
  });

  final VoidCallback onExplore;
  final VoidCallback onSignIn;

  /// "I have a business": sign in, then list it.
  final VoidCallback? onBusiness;

  /// Freezes the film at this second (tests and screenshots).
  final double? debugTime;

  @override
  State<WelcomeFilm> createState() => _WelcomeFilmState();
}

class _WelcomeFilmState extends State<WelcomeFilm>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  double _t = kNativeHandoff;
  double _last = kNativeHandoff;
  bool _firstPass = true;

  /// Haptics on the first pass only (prototype shot list).
  static const List<(double, Future<void> Function())> _haptics =
      <(double, Future<void> Function())>[
        (2.87, HapticFeedback.selectionClick),
        (5.95, HapticFeedback.selectionClick),
        (6.62, HapticFeedback.selectionClick),
        (8.5, HapticFeedback.lightImpact),
        (9.95, HapticFeedback.mediumImpact),
      ];

  @override
  void initState() {
    super.initState();
    if (widget.debugTime != null) {
      _t = widget.debugTime!;
    } else {
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final double e = elapsed.inMicroseconds / 1e6 + kNativeHandoff;
    double t = e;
    if (e >= kFilmEnd) {
      _firstPass = false;
      t = kFilmLoopFrom + (e - kFilmEnd) % (kFilmEnd - kFilmLoopFrom);
    }
    if (_firstPass) {
      for (final (double at, Future<void> Function() buzz) in _haptics) {
        if (_last < at && t >= at) buzz();
      }
    }
    _last = t;
    setState(() => _t = t);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = FilmTime(
      _t,
      reduceMotion: AppMotion.reduceMotionOf(context),
    );
    return FilmFrame(
      time: ft,
      onExplore: widget.onExplore,
      onSignIn: widget.onSignIn,
      onBusiness: widget.onBusiness,
    );
  }
}

/// One frame of the film at [time]. Stateless, so tests can draw any
/// moment.
class FilmFrame extends StatelessWidget {
  const FilmFrame({
    super.key,
    required this.time,
    required this.onExplore,
    required this.onSignIn,
    this.onBusiness,
  });

  final FilmTime time;
  final VoidCallback onExplore;
  final VoidCallback onSignIn;

  /// "I have a business": sign in, then list it.
  final VoidCallback? onBusiness;

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    final _Ribbon rib = _Ribbon.at(ft);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double s = math.min(
          box.maxWidth / kFilmFrame.width,
          box.maxHeight / kFilmFrame.height,
        );
        final Offset origin = Offset(
          (box.maxWidth - kFilmFrame.width * s) / 2,
          (box.maxHeight - kFilmFrame.height * s) / 2,
        );
        Widget frame(Widget child) => Positioned(
          left: origin.dx,
          top: origin.dy,
          width: kFilmFrame.width * s,
          height: kFilmFrame.height * s,
          child: FittedBox(
            child: SizedBox.fromSize(size: kFilmFrame, child: child),
          ),
        );
        final bool onWhite = rib.radius > 500;
        return DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'Inter',
            color: _ink,
            decoration: TextDecoration.none,
          ),
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: onWhite
                ? SystemUiOverlayStyle.dark
                : SystemUiOverlayStyle.light,
            child: ColoredBox(
              color: _violet,
              child: Stack(
                children: <Widget>[
                  if (!ft.reduceMotion)
                    frame(
                      CustomPaint(
                        painter: _RibbonPainter(
                          rib,
                          color: const Color(0xFFFFFFFF),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: ClipPath(
                      clipper: _CircleClip(
                        origin + rib.center * s,
                        rib.radius * s,
                      ),
                      child: Stack(
                        children: <Widget>[
                          const Positioned.fill(
                            child: ColoredBox(color: Color(0xFFFFFFFF)),
                          ),
                          frame(
                            _WhiteLayer(
                              time: ft,
                              ribbon: rib,
                              onExplore: onExplore,
                              onSignIn: onSignIn,
                              onBusiness: onBusiness,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  frame(_MarkLayer(time: ft)),
                  Positioned.fill(
                    child: Semantics(
                      label:
                          'BOTA. Find your place, pick your time, hold it with '
                          'a deposit, and you are booked.',
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── The ribbon and the white reveal ─────────────────────────────────────────

/// The ribbon's path across the frame (prototype `RIB`).
final Path _ribbonPath = Path()
  ..moveTo(217, 380)
  ..cubicTo(380, 440, 400, 290, 300, 280)
  ..cubicTo(180, 268, 30, 300, 40, 200)
  ..cubicTo(50, 110, 250, 60, 440, 110);

final PathMetric _ribbonMetric = _ribbonPath.computeMetrics().first;

/// Where the ribbon and the white circle are at one moment.
class _Ribbon {
  const _Ribbon(this.head, this.tail, this.center, this.radius);

  /// The drawn part runs from [tail] to [head], as fractions of the path.
  final double head;
  final double tail;
  final Offset center;
  final double radius;

  factory _Ribbon.at(FilmTime ft) {
    final double head = ft.at(1.6, 1.4, Curves.easeInOutSine);
    final double tail = ft.at(4.8, 0.55, FilmTime.acc);
    final Offset tip = _ribbonMetric
        .getTangentForOffset(_ribbonMetric.length * head)!
        .position;
    double radius = 1100 * ft.at(1.62, 1.25, Curves.easeInQuad);
    Offset center = tip;
    // Outro: the white closes back into the middle.
    final double close = ft.at(11.9, 0.5, Curves.easeInQuad);
    if (close > 0) {
      radius = 1100 * (1 - close);
      center = Offset.lerp(tip, const Offset(195, 324), close)!;
    }
    return _Ribbon(head, tail, center, radius);
  }

  bool get visible => head > 0.002 && tail < 0.998;
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.r, {required this.color, this.folds = false});

  final _Ribbon r;
  final Color color;

  /// The lighter folds where the ribbon turns over (white layer only).
  final bool folds;

  Paint _paint(Color c, {bool round = true}) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 18
    ..strokeCap = round ? StrokeCap.round : StrokeCap.butt
    ..color = c;

  @override
  void paint(Canvas canvas, Size size) {
    if (!r.visible) return;
    final double l = _ribbonMetric.length;
    canvas.drawPath(
      _ribbonMetric.extractPath(l * r.tail, l * r.head),
      _paint(color),
    );
    if (!folds) return;
    for (final (double from, double to) in <(double, double)>[
      (0.30, 0.335),
      (0.64, 0.675),
    ]) {
      if (r.head >= to && r.tail < from) {
        canvas.drawPath(
          _ribbonMetric.extractPath(l * from, l * to),
          _paint(_lilac, round: false),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RibbonPainter old) =>
      old.r.head != r.head || old.r.tail != r.tail;
}

class _CircleClip extends CustomClipper<Path> {
  _CircleClip(this.center, this.radius);

  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) =>
      Path()
        ..addOval(Rect.fromCircle(center: center, radius: math.max(radius, 0)));

  @override
  bool shouldReclip(_CircleClip old) =>
      old.center != center || old.radius != radius;
}

// ── The mark and the name, over everything ─────────────────────────────────

class _MarkLayer extends StatelessWidget {
  const _MarkLayer({required this.time});

  final FilmTime time;

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    // Leaves at the unfurl, comes back at the end of the loop.
    final double away =
        ft.at(1.66, 0.25, FilmTime.acc) - ft.at(12.35, 0.3, FilmTime.dec);
    final double y = ft.move(-40 * away);
    final double opacity = (1 - away).clamp(0.0, 1.0);
    return IgnorePointer(
      child: Stack(
        children: <Widget>[
          Positioned(
            left: 139,
            top: 336 + ft.move(-26 * ft.at(0.95, 0.45, FilmTime.std)) + y,
            child: Opacity(
              opacity: opacity,
              child: LaunchMark(time: ft),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 446 + y,
            child: Opacity(
              opacity: opacity,
              child: Center(child: LaunchWord(time: ft)),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Everything on white ────────────────────────────────────────────────────

class _WhiteLayer extends StatelessWidget {
  const _WhiteLayer({
    required this.time,
    required this.ribbon,
    required this.onExplore,
    required this.onSignIn,
    this.onBusiness,
  });

  final FilmTime time;
  final _Ribbon ribbon;
  final VoidCallback onExplore;
  final VoidCallback onSignIn;

  /// "I have a business": sign in, then list it.
  final VoidCallback? onBusiness;

  static const List<_Biz> _biz = <_Biz>[
    _Biz(22, 118, 'Abebe Barbershop', 'Bole', '4.8', GlassKind.barber, 2.48),
    _Biz(
      156,
      262,
      'Lulit Beauty Salon',
      'Kazanchis',
      '4.9',
      GlassKind.beauty,
      2.21,
    ),
    _Biz(22, 406, 'Selam Spa', 'CMC', '4.7', GlassKind.spa, 1.82),
  ];

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    final double ticketOut = ft.at(11.8, 0.3, FilmTime.acc);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        if (!ft.reduceMotion)
          Positioned.fill(
            child: CustomPaint(
              painter: _RibbonPainter(ribbon, color: _violet, folds: true),
            ),
          ),
        for (final _Biz b in _biz) _BizCard(biz: b, time: ft),
        // The ribbon lays itself down into the 10:30 slot.
        if (!ft.reduceMotion)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _LinePainter(
                  ft.at(6.35, 0.35, Curves.easeOutQuad),
                  1 - ft.at(6.72, 0.15),
                ),
              ),
            ),
          ),
        _Morph(time: ft),
        if (ft.t >= 7.95 && ticketOut < 1)
          Positioned(
            left: 32,
            top: 128 + ft.move(-20 * ticketOut),
            child: Opacity(
              opacity: 1 - ticketOut,
              child: _Ticket(time: ft),
            ),
          ),
        if (!ft.reduceMotion) ..._slivers(ft),
        _Progress(time: ft),
        Positioned(
          right: 8,
          top: 58,
          child: _Fade(
            opacity: ft.at(2.35, 0.4, FilmTime.dec),
            dy: ft.move(-6 * (1 - ft.at(2.35, 0.4, FilmTime.dec))),
            child: GestureDetector(
              onTap: onSignIn,
              behavior: HitTestBehavior.opaque,
              child: Semantics(
                button: true,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Text(
                    'Sign in',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      height: 24 / 15,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        for (int i = 0; i < _heads.length; i++) _Headline(index: i, time: ft),
        Positioned(
          left: 20,
          right: 20,
          top: onBusiness == null ? 750 : 716,
          child: _Fade(
            opacity: ft.at(2.55, 0.5, FilmTime.dec),
            dy: ft.move(16 * (1 - ft.at(2.55, 0.5, FilmTime.dec))),
            child: _PrimaryButton(label: 'Explore BOTA', onTap: onExplore),
          ),
        ),
        if (onBusiness != null)
          Positioned(
            left: 20,
            right: 20,
            top: 776,
            child: _Fade(
              opacity: ft.at(2.7, 0.5, FilmTime.dec),
              dy: ft.move(16 * (1 - ft.at(2.7, 0.5, FilmTime.dec))),
              child: Semantics(
                button: true,
                child: GestureDetector(
                  onTap: onBusiness,
                  behavior: HitTestBehavior.opaque,
                  child: const SizedBox(
                    height: 48,
                    child: Center(
                      child: Text(
                        'I have a business',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: _ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (!ft.reduceMotion) ...<Widget>[
          _TapRing(x: 195, y: 216, at: 5.95, time: ft),
          _TapRing(x: 86, y: 367, at: 6.62, time: ft),
          _TapRing(x: 195, y: 406, at: 8.5, time: ft),
        ],
      ],
    );
  }

  /// Ribbon pieces that burst once when the booking is confirmed.
  List<Widget> _slivers(FilmTime ft) {
    if (ft.t < 10.25 || ft.t > 11.2) return const <Widget>[];
    const List<Color> colours = <Color>[
      _violet,
      _lilac,
      _deep,
      _violet,
      Color(0xFFB48BF2),
    ];
    double rnd(int i) {
      final double s = math.sin(i * 12.9898) * 43758.5453;
      return s - s.floorToDouble();
    }

    final double out = ft.at(10.25, 0.6, FilmTime.dec);
    final double fall = ft.at(10.8, 0.35, FilmTime.acc);
    return <Widget>[
      for (int i = 0; i < 14; i++)
        () {
          final double a = -math.pi * (0.08 + 0.84 * rnd(i));
          final double d = 90 + 80 * rnd(i + 7);
          return Positioned(
            left: 195 + math.cos(a) * d * out,
            top: 350 + math.sin(a) * d * out + (30 + 20 * rnd(i + 5)) * fall,
            child: Opacity(
              opacity: 1 - fall,
              child: Transform.rotate(
                angle: (rnd(i + 3) - 0.5) * 3 * math.pi * out,
                child: Container(
                  width: 16,
                  height: 6,
                  decoration: BoxDecoration(
                    color: colours[i % colours.length],
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          );
        }(),
    ];
  }
}

class _Fade extends StatelessWidget {
  const _Fade({required this.opacity, required this.child, this.dy = 0});

  final double opacity;
  final double dy;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double o = opacity.clamp(0.0, 1.0);
    return IgnorePointer(
      ignoring: o < 0.5,
      child: Opacity(
        opacity: o,
        child: Transform.translate(offset: Offset(0, dy), child: child),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _violet,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
            fontSize: 17,
            color: Color(0xFFFFFFFF),
          ),
        ),
      ),
    ),
  );
}

// ── Headlines ──────────────────────────────────────────────────────────────

const List<(String, String, double, double)> _heads =
    <(String, String, double, double)>[
      (
        'Find your place.',
        'ቦታ means place. Barbers, salons, clinics, car care and more '
            'across Addis.',
        2.35,
        4.8,
      ),
      (
        'Pick your time.',
        'See real open times and choose the one that suits you.',
        5.05,
        7.3,
      ),
      (
        'Hold it with a deposit.',
        'A small deposit holds your spot. The rest you pay at the business.',
        7.55,
        9.9,
      ),
      (
        "You're booked.",
        "We'll remind you before you go. Plans change? Manage it in the app.",
        10.15,
        11.8,
      ),
    ];

class _Headline extends StatelessWidget {
  const _Headline({required this.index, required this.time});

  final int index;
  final FilmTime time;

  static const TextStyle _head = TextStyle(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w700,
    fontSize: 31,
    height: 37 / 31,
    letterSpacing: -0.9,
    color: _ink,
  );
  static const TextStyle _sub = TextStyle(
    fontFamily: 'Inter',
    fontSize: 15.5,
    height: 22 / 15.5,
    color: Color(0xFF5E5E5E),
  );

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    final (String head, String sub, double inAt, double outAt) = _heads[index];
    if (ft.t < inAt - 0.01 || ft.t > outAt + 0.4) {
      return const SizedBox.shrink();
    }
    final List<String> words = head.split(' ');
    final double subIn = ft.at(inAt + 0.12, 0.4, FilmTime.dec);
    final double subOut = ft.at(outAt, 0.18, FilmTime.acc);
    return Positioned(
      left: 24,
      right: 24,
      top: 606,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                height: 80,
                child: Wrap(
                  spacing: 8,
                  children: <Widget>[
                    for (int k = 0; k < words.length; k++)
                      _MaskedWord(
                        text: words[k],
                        style: _head,
                        time: ft,
                        rise: ft.at(inAt + 0.035 * k, 0.5, FilmTime.dec),
                        leave: ft.at(outAt + 0.015 * k, 0.2, FilmTime.acc),
                      ),
                  ],
                ),
              ),
              Opacity(
                opacity: (subIn - subOut).clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, ft.move(8 * (1 - subIn) - 6 * subOut)),
                  child: Text(sub, style: _sub),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MaskedWord extends StatelessWidget {
  const _MaskedWord({
    required this.text,
    required this.style,
    required this.time,
    required this.rise,
    required this.leave,
  });

  final String text;
  final TextStyle style;
  final FilmTime time;
  final double rise;
  final double leave;

  @override
  Widget build(BuildContext context) {
    final Widget word = Text(text, style: style);
    if (time.reduceMotion) {
      return Opacity(opacity: (rise - leave).clamp(0.0, 1.0), child: word);
    }
    return ClipRect(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: FractionalTranslation(
          translation: Offset(0, 1.15 * (1 - rise) - 1.15 * leave),
          child: word,
        ),
      ),
    );
  }
}

// ── Progress ───────────────────────────────────────────────────────────────

class _Progress extends StatelessWidget {
  const _Progress({required this.time});

  final FilmTime time;

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    final double opacity = ft.at(2.3, 0.3, FilmTime.dec) - ft.at(11.8, 0.2);
    final List<double> fill = <double>[
      ft.at(2.3, 2.5),
      ft.at(4.8, 2.5),
      ft.at(7.3, 2.4),
      ft.at(9.9, 1.9),
    ];
    return Positioned(
      left: 20,
      right: 20,
      top: 54,
      child: IgnorePointer(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Row(
            children: <Widget>[
              for (int i = 0; i < 4; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: SizedBox(
                      height: 3,
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          const ColoredBox(color: Color(0x1F222222)),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: fill[i],
                            child: const ColoredBox(color: _ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Business cards and the time sheet ──────────────────────────────────────

class _Biz {
  const _Biz(
    this.x,
    this.y,
    this.name,
    this.area,
    this.rating,
    this.kind,
    this.inAt,
  );

  final double x;
  final double y;
  final String name;
  final String area;
  final String rating;
  final GlassKind kind;

  /// When the ribbon passes behind it and it springs in.
  final double inAt;
}

const TextStyle _body = TextStyle(
  fontFamily: 'Inter',
  fontSize: 13,
  height: 18 / 13,
  color: _grey,
);

class _BizCard extends StatelessWidget {
  const _BizCard({required this.biz, required this.time});

  final _Biz biz;
  final FilmTime time;

  bool get _isSheet => biz.kind == GlassKind.beauty;

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    final double arrive = ft.reduceMotion
        ? ft.at(2.3, 0.15)
        : ft.spring(biz.inAt, springArrive);
    double opacity = arrive.clamp(0.0, 1.0);
    double dy = ft.move(18 * (1 - arrive));
    double scale = ft.reduceMotion ? 1 : 0.94 + 0.06 * arrive;
    Rect rect = Rect.fromLTWH(biz.x, biz.y, 212, 92);
    double radius = 16;

    if (_isSheet) {
      // The chosen card grows into the booking sheet.
      final double grow = ft.at(4.9, 0.5, FilmTime.std);
      rect = Rect.lerp(rect, const Rect.fromLTWH(16, 92, 358, 482), grow)!;
      radius = lerpDouble(16, 24, grow)!;
      final double leave = ft.at(7.45, 0.25, FilmTime.acc);
      opacity *= 1 - leave;
      scale *= 1 - ft.move(0.03 * leave);
    } else {
      // The other two drift, then step aside.
      final double float = ft.yoyo(3.0, 1.1);
      dy += biz.y < 300 ? -3 * float : 3 * float;
      final double leave = ft.at(4.85, 0.25, FilmTime.acc);
      opacity *= 1 - leave;
      dy += ft.move(10 * leave);
      scale *= 1 - ft.move(0.04 * leave);
    }
    if (opacity <= 0.001) return const SizedBox.shrink();

    final double face = 1 - (_isSheet ? ft.at(4.9, 0.12) : 0);
    return Positioned.fromRect(
      rect: rect,
      child: IgnorePointer(
        child: Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(
              scale: scale,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x0F000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                    BoxShadow(
                      color: Color(0x1A000000),
                      blurRadius: 24,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: <Widget>[
                    if (face > 0)
                      Opacity(
                        opacity: face,
                        child: _CardFace(biz: biz),
                      ),
                    if (_isSheet && ft.t >= 5.2) _Sheet(time: ft),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardFace extends StatelessWidget {
  const _CardFace({required this.biz});

  final _Biz biz;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 212,
    height: 92,
    child: Stack(
      children: <Widget>[
        Positioned(
          left: 12,
          top: 12,
          child: Container(
            width: 68,
            height: 68,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: biz.kind.light.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(12),
            ),
            child: BotaGlassIcon(biz.kind, size: 50, lite: true),
          ),
        ),
        Positioned(
          left: 92,
          top: 14,
          right: 10,
          child: Text(
            biz.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w600,
              fontSize: 15,
              height: 20 / 15,
              color: _ink,
            ),
          ),
        ),
        Positioned(left: 92, top: 36, child: Text(biz.area, style: _body)),
        Positioned(
          left: 92,
          top: 60,
          child: Row(
            children: <Widget>[
              const Icon(BotaIcons.starFill, size: 13, color: _ink),
              const SizedBox(width: 4),
              Text(
                biz.rating,
                style: _body.copyWith(color: _ink, fontWeight: FontWeight.w600),
              ),
              Text(' · Open now', style: _body),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.time});

  final FilmTime time;

  static const List<(String, String)> _days = <(String, String)>[
    ('Wed', '10'),
    ('Thu', '11'),
    ('Fri', '12'),
    ('Sat', '13'),
    ('Mon', '15'),
  ];
  static const List<String> _times = <String>[
    '9:00',
    '9:30',
    '10:00',
    '10:30',
    '11:00',
    '11:30',
    '2:00 PM',
    '2:30 PM',
    '4:00 PM',
  ];

  Widget _in(double at, Widget child) {
    final double p = time.at(at, 0.4, FilmTime.dec);
    return _Fade(opacity: p, dy: time.move(12 * (1 - p)), child: child);
  }

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    final double friday = ft.at(6.0, 0.2, FilmTime.std);
    final double press = ft.reduceMotion
        ? 0
        : ft.at(5.95, 0.1, FilmTime.std) - ft.at(6.05, 0.2, FilmTime.std);
    final double slot = ft.reduceMotion
        ? ft.at(6.62, 0.15)
        : ft.spring(6.62, springSelect);
    final double slotText = ft.at(6.66, 0.2, FilmTime.std);
    return SizedBox(
      width: 358,
      height: 482,
      child: Stack(
        children: <Widget>[
          Positioned(
            left: 20,
            top: 20,
            child: _in(
              5.25,
              const Text(
                'Lulit Beauty Salon',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 20,
                  height: 26 / 20,
                  color: _ink,
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            top: 48,
            child: _in(
              5.3,
              Text(
                'Hair styling · 60 min · Kazanchis',
                style: _body.copyWith(fontSize: 14, height: 20 / 14),
              ),
            ),
          ),
          for (int i = 0; i < _days.length; i++)
            Positioned(
              left: 19 + i * 66,
              top: 92,
              child: _in(
                5.32 + 0.03 * i,
                Transform.scale(
                  scale: i == 2 ? 1 - 0.03 * press : 1,
                  child: _Chip(
                    width: 56,
                    height: 64,
                    fill: i == 2 ? friday : 0,
                    fillColor: _ink,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          _days[i].$1,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            color: Color.lerp(
                              _ink.withValues(alpha: 0.75),
                              const Color(0xBFFFFFFF),
                              i == 2 ? friday : 0,
                            ),
                          ),
                        ),
                        Text(
                          _days[i].$2,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w700,
                            fontSize: 17,
                            color: Color.lerp(
                              _ink,
                              const Color(0xFFFFFFFF),
                              i == 2 ? friday : 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 20,
            top: 174,
            child: _in(
              5.35,
              Text(
                'Open times on Friday',
                style: _body.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
          ),
          for (int i = 0; i < _times.length; i++)
            if (!(i == 3 && ft.t >= 7.3))
              Positioned(
                left: 20 + (i % 3) * 109,
                top: 200 + (i ~/ 3) * 53,
                child: _in(
                  5.42 + 0.025 * i,
                  _Chip(
                    width: 100,
                    height: 44,
                    fill: i == 3 ? slot : 0,
                    fillColor: _violet,
                    child: Text(
                      _times[i],
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                        color: Color.lerp(
                          _ink,
                          const Color(0xFFFFFFFF),
                          i == 3 ? slotText : 0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.width,
    required this.height,
    required this.fill,
    required this.fillColor,
    required this.child,
  });

  final double width;
  final double height;

  /// How far the fill has swept in from the left, 0 to 1 (may overshoot).
  final double fill;
  final Color fillColor;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: const Color(0xFFFFFFFF),
      border: Border.all(color: const Color(0xFFDDDDDD)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: <Widget>[
        if (fill > 0)
          Positioned.fill(
            child: Transform.scale(
              scaleX: fill,
              alignment: Alignment.centerLeft,
              child: ColoredBox(color: fillColor),
            ),
          ),
        child,
      ],
    ),
  );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.drawn, this.opacity);

  final double drawn;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawn <= 0 || opacity <= 0) return;
    canvas.drawLine(
      const Offset(-20, 367),
      Offset(-20 + 66 * drawn, 367),
      Paint()
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..color = _violet.withValues(alpha: opacity),
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.drawn != drawn || old.opacity != opacity;
}

// ── The 10:30 slot becomes the ticket ──────────────────────────────────────

class _Morph extends StatelessWidget {
  const _Morph({required this.time});

  final FilmTime time;

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    if (ft.t < 7.3 || ft.t > 8.45) return const SizedBox.shrink();
    final double lift = ft.reduceMotion
        ? 0
        : ft.at(7.3, 0.18, FilmTime.std) * (1 - ft.at(7.45, 0.55));
    final double go = ft.at(7.45, 0.55, FilmTime.std);
    final Rect rect = Rect.lerp(
      const Rect.fromLTWH(36, 345, 100, 44),
      const Rect.fromLTWH(32, 128, 326, 392),
      go,
    )!;
    return Positioned.fromRect(
      rect: rect,
      child: Opacity(
        opacity: 1 - ft.at(8.25, 0.2),
        child: Transform.scale(
          scale: 1 + 0.06 * lift,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color.lerp(_violet, const Color(0xFFFFFFFF), go),
              borderRadius: BorderRadius.circular(lerpDouble(12, 20, go)!),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Color.lerp(
                    _violet.withValues(alpha: 0.35 * lift),
                    const Color(0x1F000000),
                    go,
                  )!,
                  blurRadius: lerpDouble(24, 16, go)!,
                  offset: Offset(0, lerpDouble(10, 6, go)!),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Ticket extends StatelessWidget {
  const _Ticket({required this.time});

  final FilmTime time;

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    Widget item(int i, Widget child) {
      final double p = ft.at(7.95 + 0.04 * i, 0.35, FilmTime.dec);
      return _Fade(opacity: p, dy: ft.move(10 * (1 - p)), child: child);
    }

    const TextStyle big = TextStyle(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w700,
      fontSize: 30,
      height: 36 / 30,
      letterSpacing: -0.8,
      color: _ink,
    );
    final double stubIn = ft.at(7.95, 0.25, FilmTime.dec);
    final double tear = ft.reduceMotion ? 0 : ft.spring(10.25, springTear);
    final double badge = ft.reduceMotion
        ? ft.at(9.95, 0.15)
        : ft.spring(9.95, springArrive);

    return SizedBox(
      width: 326,
      height: 392,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          // Top half.
          Positioned(
            left: 0,
            top: 0,
            width: 326,
            height: 222,
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xFFFFFFFF),
                border: Border(
                  top: BorderSide(color: Color(0xFFE2E2E2)),
                  left: BorderSide(color: Color(0xFFE2E2E2)),
                  right: BorderSide(color: Color(0xFFE2E2E2)),
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
            ),
          ),
          Positioned(
            left: 18,
            top: 18,
            child: item(
              0,
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: _violet,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const RibbonB(
                  size: 30,
                  front: Color(0xFFFFFFFF),
                  loop: _lilac,
                  fold: Color(0xFFEBE1FB),
                ),
              ),
            ),
          ),
          Positioned(
            left: 58,
            top: 22,
            child: item(
              1,
              const Text(
                'Lulit Beauty Salon',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  height: 22 / 15,
                  color: _ink,
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            top: 18,
            child: Opacity(
              opacity: badge.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: ft.reduceMotion ? 1 : 0.6 + 0.4 * badge,
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.only(left: 8, right: 12),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      CustomPaint(
                        size: const Size.square(18),
                        painter: _CheckPainter(
                          ft.at(10.05, 0.3, FilmTime.dec),
                          _deep,
                          2.6,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        'Confirmed',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: _deep,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 22,
            top: 64,
            child: item(
              2,
              Text(
                'Hair styling · 60 min',
                style: _body.copyWith(fontSize: 14, height: 20 / 14),
              ),
            ),
          ),
          Positioned(
            left: 22,
            top: 96,
            child: item(3, const Text('Fri 12 Dec', style: big)),
          ),
          Positioned(
            left: 22,
            top: 132,
            child: item(
              4,
              Text('10:30 AM', style: big.copyWith(color: _violet)),
            ),
          ),
          Positioned(
            left: 22,
            top: 182,
            child: item(
              5,
              Text(
                'Deposit',
                style: _body.copyWith(fontSize: 14, height: 20 / 14),
              ),
            ),
          ),
          Positioned(
            right: 22,
            top: 182,
            child: item(
              6,
              const Text(
                'ETB 150',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: _ink,
                ),
              ),
            ),
          ),
          // Stub, which tears a little when the booking is confirmed.
          Positioned(
            left: 0,
            top: 222,
            child: Opacity(
              opacity: stubIn,
              child: Transform.translate(
                offset: Offset(4 * tear, 10 * tear),
                child: Transform.rotate(
                  angle: -4 * math.pi / 180 * tear,
                  alignment: Alignment.topLeft,
                  child: _Stub(time: ft),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 210,
            child: Opacity(
              opacity: stubIn,
              child: CustomPaint(
                size: const Size(326, 24),
                painter: _PerfPainter(ft.reduceMotion ? 0 : ft.at(10.1, 0.4)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stub extends StatelessWidget {
  const _Stub({required this.time});

  final FilmTime time;

  @override
  Widget build(BuildContext context) {
    final FilmTime ft = time;
    final double press = ft.reduceMotion
        ? 0
        : ft.at(8.5, 0.1, FilmTime.std) - ft.at(8.6, 0.2, FilmTime.std);
    final double label = 1 - ft.at(8.55, 0.12);
    final double dots = ft.at(8.6, 0.12) - ft.at(9.45, 0.12);
    final double paid = ft.at(9.5, 0.15);
    final Color fill = Color.lerp(
      _violet,
      _deep,
      ft.at(9.45, 0.25, FilmTime.std),
    )!;
    return Container(
      width: 326,
      height: 170,
      decoration: const BoxDecoration(
        color: Color(0xFFFFFFFF),
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E2E2)),
          left: BorderSide(color: Color(0xFFE2E2E2)),
          right: BorderSide(color: Color(0xFFE2E2E2)),
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
      ),
      child: Stack(
        children: <Widget>[
          Positioned(
            left: 22,
            top: 30,
            child: Transform.scale(
              scale: 1 - 0.03 * press,
              child: Container(
                width: 282,
                height: 52,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Opacity(
                      opacity: label,
                      child: const Text(
                        'Pay deposit · ETB 150',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: Color(0xFFFFFFFF),
                        ),
                      ),
                    ),
                    Opacity(
                      opacity: dots.clamp(0.0, 1.0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (int i = 0; i < 3; i++)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: Transform.translate(
                                offset: Offset(
                                  0,
                                  -5 * ft.hops(8.65 + 0.1 * i, 0.5, 2),
                                ),
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFFFFFFF),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Opacity(
                      opacity: paid,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          CustomPaint(
                            size: const Size.square(20),
                            painter: _CheckPainter(
                              ft.at(9.52, 0.3, FilmTime.dec),
                              const Color(0xFFFFFFFF),
                              2.8,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Paid',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                              color: Color(0xFFFFFFFF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Positioned(
            left: 22,
            top: 96,
            child: Text(
              'The rest, ETB 450, you pay at the salon.',
              style: _body,
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.drawn, this.color, this.width);

  final double drawn;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawn <= 0) return;
    canvas.scale(size.width / 24);
    final Path check = Path()
      ..moveTo(5, 12.5)
      ..lineTo(10, 17)
      ..lineTo(19, 7);
    final PathMetric m = check.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * drawn),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.drawn != drawn;
}

/// The ticket's perforation: a white band, dashes and the two notches. The
/// dashes march once when the stub tears.
class _PerfPainter extends CustomPainter {
  _PerfPainter(this.march);

  final double march;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 326, 24),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final Paint dash = Paint()
      ..color = const Color(0xFFC9C9C9)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const double step = 286 * 0.025;
    final double shift = (march * 286 * 0.104) % step;
    for (double x = 20 + shift; x <= 306; x += step) {
      canvas.drawLine(Offset(x, 12), Offset(x + 0.3, 12), dash);
    }
    for (final double cx in <double>[0, 326]) {
      canvas.drawCircle(
        Offset(cx, 12),
        11,
        Paint()..color = const Color(0xFFFFFFFF),
      );
      canvas.drawCircle(
        Offset(cx, 12),
        11,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xFFE2E2E2),
      );
    }
  }

  @override
  bool shouldRepaint(_PerfPainter old) => old.march != march;
}

/// A finger tap: a grey ring that grows and fades.
class _TapRing extends StatelessWidget {
  const _TapRing({
    required this.x,
    required this.y,
    required this.at,
    required this.time,
  });

  final double x;
  final double y;
  final double at;
  final FilmTime time;

  @override
  Widget build(BuildContext context) {
    final double p = time.at(at, 0.45, FilmTime.dec);
    if (p <= 0 || p >= 1) return const SizedBox.shrink();
    return Positioned(
      left: x - 22,
      top: y - 22,
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.9 * (1 - p),
          child: Transform.scale(
            scale: 0.5 + 1.1 * p,
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Color(0x38222222),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
