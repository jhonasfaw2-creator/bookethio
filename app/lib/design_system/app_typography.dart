import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Design-system typography tokens for Ethio Booking (§3).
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
  static const List<String> fontFamilyFallback = <String>[
    'Noto Sans Ethiopic',
  ];

  /// Extra line height added per style when rendering Amharic (§3.3).
  static const double amharicLineHeightDelta = 2.0;

  // ── Type scale (size / line height / weight — §3.2) ──────────────────────
  /// Onboarding slides only.
  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 32,
    height: 40 / 32,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// Screen titles, dialog and sheet titles.
  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 24,
    height: 32 / 24,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// Section headers.
  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// Card titles, list item titles, app bar titles.
  static const TextStyle titleSmall = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// Primary body, list subtitles.
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 16,
    height: 24 / 16,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// Default body, input values.
  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 14,
    height: 22 / 14,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// Captions, timestamps, badge text. Absolute minimum size.
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 12,
    height: 18 / 12,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  /// Buttons, tabs, chips.
  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// Overlines ("CATEGORY", "DATE"), badges.
  static const TextStyle labelMedium = TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  /// Bottom-nav labels, helper text.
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
