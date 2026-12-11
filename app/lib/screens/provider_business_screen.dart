import 'package:flutter/material.dart';
import 'help_screen.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/provider_models.dart';
import '../widgets/provider_widgets.dart';
import 'provider_payments_screen.dart' show cancelWindowLabel;

/// Provider Business tab — profile, services, hours, and settings.
///
/// The operational counterpart to the customer's "You" tab: it manages the
/// business rather than the person — verification, the service menu, opening
/// hours, and marketplace preferences.
class ProviderBusinessScreen extends StatelessWidget {
  const ProviderBusinessScreen({
    super.key,
    required this.business,
    required this.services,
    this.onAddService,
    this.onToggleService,
    this.onToggleAccepting,
    this.onToggleInstantBooking,
    this.onEditDetails,
    this.onEditAvailability,
    this.onEditService,
    this.onSwitchToBooking,
    this.onOpenInsights,
    this.onSignOut,
    this.onDeleteAccount,
    this.onOpenReviews,
    this.onOpenPhotos,
    this.onOpenPayments,
    this.onOpenShareLink,
  });

  /// Opens the deposit, free-cancellation and payout settings.
  final VoidCallback? onOpenPayments;

  /// Opens the booking link and QR code.
  final VoidCallback? onOpenShareLink;

  final ProviderBusinessModel business;
  final List<ProviderServiceModel> services;
  final VoidCallback? onAddService;
  final ValueChanged<ProviderServiceModel>? onToggleService;
  final VoidCallback? onToggleAccepting;
  final VoidCallback? onToggleInstantBooking;
  final VoidCallback? onEditDetails;
  final VoidCallback? onEditAvailability;
  final ValueChanged<ProviderServiceModel>? onEditService;

  /// Opens the customer side with the same account (Airbnb's "Switch to
  /// traveling").
  final VoidCallback? onSwitchToBooking;
  final VoidCallback? onSignOut;

  /// Starts account deletion; the business goes with the account.
  final VoidCallback? onDeleteAccount;

  /// Opens the business's reviews, where it can reply.
  final VoidCallback? onOpenReviews;

  /// Opens the cover and gallery editor.
  final VoidCallback? onOpenPhotos;

  /// Opens this month's numbers from the provider's own appointments.
  final VoidCallback? onOpenInsights;

