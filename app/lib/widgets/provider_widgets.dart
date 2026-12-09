import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/provider_models.dart';
import 'verified_badge.dart';

/// Shared building blocks for the provider (business) side of BookEthio.
///
/// Kept in one file because these pieces are small, tightly coupled to the
/// provider models, and almost always used together — one import per screen.

// ── Status pill ───────────────────────────────────────────────────────────

/// Colour-coded pill for a [ProviderAppointmentStatus].
///
/// Operational rather than decorative: pending reads amber (needs a decision),
/// in-progress reads blue (happening now), completed green, cancelled/no-show
/// grey/red so a provider can scan a day at a glance.
class AppointmentStatusPill extends StatelessWidget {
  const AppointmentStatusPill({super.key, required this.status});

  final ProviderAppointmentStatus status;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg) = switch (status) {
      ProviderAppointmentStatus.pending => (
          AppColors.onWarningSoft,
          AppColors.warningSoft,
        ),
      ProviderAppointmentStatus.confirmed => (
          AppColors.onInfoSoft,
          AppColors.infoSoft,
        ),
      ProviderAppointmentStatus.inProgress => (
          AppColors.onPrimary,
          AppColors.primary,
        ),
      ProviderAppointmentStatus.completed => (
          AppColors.onSuccessSoft,
          AppColors.successSoft,
        ),
      ProviderAppointmentStatus.cancelled ||
      ProviderAppointmentStatus.declined ||
      ProviderAppointmentStatus.expired => (
          AppColors.textSecondary,
          AppColors.surfaceAlt,
        ),
      ProviderAppointmentStatus.noShow => (
          AppColors.onErrorSoft,
          AppColors.errorSoft,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: AppTypography.labelSmall.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ── Initial avatar ────────────────────────────────────────────────────────

/// Square initial avatar for customers / business identity (§10.1 placeholder
/// language). Deterministic tint keeps the list lively without images.
class ProviderAvatar extends StatelessWidget {
  const ProviderAvatar({
    super.key,
    required this.initial,
    this.size = 44,
    this.radius = 12,
    this.seed = 0,
  });

  final String initial;
  final double size;
  final double radius;

  /// Rotates through a small soft palette so adjacent rows differ.
  final int seed;

  static const List<(Color, Color)> _palette = <(Color, Color)>[
    (AppColors.primary, AppColors.primarySoft),
    (AppColors.onInfoSoft, AppColors.infoSoft),
    (AppColors.onSuccessSoft, AppColors.successSoft),
    (AppColors.onWarningSoft, AppColors.warningSoft),
  ];

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg) = _palette[seed % _palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(
        initial,
        style: AppTypography.titleSmall.copyWith(color: fg),
      ),
    );
  }
}

// ── Quick action button ───────────────────────────────────────────────────

/// Icon-over-label action used in the dashboard's quick-action row.
class ProviderQuickAction extends StatelessWidget {
  const ProviderQuickAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Filled (primary) styling for the single most important action.
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final Color background =
        primary ? AppColors.primary : AppColors.surface;
    final Color foreground =
        primary ? AppColors.onPrimary : AppColors.primary;
    final Color border =
        primary ? AppColors.primary : AppColors.border;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 22, color: foreground),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelSmall.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Stat card ─────────────────────────────────────────────────────────────

/// Compact metric tile for the dashboard headline row.
class ProviderStatCard extends StatelessWidget {
  const ProviderStatCard({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.accent = AppColors.primary,
    this.accentSoft = AppColors.primarySoft,
  });

  final IconData icon;

  /// The number / money string, rendered large and prominent.
  final String value;
  final String label;
  final Color accent;
  final Color accentSoft;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accentSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTypography.titleLarge.copyWith(fontSize: 22),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall,
          ),
        ],
      ),
    );
  }
}

// ── Availability indicator ────────────────────────────────────────────────

/// Small open/closed dot + "Accepting bookings"/"Paused" copy.
///
/// This is the dashboard's availability indicator: a business-level state
/// (the master switch) rather than a per-slot view.
class ProviderAvailabilityIndicator extends StatelessWidget {
  const ProviderAvailabilityIndicator({
    super.key,
    required this.isAccepting,
    this.isOpenNow = true,
  });

  /// Master switch — whether the business takes new bookings.
  final bool isAccepting;

  /// Whether "now" is inside opening hours.
  final bool isOpenNow;

