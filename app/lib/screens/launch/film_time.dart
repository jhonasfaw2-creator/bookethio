import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

import '../../design_system/app_motion.dart';

/// Springs of the first-launch film, as duration and bounce (FOUNDATIONS,
/// "Motion tokens"; same model as SwiftUI `.spring(duration:bounce:)`).
final SpringDescription springSettle = SpringDescription.withDurationAndBounce(
  duration: const Duration(milliseconds: 500),
  bounce: 0.15,
);
final SpringDescription springArrive = SpringDescription.withDurationAndBounce(
  duration: const Duration(milliseconds: 500),
  bounce: 0.2,
);
final SpringDescription springSelect = SpringDescription.withDurationAndBounce(
  duration: const Duration(milliseconds: 400),
  bounce: 0.15,
);
final SpringDescription springTear = SpringDescription.withDurationAndBounce(
  duration: const Duration(milliseconds: 600),
  bounce: 0.25,
);

/// One moment of the film, in seconds, and how far each move has got.
///
/// The film is a pure function of time, like the GSAP timeline in the
/// approved prototype (`docs/design/prototypes/first-launch.html`): every
/// element asks "where am I at [t]?". With [reduceMotion] every move becomes
/// a 150 ms fade and nothing travels ([move] returns 0).
class FilmTime {
  const FilmTime(this.t, {this.reduceMotion = false});

  final double t;
  final bool reduceMotion;

  /// Progress of a move that starts at [start] and lasts [dur], 0 to 1.
  double at(double start, double dur, [Curve curve = Curves.linear]) {
    if (reduceMotion) {
      return ((t - start) / 0.15).clamp(0.0, 1.0);
    }
    return curve.transform(((t - start) / dur).clamp(0.0, 1.0));
  }

  /// A spring from 0 to 1 that starts at [start]; it may overshoot.
  double spring(double start, SpringDescription s) {
    if (reduceMotion) return at(start, 0.15);
    final double e = t - start;
    if (e <= 0) return 0;
    if (e > 3) return 1;
    return SpringSimulation(s, 0, 1, 0).x(e);
  }

  /// A distance that travels only when motion is allowed.
  double move(double v) => reduceMotion ? 0 : v;

  static const Curve dec = AppMotion.emDec;
  static const Curve acc = AppMotion.emAcc;
  static const Curve std = AppMotion.std;

  /// GSAP's `sine.inOut`.
  static const Curve sine = Curves.easeInOutSine;

  /// A yoyo: 0 → 1 → 0 between [start] and [start] + 2·[half].
  double yoyo(double start, double half) {
    if (reduceMotion) return 0;
    return at(start, half, sine) - at(start + half, half, sine);
  }

  /// Hops 0 → 1 → 0, [hops] times, each [period] long (the payment dots).
  double hops(double start, double period, int hops) {
    if (reduceMotion) return 0;
    final double e = t - start;
    if (e <= 0 || e >= period * hops) return 0;
    return math.sin(math.pi * e / period).abs();
  }
}

/// Where the splash and the welcome film start: the Ribbon B is already
/// whole, as the system launch screen shows it (Android 12 splash icon,
/// iOS LaunchScreen), so the hand-over to the app can't be seen. Apple: "a
/// launch screen ... nearly identical to the first screen of your app".
const double kNativeHandoff = 0.95;
