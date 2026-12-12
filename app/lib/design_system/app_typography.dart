import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Design-system typography tokens for BOTA.
///
/// Latin: Inter. Amharic: Noto Sans Ethiopic via [fontFamilyFallback] so mixed
/// strings ("ሰዓት · 3:00 PM") resolve per glyph. Amharic line height gets +2px
/// when the locale is `am` (see [localized]).
@immutable
final class AppTypography {
  const AppTypography._();

  /// Latin primary typeface. Declare `Noto Sans Ethiopic` in pubspec as the
  /// fallback family so Ethiopic glyphs resolve without per-Text widget code.
  static const String fontFamily = 'Inter';

  /// Ordered font fallback chain — Inter first, Ethiopic second.
  static const List<String> fontFamilyFallback = <String>['Noto Sans Ethiopic'];

  /// Extra line height added per style when rendering Amharic (§3.3).
  static const double amharicLineHeightDelta = 2.0;

  // ── Type scale (BOTA, from the approved prototypes) ─────────────────────
  /// Home greeting and first-launch lines. 34/40, tight.
  static const TextStyle hero = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 34,
    height: 40 / 34,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.9,
    color: AppColors.textPrimary,
  );

  /// Big screen titles ("Bookings", "What do you offer?"). 30/36.
  static const TextStyle screenTitle = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 30,
    height: 36 / 30,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.8,
    color: AppColors.textPrimary,
  );

  /// Section heads and sheet titles. 22/28.
  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 22,
    height: 28 / 22,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
  );

  /// Labels on 52 px buttons.
  static const TextStyle button = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 16,
    height: 20 / 16,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// Onboarding slides only.
  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 34,
    height: 40 / 34,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.9,
    color: AppColors.textPrimary,
  );

  /// Screen titles in older screens, dialog titles.
  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    color: AppColors.textPrimary,
  );

  /// Card heads.
  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 20,
    height: 26 / 20,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: AppColors.textPrimary,
  );

  /// Row titles, app bar titles.
  static const TextStyle titleSmall = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 17,
    height: 24 / 17,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: AppColors.textPrimary,
  );

  /// Primary body, input values.
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// Default body.
  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// Captions, timestamps. Absolute minimum size.
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 13,
    height: 19 / 13,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  /// Chips, tabs, small buttons.
  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// Badges, small chips.
  static const TextStyle labelMedium = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  /// Tab labels, helper text.
  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  /// Returns the text theme adjusted for [locale].
  ///
  /// Amharic Ethiopic glyphs run taller than Latin, so every style gets
  /// +2px line height in the `am` locale (§3.3). Styles already carry
  /// explicit `height` multipliers; here we shift the computed line height.
  static TextTheme localized(TextTheme base, Locale? locale) {
    if (locale?.languageCode.toLowerCase() != 'am') return base;
    TextStyle adjust(TextStyle s) => s.copyWith(
      fontSize: s.fontSize,
      height: s.height != null && s.fontSize != null
          ? (s.fontSize! * s.height! + amharicLineHeightDelta) / s.fontSize!
          : null,
    );
    return base.copyWith(
      displayLarge: adjust(base.displayLarge ?? display),
      displayMedium: adjust(base.displayMedium ?? display),
      displaySmall: adjust(base.displaySmall ?? display),
      headlineLarge: adjust(base.headlineLarge ?? titleLarge),
      headlineMedium: adjust(base.headlineMedium ?? titleLarge),
      headlineSmall: adjust(base.headlineSmall ?? titleMedium),
      titleLarge: adjust(base.titleLarge ?? titleLarge),
      titleMedium: adjust(base.titleMedium ?? titleMedium),
      titleSmall: adjust(base.titleSmall ?? titleSmall),
      bodyLarge: adjust(base.bodyLarge ?? bodyLarge),
      bodyMedium: adjust(base.bodyMedium ?? bodyMedium),
      bodySmall: adjust(base.bodySmall ?? bodySmall),
      labelLarge: adjust(base.labelLarge ?? labelLarge),
      labelMedium: adjust(base.labelMedium ?? labelMedium),
      labelSmall: adjust(base.labelSmall ?? labelSmall),
    );
  }

  /// Builds the app `TextTheme` from the token scale above.
  static TextTheme get textTheme => TextTheme(
    displayLarge: display,
    displayMedium: screenTitle,
    displaySmall: sectionTitle,
    headlineLarge: titleLarge,
    headlineMedium: titleLarge,
    titleLarge: titleLarge,
    titleMedium: titleMedium,
    titleSmall: titleSmall,
    bodyLarge: bodyLarge,
    bodyMedium: bodyMedium,
    bodySmall: bodySmall,
    labelLarge: labelLarge,
    labelMedium: labelMedium,
    labelSmall: labelSmall,
  );
}
