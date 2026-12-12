import 'package:flutter/material.dart';

/// Design-system color tokens for BOTA.
///
/// Source of truth: docs/DESIGN_SYSTEM.md §2. Widgets should consume these
/// via [AppColors] (or the Material theme), never via hard-coded hex values.
@immutable
final class AppColors {
  const AppColors._();

  // ── Brand ────────────────────────────────────────────────────────────────
  // Three colours only (owner, 2026-12-12): violet, ink/greys, white. Red is
  // kept for destructive actions and errors. A new hue needs the owner's yes.
  // Source: docs/design/FOUNDATIONS.md.

  /// BOTA violet: primary actions, active tab, selected rings.
  static const Color primary = Color(0xFF914DE6);

  /// Pressed violet, and violet text on light tints (passes AA on white).
  static const Color primaryHover = Color(0xFF7A30CA);

  /// Violet tint: held/upcoming rows, selected cards, chips.
  static const Color primarySoft = Color(0xFFF5F1FC);

  /// Slightly stronger tint: progress tracks, selected borders on tint.
  static const Color primaryMuted = Color(0xFFE4D6F8);

  /// Text and icons rendered on top of [primary].
  static const Color onPrimary = Colors.white;

  // ── Surfaces & structure ─────────────────────────────────────────────────
  /// App background: plain white, like the prototypes.
  static const Color background = Colors.white;

  /// Cards, sheets, inputs, dialogs.
  static const Color surface = Colors.white;

  /// Quiet fills: segmented control track, skeletons, disabled fills.
  static const Color surfaceAlt = Color(0xFFF4F4F6);

  /// Hairline dividers and resting card borders.
  static const Color border = Color(0xFFECECEF);

  /// Grouped-field outline and outlined chips.
  static const Color borderStrong = Color(0xFFB9B9BE);

  /// Modal scrim behind dialogs and bottom sheets.
  static const Color backdrop = Color(0x520A0A0E);

  // ── Text ─────────────────────────────────────────────────────────────────
  /// Ink: headings, body, focus rings, the selected chip fill.
  static const Color textPrimary = Color(0xFF222222);

  /// Supporting text, captions, timestamps.
  static const Color textSecondary = Color(0xFF6A6A6A);

  /// Input placeholder text and disabled labels.
  static const Color textPlaceholder = Color(0xFF9A9AA0);

  // ── Disabled primary button ─────────────────────────────────────────────
  static const Color disabledFill = Color(0xFFE6E6EA);

  // ── Semantic (folded into the three colours) ────────────────────────────
  // Success and info are violet; warning is neutral grey. The names stay so
  // the screens built before the redesign keep compiling.
  static const Color success = primary;
  static const Color successSoft = primarySoft;
  static const Color onSuccessSoft = primaryHover;

  static const Color warning = Color(0xFF5E5E66);
  static const Color warningSoft = Color(0xFFF1F1F4);
  static const Color onWarningSoft = Color(0xFF5E5E66);

  static const Color error = Color(0xFFD92D20);
  static const Color errorSoft = Color(0xFFFDECEC);
  static const Color onErrorSoft = Color(0xFFB42318);

  static const Color info = primary;
  static const Color infoSoft = primarySoft;
  static const Color onInfoSoft = primaryHover;

  /// Rating stars: ink, like the prototypes. The number carries the meaning.
  static const Color star = textPrimary;

  // ── Elevation (minimal, neutral shadows only — §6) ───────────────────────
  /// Hairline card border; preferred over shadows for resting cards.
  static const List<BoxShadow> elevationNone = <BoxShadow>[];

  /// Sticky bars and floating cards above a list.
  static const List<BoxShadow> elevationLow = <BoxShadow>[
    BoxShadow(offset: Offset(0, 1), blurRadius: 2, color: Color(0x0D1E0A3C)),
    BoxShadow(offset: Offset(0, 1), blurRadius: 3, color: Color(0x0F1E0A3C)),
  ];

  /// Dropdown menus, snackbars, FAB.
  static const List<BoxShadow> elevationMedium = <BoxShadow>[
    BoxShadow(offset: Offset(0, 4), blurRadius: 12, color: Color(0x1A1E0A3C)),
  ];

  /// Dialogs and bottom sheets (pair with [backdrop] scrim).
  static const List<BoxShadow> elevationHigh = <BoxShadow>[
    BoxShadow(offset: Offset(0, 8), blurRadius: 24, color: Color(0x241E0A3C)),
  ];
}
