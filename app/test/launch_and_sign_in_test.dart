import 'package:ethio_booking/screens/launch/film_time.dart';
import 'package:ethio_booking/screens/launch/launch_gate.dart';
import 'package:ethio_booking/screens/launch/welcome_film.dart';
import 'package:ethio_booking/services/welcome_preference.dart';
import 'package:ethio_booking/widgets/auth_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) => MaterialApp(home: child);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('first-launch film', () {
    testWidgets('every beat draws without errors', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (double t = 0; t <= kFilmEnd; t += 0.35) {
        await tester.pumpWidget(
          _app(FilmFrame(time: FilmTime(t), onExplore: () {}, onSignIn: () {})),
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduce motion draws every beat too', (
      WidgetTester tester,
    ) async {
      for (double t = 0; t <= kFilmEnd; t += 0.5) {
        await tester.pumpWidget(
          _app(
            FilmFrame(
              time: FilmTime(t, reduceMotion: true),
              onExplore: () {},
              onSignIn: () {},
            ),
          ),
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('the buttons work once they show', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      int explore = 0;
      int signIn = 0;
      await tester.pumpWidget(
        _app(
          FilmFrame(
            time: const FilmTime(4),
            onExplore: () => explore++,
            onSignIn: () => signIn++,
          ),
        ),
      );
      expect(find.text('place.'), findsOneWidget);
      await tester.tap(find.text('Explore BOTA'));
      await tester.tap(find.text('Sign in'));
      expect((explore, signIn), (1, 1));
    });

    test('timing helper: fades under reduce motion, springs settle', () {
      expect(const FilmTime(1.0).at(0.5, 1), closeTo(0.5, 1e-9));
      expect(
        const FilmTime(0.6, reduceMotion: true).at(0.5, 1),
        closeTo(0.1 / 0.15, 1e-9),
      );
      expect(const FilmTime(0.5).move(10), 10);
      expect(const FilmTime(0.5, reduceMotion: true).move(10), 0);
      expect(const FilmTime(3).spring(0, springArrive), closeTo(1, 0.01));
    });
  });

  group('launch gate', () {
    testWidgets('first launch plays the film; Explore saves it as seen', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(const LaunchGate(showFilm: true, home: Text('HOME'))),
      );
      expect(find.byType(WelcomeFilm), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.tap(find.text('Explore BOTA'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('HOME'), findsOneWidget);
      expect(find.byType(WelcomeFilm), findsNothing);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('prefs.seen_welcome'), isTrue);
      expect(WelcomePreference.instance.seen, isTrue);
    });

    testWidgets('returning: a short splash, then home', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(const LaunchGate(showFilm: false, home: Text('HOME'))),
      );
      expect(find.byType(LaunchSplash), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2100));
      await tester.pump();
      expect(find.byType(LaunchSplash), findsNothing);
      expect(find.text('HOME'), findsOneWidget);
    });
  });

  group('sign-in parts', () {
    test('phone digits show in threes; pasted 0 or 251 is dropped', () {
      final PhoneGroupingFormatter f = PhoneGroupingFormatter();
      TextEditingValue type(String s) =>
          f.formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: s));
      expect(type('911234567').text, '911 234 567');
      expect(type('0911234567').text, '911 234 567');
      expect(type('+251 911 234 567').text, '911 234 567');
      expect(type('9112').text, '911 2');
      expect(type('91123456789').text, '911 234 567');
    });

    testWidgets('the phone field hands back digits only', (
      WidgetTester tester,
    ) async {
      final TextEditingController c = TextEditingController();
      String? last;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: EthiopianPhoneField(
              controller: c,
              onChanged: (String v) => last = v,
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '911223344');
      expect(c.text, '911223344');
      expect(last, '911223344');
      expect(find.text('911 223 344'), findsOneWidget);
    });

    testWidgets('a pasted code fills all six boxes and completes', (
      WidgetTester tester,
    ) async {
      String? done;
      await tester.pumpWidget(
        _app(Scaffold(body: OtpInput(onCompleted: (String c) => done = c))),
      );
      await tester.enterText(find.byType(TextField), '338386');
      await tester.pump();
      expect(done, '338386');
      for (final String d in '338386'.split('').toSet()) {
        expect(find.text(d), findsWidgets);
      }
    });

    testWidgets('a wrong code clears the boxes', (WidgetTester tester) async {
      Widget input(bool error) => _app(
        Scaffold(
          body: OtpInput(hasError: error, onCompleted: (_) {}),
        ),
      );
      await tester.pumpWidget(input(false));
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pumpWidget(input(true));
      // Past the shake (the cursor keeps blinking, so never "settles").
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