  @override
  Widget build(BuildContext context) {
    final bool positive = isAccepting && isOpenNow;
    final String label;
    if (!isAccepting) {
      label = 'Paused · Not accepting bookings';
    } else if (!isOpenNow) {
      label = 'Closed · Opening hours ended';
    } else {
      label = 'Available · Accepting bookings';
    }

    final Color dot = positive ? AppColors.success : AppColors.warning;
    final Color fg = positive ? AppColors.onSuccessSoft : AppColors.onWarningSoft;
    final Color bg = positive ? AppColors.successSoft : AppColors.warningSoft;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: AppTypography.labelSmall.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Business header ───────────────────────────────────────────────────────

/// Dashboard header: avatar, business name, verification chip, rating and a
/// notification bell with a pending-count badge.
class ProviderBusinessHeader extends StatelessWidget {
  const ProviderBusinessHeader({
    super.key,
    required this.business,
    this.pendingCount = 0,
    this.onNotifications,
  });

  final ProviderBusinessModel business;
  final int pendingCount;
  final VoidCallback? onNotifications;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        ProviderAvatar(
          initial: business.initial,
          size: 52,
          radius: 14,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      business.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleMedium,
                    ),
                  ),
                  if (business.isVerified) ...<Widget>[
                    const SizedBox(width: 6),
                    const VerifiedBadge(size: 18),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Row(
                children: <Widget>[
                  Icon(
                    business.isVerified
                        ? Icons.verified_outlined
                        : Icons.hourglass_empty,
                    size: 14,
                    color: business.isVerified
                        ? AppColors.success
                        : AppColors.warning,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      business.verificationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySmall.copyWith(
                        color: business.isVerified
                            ? AppColors.onSuccessSoft
                            : AppColors.onWarningSoft,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        _NotificationBell(count: pendingCount, onTap: onNotifications),
      ],
    );
  }
}

class _NotificationBell extends StatelessWidget {
  const _NotificationBell({required this.count, this.onTap});

  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        IconButton(
          onPressed: onTap,
          tooltip: 'Notifications',
          icon: const Icon(
            Icons.notifications_outlined,
            size: 24,
            color: AppColors.textPrimary,
          ),
        ),
        if (count > 0)
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              decoration: const BoxDecoration(
                color: AppColors.error,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                count > 9 ? '9+' : '$count',
                style: AppTypography.labelSmall.copyWith(
                  color: Colors.white,
                  fontSize: 10,
                  height: 1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ── Appointment tile ──────────────────────────────────────────────────────

/// One appointment row: time gutter, customer + service, status pill, price.
///
/// The layout is optimised for scanning — time on the left, decision cues on
/// the right — which is what a provider needs mid-shift.
class ProviderAppointmentTile extends StatelessWidget {
  const ProviderAppointmentTile({
    super.key,
    required this.appointment,
    this.onTap,
    this.showDate = false,
    this.trailingAction,
  });

  final ProviderAppointmentModel appointment;
  final VoidCallback? onTap;

  /// Prepends the date to the time gutter (used by the cross-day Bookings tab).
  final bool showDate;

  /// Optional action widget (Accept / Start / etc.) rendered under the row.
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final bool urgent = appointment.status.needsAction;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: urgent ? AppColors.warning : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _TimeGutter(
                    appointment: appointment,
                    showDate: showDate,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          appointment.customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleSmall,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          appointment.serviceName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyMedium,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: <Widget>[
                            const Icon(
                              Icons.schedule_outlined,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              appointment.formattedDuration,
                              style: AppTypography.bodySmall,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              appointment.formattedPrice,
                              style: AppTypography.labelSmall.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppointmentStatusPill(status: appointment.status),
                ],
              ),
              if (trailingAction != null) ...<Widget>[
                const SizedBox(height: 10),
                trailingAction!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TimeGutter extends StatelessWidget {
  const _TimeGutter({required this.appointment, required this.showDate});

  final ProviderAppointmentModel appointment;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: <Widget>[
          if (showDate) ...<Widget>[
            Text(
              '${appointment.start.day}/${appointment.start.month}',
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
          ],
          Text(
            appointment.formattedStart,
            textAlign: TextAlign.center,
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Section card ──────────────────────────────────────────────────────────

/// White card with a title row and optional trailing action, used to group
/// dashboard sections consistently.
class ProviderSectionCard extends StatelessWidget {
  const ProviderSectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.icon,
  });

  final String title;
  final Widget child;
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(title, style: AppTypography.titleSmall),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}