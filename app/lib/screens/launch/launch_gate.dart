import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design_system/app_colors.dart';
import '../../design_system/app_motion.dart';
import '../../services/auth_service.dart';
import '../../services/sign_in.dart';
import '../../services/welcome_preference.dart';
import '../session_home.dart';
import 'film_time.dart';
import 'launch_mark.dart';
import 'welcome_film.dart';

/// What the app opens on. First launch, signed out: the welcome film.
/// Otherwise the short splash, which lifts away to show the home that has
/// been loading underneath it.
class LaunchGate extends StatefulWidget {
  const LaunchGate({super.key, this.showFilm, this.home});

  /// Overrides the saved "seen the film" flag (tests).
  final bool? showFilm;

  /// Overrides the home screen (tests).
  final Widget? home;

  @override
  State<LaunchGate> createState() => _LaunchGateState();
}

class _LaunchGateState extends State<LaunchGate> {
  late bool _film =
      widget.showFilm ??
      (!WelcomePreference.instance.seen &&
          AuthService.instance.session == null);
  bool _splash = true;
  late final Widget _home =
      widget.home ?? sessionHome(AuthService.instance.session);

  void _leaveFilm({required bool signIn, bool business = false}) {
    WelcomePreference.instance.markSeen();
    setState(() {
      _film = false;
      _splash = false;
    });
    if (signIn || business) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (business) {
          startListingBusiness(context);
        } else {
          requireSignIn(context);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.base,
      child: _film
          ? WelcomeFilm(
              key: const ValueKey<String>('film'),
              onExplore: () => _leaveFilm(signIn: false),
              onSignIn: () => _leaveFilm(signIn: true),
              onBusiness: () => _leaveFilm(signIn: false, business: true),
            )
          : Stack(
              key: const ValueKey<String>('home'),
              children: <Widget>[
                Positioned.fill(child: _home),
                if (_splash)
                  Positioned.fill(
                    child: LaunchSplash(
                      onDone: () => setState(() => _splash = false),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// The returning user's splash: the Ribbon B writes itself and "Bota"
/// rises, then the violet lifts away like a sheet (500 ms, standard). Under
/// 2 seconds in all, so opening the app still feels instant.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({super.key, required this.onDone, this.debugTime});

  final VoidCallback onDone;

  /// Freezes the splash at this second (tests).
  final double? debugTime;

  /// When the violet starts to lift, and how long it takes.
  static const double liftAt = 1.45;
  static const double liftFor = 0.5;

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: ((LaunchSplash.liftAt + LaunchSplash.liftFor) * 1000)
          .round(),
    ),
  );

  @override
  void initState() {
    super.initState();
    if (widget.debugTime == null) {
      final double total =
          _c.duration!.inMilliseconds / 1000; // seconds in the splash
      _c.forward(from: kNativeHandoff / total).whenComplete(() {
        if (mounted) widget.onDone();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (BuildContext context, _) {
        final double t =
            widget.debugTime ?? _c.value * _c.duration!.inMilliseconds / 1000;
        final FilmTime ft = FilmTime(t, reduceMotion: reduce);
        final double lift = ft.at(
          LaunchSplash.liftAt,
          LaunchSplash.liftFor,
          FilmTime.std,
        );
        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final double s = math.min(
              box.maxWidth / kFilmFrame.width,
              box.maxHeight / kFilmFrame.height,
            );
            final double top = (box.maxHeight - kFilmFrame.height * s) / 2;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: IgnorePointer(
                ignoring: lift > 0.5,
                child: Opacity(
                  opacity: reduce ? 1 - lift : 1,
                  child: Transform.translate(
                    offset: Offset(0, reduce ? 0 : -box.maxHeight * lift),
                    child: ColoredBox(
                      color: AppColors.primary,
                      child: Stack(
                        children: <Widget>[
                          Positioned(
                            left: (box.maxWidth - 112 * s) / 2,
                            top:
                                top +
                                (336 +
                                        ft.move(
                                          -26 * ft.at(0.95, 0.45, FilmTime.std),
                                        )) *
                                    s,
                            child: LaunchMark(time: ft, size: 112 * s),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            top: top + 446 * s,
                            child: Center(
                              child: Transform.scale(
                                scale: s,
                                child: DefaultTextStyle(
                                  style: const TextStyle(
                                    decoration: TextDecoration.none,
                                  ),
                                  child: LaunchWord(time: ft),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