  void _explainVerification(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(business.isVerified ? 'Verified' : 'Pending review'),
        content: Text(
          business.isVerified
              ? 'Our team has reviewed your business. Customers see a '
                    'Verified badge next to its name.'
              : 'Your business is live and customers can book it. Our team '
                    'will review it soon; once approved, customers see a '
                    'Verified badge next to its name.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Business'),
        actions: <Widget>[
          IconButton(
            onPressed: onEditDetails,
            tooltip: 'Edit business',
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          _BusinessIdentityCard(business: business),
          const SizedBox(height: 20),

          // ── Availability ─────────────────────────────────────────────
          _Group(
            children: <Widget>[
              SwitchListTile(
                value: business.isAcceptingBookings,
                onChanged: onToggleAccepting == null
                    ? null
                    : (_) => onToggleAccepting!(),
                secondary: const Icon(
                  Icons.event_available_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Accepting bookings'),
                subtitle: Text(
                  business.isAcceptingBookings
                      ? 'Customers can book your services.'
                      : 'Your business is paused.',
                  style: AppTypography.bodySmall,
                ),
              ),
              SwitchListTile(
                value: business.instantBooking,
                onChanged: onToggleInstantBooking == null
                    ? null
                    : (_) => onToggleInstantBooking!(),
                secondary: const Icon(
                  Icons.bolt_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Instant booking'),
                subtitle: Text(
                  business.instantBooking
                      ? 'New bookings are confirmed automatically.'
                      : 'New bookings wait for your approval.',
                  style: AppTypography.bodySmall,
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.schedule_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Opening hours'),
                trailing: Text(
                  business.formattedHourRange,
                  style: AppTypography.bodySmall,
                ),
                onTap: onEditAvailability,
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Photos'),
                trailing: Text(
                  business.gallery.isEmpty && business.coverImageUrl == null
                      ? 'Add photos'
                      : '${business.gallery.length + (business.coverImageUrl == null ? 0 : 1)} photos',
                  style: AppTypography.bodySmall,
                ),
                onTap: onOpenPhotos,
              ),
              ListTile(
                leading: const Icon(
                  Icons.my_location_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Location'),
                trailing: Text(business.area, style: AppTypography.bodySmall),
                // The location is part of the business details.
                onTap: onEditDetails,
              ),
              ListTile(
                leading: const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Deposits and payouts'),
                subtitle: Text(
                  '${business.deposit.label} to book · free cancellation '
                  '${cancelWindowLabel(business.cancelWindowHours).toLowerCase()}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: onOpenPayments,
              ),
              ListTile(
                leading: const Icon(
                  Icons.qr_code_2_rounded,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Your booking link and QR code'),
                subtitle: Text(
                  business.shareUrl ??
                      'Ready once BOTA is online with its own address',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: business.shareUrl == null ? null : onOpenShareLink,
              ),
              ListTile(
                leading: const Icon(
                  Icons.policy_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Cancellation policy'),
                subtitle: Text(
                  business.cancellationPolicy ??
                      'Not set. Customers see only the free-cancellation rule.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: onEditDetails,
              ),
            ],
          ),
          const SizedBox(height: 22),

          // ── Services ─────────────────────────────────────────────────
          Row(
            children: <Widget>[
              Expanded(
                child: Text('Services', style: AppTypography.titleMedium),
              ),
              TextButton.icon(
                onPressed: onAddService,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _Group(
            children: <Widget>[
              for (final ProviderServiceModel service in services)
                _ServiceTile(
                  service: service,
                  onToggle: onToggleService == null
                      ? null
                      : () => onToggleService!(service),
                  onTap: onEditService == null
                      ? null
                      : () => onEditService!(service),
                ),
            ],
          ),
          const SizedBox(height: 22),

          // ── Reviews & performance ────────────────────────────────────
          _Group(
            children: <Widget>[
              ListTile(
                leading: const Icon(
                  Icons.star_outline,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Rating'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.star_rounded,
                      size: 18,
                      color: AppColors.star,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${business.formattedRating} (${business.reviewCount})',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
                onTap: onOpenReviews,
              ),
              ListTile(
                leading: const Icon(
                  Icons.insights_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Insights'),
                trailing: const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                onTap: onOpenInsights,
              ),
            ],
          ),
          const SizedBox(height: 22),

          // ── Account ──────────────────────────────────────────────────
          _Group(
            children: <Widget>[
              ListTile(
                leading: const Icon(
                  Icons.verified_outlined,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Verification'),
                trailing: Text(
                  business.isVerified ? 'Verified' : 'Pending',
                  style: AppTypography.bodySmall.copyWith(
                    color: business.isVerified
                        ? AppColors.success
                        : AppColors.warning,
                  ),
                ),
                onTap: () => _explainVerification(context),
              ),
              ListTile(
                leading: const Icon(
                  Icons.help_outline,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Business support'),
                trailing: const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HelpScreen(forBusiness: true),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.event_available_outlined,
                  size: 20,
                  color: AppColors.primary,
                ),
                title: const Text('Switch to booking'),
                subtitle: Text(
                  'Book services with this same account',
                  style: AppTypography.bodySmall,
                ),
                trailing: const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: AppColors.primary,
                ),
                onTap: onSwitchToBooking,
              ),
              ListTile(
                leading: const Icon(
                  Icons.logout,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                title: const Text('Sign out'),
                onTap: onSignOut,
              ),
              if (onDeleteAccount != null)
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: AppColors.error,
                  ),
                  title: const Text(
                    'Delete account',
                    style: TextStyle(color: AppColors.error),
                  ),
                  onTap: onDeleteAccount,
                ),
            ],
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'BookEthio Business v0.1.0',
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.textPlaceholder,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BusinessIdentityCard extends StatelessWidget {
  const _BusinessIdentityCard({required this.business});

  final ProviderBusinessModel business;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              ProviderAvatar(initial: business.initial, size: 56, radius: 16),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      business.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      business.category.titleEn,
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              _Badge(
                icon: business.isVerified
                    ? Icons.verified
                    : Icons.hourglass_empty,
                label: business.verificationLabel,
                color: business.isVerified
                    ? AppColors.success
                    : AppColors.warning,
                soft: business.isVerified
                    ? AppColors.successSoft
                    : AppColors.warningSoft,
              ),
              const SizedBox(width: 8),
              _Badge(
                icon: Icons.location_on_outlined,
                label: business.area,
                color: AppColors.primary,
                soft: AppColors.primarySoft,
              ),
            ],
          ),
          if (business.phone != null || business.address != null) ...<Widget>[
            const Divider(height: 24),
            if (business.phone != null)
              _ContactRow(icon: Icons.call_outlined, text: business.phone!),
            if (business.address != null) ...<Widget>[
              const SizedBox(height: 10),
              _ContactRow(
                icon: Icons.storefront_outlined,
                text: business.address!,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.icon,
    required this.label,
    required this.color,
    required this.soft,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color soft;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: soft,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelSmall.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Icon(icon, size: 18, color: AppColors.textSecondary),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          text,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ],
  );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.service, this.onToggle, this.onTap});

  final ProviderServiceModel service;
  final VoidCallback? onToggle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: service.isActive
              ? AppColors.primarySoft
              : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          Icons.spa_outlined,
          size: 20,
          color: service.isActive ? AppColors.primary : AppColors.textSecondary,
        ),
      ),
      title: Text(
        service.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.bodyLarge,
      ),
      subtitle: Text(
        '${service.formattedDuration} · ${service.formattedPrice}',
        style: AppTypography.bodySmall,
      ),
      trailing: Switch(
        value: service.isActive,
        onChanged: onToggle == null ? null : (_) => onToggle!(),
      ),
    );
  }
}

/// Bordered white group card holding list tiles with dividers.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: <Widget>[
          for (int i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0) const Divider(height: 1, thickness: 1, indent: 56),
            children[i],
          ],
        ],
      ),
    );
  }
}
