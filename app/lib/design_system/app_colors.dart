import 'package:flutter/material.dart';

/// Design-system color tokens for Ethio Booking.
///
/// Source of truth: docs/DESIGN_SYSTEM.md §2. Widgets should consume these
/// via [AppColors] (or the Material theme), never via hard-coded hex values.
@immutable
final class AppColors {
  const AppColors._();

  // ── Brand ────────────────────────────────────────────────────────────────
  /// Deep indigo primary — primary actions, active nav, links.
  static const Color primary = Color(0xFF4F46E5);

  /// Pressed / hover state of primary elements.
  static const Color primaryHover = Color(0xFF4338CA);

  /// Tinted indigo containers: selected chips, icon backgrounds, highlights.
  static const Color primarySoft = Color(0xFFEEF2FF);

  /// Text and icons rendered on top of [primary].
  static const Color onPrimary = Colors.white;

  // ── Surfaces & structure ─────────────────────────────────────────────────
  /// App background — cool off-white slate.
  static const Color background = Color(0xFFF8FAFC);

  /// Cards, sheets, inputs, dialogs.
  static const Color surface = Colors.white;

  /// Disabled fills, skeleton base, empty-state art.
  static const Color surfaceAlt = Color(0xFFF1F5F9);

  /// Subtle card / divider border.
  static const Color border = Color(0xFFE2E8F0);

  /// Emphasized input borders.
  static const Color borderStrong = Color(0xFFCBD5E1);

  /// Modal scrim behind dialogs and bottom sheets.
  static const Color backdrop = Color(0x801E293B);

  // ── Text ─────────────────────────────────────────────────────────────────
  /// Headings and primary body text.
  static const Color textPrimary = Color(0xFF111827);

  /// Supporting text, captions, timestamps.
  static const Color textSecondary = Color(0xFF6B7280);

  /// Input placeholder text.
  static const Color textPlaceholder = Color(0xFF9CA3AF);

  // ── Semantic ─────────────────────────────────────────────────────────────
  static const Color success = Color(0xFF16A34A);
  static const Color successSoft = Color(0xFFDCFCE7);
  static const Color onSuccessSoft = Color(0xFF166534);

  static const Color warning = Color(0xFFD97706);
  static const Color warningSoft = Color(0xFFFEF3C7);
  static const Color onWarningSoft = Color(0xFF92400E);

  static const Color error = Color(0xFFDC2626);
  static const Color errorSoft = Color(0xFFFEE2E2);
  static const Color onErrorSoft = Color(0xFF991B1B);

  static const Color info = Color(0xFF2563EB);
  static const Color infoSoft = Color(0xFFDBEAFE);
  static const Color onInfoSoft = Color(0xFF1E40AF);

  /// Rating stars only — decorative, the numeric rating carries the meaning.
  static const Color star = Color(0xFFF59E0B);

  // ── Elevation (minimal, neutral shadows only — §6) ───────────────────────
  /// Hairline card border; preferred over shadows for resting cards.
  static const List<BoxShadow> elevationNone = <BoxShadow>[];

  /// Sticky bars and floating cards above a list.
  static const List<BoxShadow> elevationLow = <BoxShadow>[
    BoxShadow(offset: Offset(0, 1), blurRadius: 2, color: Color(0x0D111827)),
    BoxShadow(offset: Offset(0, 1), blurRadius: 3, color: Color(0x0F111827)),
  ];

  /// Dropdown menus, snackbars, FAB.
  static const List<BoxShadow> elevationMedium = <BoxShadow>[
    BoxShadow(offset: Offset(0, 4), blurRadius: 12, color: Color(0x1A111827)),
  ];

  /// Dialogs and bottom sheets (pair with [backdrop] scrim).
  static const List<BoxShadow> elevationHigh = <BoxShadow>[
    BoxShadow(offset: Offset(0, 8), blurRadius: 24, color: Color(0x24111827)),
  ];
}
