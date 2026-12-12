import 'package:ethio_booking/design_system/app_colors.dart';
import 'package:ethio_booking/design_system/app_motion.dart';
import 'package:ethio_booking/design_system/app_theme.dart';
import 'package:ethio_booking/design_system/app_typography.dart';
import 'package:ethio_booking/design_system/widgets/bota_button.dart';
import 'package:ethio_booking/design_system/widgets/glass_icon.dart';
import 'package:ethio_booking/design_system/widgets/glass_surface.dart';
import 'package:ethio_booking/design_system/widgets/grouped_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: AppTheme.light(),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(
      body: Padding(padding: const EdgeInsets.all(20), child: child),
    ),
  ),
);

void main() {
  group('tokens', () {
    test('brand is BOTA violet, page is white, ink is #222', () {
      expect(AppColors.primary, const Color(0xFF914DE6));
      expect(AppColors.background, Colors.white);
      expect(AppColors.textPrimary, const Color(0xFF222222));
    });

    test('success and info fold into violet; warning is grey', () {
      expect(AppColors.success, AppColors.primary);
      expect(AppColors.info, AppColors.primary);
      expect(AppColors.warning.r, AppColors.warning.g);
    });

    test('type scale uses Inter with BOTA sizes', () {
      expect(AppTypography.hero.fontSize, 34);
      expect(AppTypography.screenTitle.fontSize, 30);
      expect(AppTypography.button.fontWeight, FontWeight.w600);
      expect(AppTypography.bodySmall.fontSize, greaterThanOrEqualTo(13));
      expect(AppTypography.bodyLarge.fontFamily, 'Inter');
    });

    test('curves match the prototypes', () {
      expect(AppMotion.emDec, const Cubic(0.05, 0.7, 0.1, 1));
      expect(AppMotion.springSnappy.bounce, closeTo(0.15, 1e-6));
    });

    test('theme buttons are 52 px pills', () {
      final ThemeData t = AppTheme.light();
      final ButtonStyle s = t.filledButtonTheme.style!;
      expect(s.minimumSize!.resolve(<WidgetState>{})!.height, 52);
      expect(s.shape!.resolve(<WidgetState>{}), isA<StadiumBorder>());
    });
  });

  group('BotaButton', () {
    testWidgets('fires when enabled and is 52 px tall', (tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(BotaButton(label: 'Book', onPressed: () => taps++)),
      );
      expect(tester.getSize(find.byType(BotaButton)).height, 52);
      await tester.tap(find.text('Book'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('disabled button ignores taps and says so', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(const BotaButton(label: 'Book', onPressed: null)),
      );
      expect(
        tester.getSemantics(find.byType(BotaButton)),
        matchesSemantics(isButton: true, hasEnabledState: true),
      );
      handle.dispose();
    });

    testWidgets('loading hides the label and blocks taps', (tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(
          BotaButton(
            label: 'Book',
            loading: true,
            semanticsLabel: 'Booking',
            onPressed: () => taps++,
          ),
        ),
      );
      expect(find.text('Book'), findsNothing);
      await tester.tap(find.byType(BotaButton));
      await tester.pump(const Duration(milliseconds: 100));
      expect(taps, 0);
      // Stop the endless dots so the test can finish.
      await tester.pumpWidget(_host(const SizedBox()));
    });

    testWidgets('waking up plays the sweep, not under reduce motion', (
      tester,
    ) async {
      Future<void> wake({required bool reduce}) async {
        await tester.pumpWidget(
          _host(
            const BotaButton(label: 'Go', onPressed: null),
            reduceMotion: reduce,
          ),
        );
        await tester.pumpWidget(
          _host(
            BotaButton(label: 'Go', onPressed: () {}),
            reduceMotion: reduce,
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }

      bool sweeping() => find
          .descendant(
            of: find.byType(BotaButton),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).gradient != null,
            ),
          )
          .evaluate()
          .isNotEmpty;

      await wake(reduce: false);
      expect(sweeping(), isTrue);
      await tester.pumpAndSettle();
      expect(sweeping(), isFalse);

      await tester.pumpWidget(_host(const SizedBox()));
      await wake(reduce: true);
      expect(sweeping(), isFalse);
    });
  });

  group('GroupedFields', () {
    testWidgets('rows are at least 60 px and take typing', (tester) async {
      final TextEditingController phone = TextEditingController();
      final TextEditingController name = TextEditingController();
      await tester.pumpWidget(
        _host(
          GroupedFields(
            fields: <GroupedField>[
              GroupedField(label: 'Phone', controller: phone, prefix: '+251'),
              GroupedField(label: 'Name', controller: name),
            ],
          ),
        ),
      );
      expect(find.text('+251'), findsOneWidget);
      await tester.tap(find.text('Name'));
      await tester.enterText(find.byType(TextField).last, 'Selam');
      expect(name.text, 'Selam');
      final double h = tester.getSize(find.byType(GroupedFields)).height;
      expect(h, greaterThanOrEqualTo(121));
    });

    testWidgets('error text shows under the group', (tester) async {
      await tester.pumpWidget(
        _host(
          GroupedFields(
            errorText: 'Check the number',
            fields: <GroupedField>[
              GroupedField(label: 'Phone', controller: TextEditingController()),
            ],
          ),
        ),
      );
      expect(find.text('Check the number'), findsOneWidget);
    });
  });

  group('glass', () {
    testWidgets('every glass icon paints, full and lite', (tester) async {
      await tester.pumpWidget(
        _host(
          Wrap(
            children: <Widget>[
              for (final GlassKind k in GlassKind.values) ...<Widget>[
                BotaGlassIcon(k),
                BotaGlassIcon(k, lite: true, size: 34),
              ],
            ],
          ),
        ),
      );
      expect(
        find.byType(BotaGlassIcon),
        findsNWidgets(GlassKind.values.length * 2),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('lite glass has no blur', (tester) async {
      await tester.pumpWidget(
        _host(const GlassSurface(lite: true, child: SizedBox(height: 62))),
      );
      expect(find.byType(BackdropFilter), findsNothing);
      await tester.pumpWidget(
        _host(const GlassSurface(lite: false, child: SizedBox(height: 62))),
      );
      expect(find.byType(BackdropFilter), findsOneWidget);
    });
  });
}
