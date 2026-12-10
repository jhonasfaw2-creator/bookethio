import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_colors.dart';
import 'app_typography.dart';

/// Assembles the app-wide Material [ThemeData] from design tokens (§25).
///
/// Nothing in this file is screen-specific — screens consume `Theme.of`
/// plus the token classes, so the theme can be re-skinned in one place.
final class AppTheme {
  const AppTheme._();

  static const Locale defaultLocale = Locale('en');

  /// Supported locales: English first, Amharic fully supported.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('am'),
  ];

  /// Localization delegate hooks — wire real `.arb` files here later. The
  /// Amharic delegates satisfy the framework's required localization set
  /// (see their doc comments at the bottom of this file).
  static const Iterable<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        DefaultMaterialLocalizations.delegate,
        AmharicMaterialLocalizationsDelegate(),
        DefaultWidgetsLocalizations.delegate,
        AmharicWidgetsLocalizationsDelegate(),
        GlobalCupertinoLocalizations.delegate,
      ];

  static ThemeData light() {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      secondary: AppColors.primary,
      onSecondary: AppColors.onPrimary,
      error: AppColors.error,
      onError: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
    );

    final TextTheme textTheme = AppTypography.textTheme;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      // InkRipple (not InkSparkle): InkSparkle has a known null-check crash
      // in the gestures pipeline ("Exception caught by gestures library —
      // Null check operator used on a null value" on every tap) on some
      // Android/Flutter combos. InkRipple is the safe M3 ripple with
      // identical InkWell semantics everywhere else.
      splashFactory: InkRipple.splashFactory,
      visualDensity: VisualDensity.standard,
      textTheme: textTheme,
      iconTheme: const IconThemeData(size: 24, color: AppColors.textSecondary),

      // ── AppBar ──────────────────────────────────────────────────────────
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: AppTypography.titleSmall,
        iconTheme: IconThemeData(size: 24, color: AppColors.textPrimary),
      ),

      // ── Cards: white surface, subtle border, no resting shadow (§10) ────
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
      ),

      // ── Buttons: radius 12, 48px standard height, no shadows (§8) ───────
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          disabledBackgroundColor: AppColors.surfaceAlt,
          disabledForegroundColor: AppColors.textSecondary,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: AppTypography.labelLarge,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.borderStrong),
          ),
          textStyle: AppTypography.labelLarge,
          side: const BorderSide(color: AppColors.borderStrong),
          elevation: 0,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: AppTypography.labelLarge,
        ),
      ),

      // ── Inputs: outlined, static labels — no floating labels (§9) ───────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: AppTypography.bodyMedium.copyWith(
          color: AppColors.textPlaceholder,
        ),
        labelStyle: AppTypography.labelSmall.copyWith(
          color: AppColors.textSecondary,
        ),
        helperStyle: AppTypography.labelSmall,
        errorStyle: AppTypography.labelSmall.copyWith(color: AppColors.error),
        border: _inputBorder(AppColors.borderStrong),
        enabledBorder: _inputBorder(AppColors.borderStrong),
        focusedBorder: _inputBorder(AppColors.primary, width: 2),
        errorBorder: _inputBorder(AppColors.error),
        focusedErrorBorder: _inputBorder(AppColors.error, width: 2),
        disabledBorder: _inputBorder(AppColors.border),
      ),

      // ── Chips: stadium radius (§11) ─────────────────────────────────────
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        selectedColor: AppColors.primarySoft,
        checkmarkColor: AppColors.primary,
        labelStyle: AppTypography.labelLarge.copyWith(
          color: AppColors.textSecondary,
        ),
        secondaryLabelStyle: AppTypography.labelLarge.copyWith(
          color: AppColors.primary,
        ),
        side: const BorderSide(color: AppColors.borderStrong),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),

      // ── Bottom navigation (§13) ─────────────────────────────────────────
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.primarySoft,
        height: 64,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final bool selected = states.contains(WidgetState.selected);
          return AppTypography.labelSmall.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? AppColors.primary : AppColors.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final bool selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? AppColors.primary : AppColors.textSecondary,
          );
        }),
      ),

      // ── Dialogs & sheets (§14–15) ───────────────────────────────────────
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titleTextStyle: AppTypography.titleLarge,
        contentTextStyle: AppTypography.bodyLarge.copyWith(
          color: AppColors.textSecondary,
        ),
        elevation: 8,
        shadowColor: const Color(0x24111827),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: AppColors.backdrop,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        showDragHandle: true,
        dragHandleColor: AppColors.borderStrong,
        dragHandleSize: Size(32, 4),
      ),

      // ── Snackbars (§18.4) ───────────────────────────────────────────────
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.textPrimary,
        contentTextStyle: AppTypography.bodyMedium.copyWith(
          color: Colors.white,
        ),
        actionTextColor: const Color(0xFFA5B4FC),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),

      // ── Tabs (§12) ──────────────────────────────────────────────────────
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.primary,
        unselectedLabelColor: AppColors.textSecondary,
        labelStyle: AppTypography.labelLarge,
        unselectedLabelStyle: AppTypography.labelLarge,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
      ),

      // ── Dividers ────────────────────────────────────────────────────────
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );
}

/// Placeholder Amharic localizations: BookEthio screens localize copy
/// themselves via `Localizations.localeOf`, so only the framework-REQUIRED
/// delegate set is provided here — Material/Widgets strings fall back to
/// the English defaults. Without these, setting `MaterialApp.locale:
/// Locale('am')` crashes Localizations (no delegate would support 'am').
/// Swap for generated `.arb` delegates when l10n lands (§3.3).
class _AmharicMaterialLocalizations extends DefaultMaterialLocalizations {
  const _AmharicMaterialLocalizations();
}

class AmharicMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const AmharicMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'am';

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      Future<MaterialLocalizations>.value(
        const _AmharicMaterialLocalizations(),
      );

  @override
  bool shouldReload(AmharicMaterialLocalizationsDelegate old) => false;
}

class _AmharicWidgetsLocalizations extends DefaultWidgetsLocalizations {
  const _AmharicWidgetsLocalizations();
}

class AmharicWidgetsLocalizationsDelegate
    extends LocalizationsDelegate<WidgetsLocalizations> {
  const AmharicWidgetsLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'am';

  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      Future<WidgetsLocalizations>.value(const _AmharicWidgetsLocalizations());

  @override
  bool shouldReload(AmharicWidgetsLocalizationsDelegate old) => false;
}
