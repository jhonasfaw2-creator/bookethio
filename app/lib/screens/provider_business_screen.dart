import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/glass_icon.dart';
import '../models/provider_models.dart';
import '../widgets/app_page_route.dart';
import '../widgets/bota_tab_bar.dart' show kBotaTabBarClearance;
import 'help_screen.dart';
import 'provider_payments_screen.dart' show cancelWindowLabel;

/// The Business tab, from the approved provider home prototype: the page as
/// customers see it on a card, the settings that shape it as one list of
/// rows, then "Switch to booking". Taking bookings on and off lives on Today.
class ProviderBusinessScreen extends StatelessWidget {
  const ProviderBusinessScreen({
    super.key,
    required this.business,
    required this.services,
    this.payout,
    this.readServices,
    this.onViewPage,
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

  final ProviderBusinessModel business;
  final List<ProviderServiceModel> services;

  /// The live service list, read again after each change on the Services
  /// page; defaults to [services].
  final List<ProviderServiceModel> Function()? readServices;

  /// Where Chapa sends the business's share; null until it has loaded.
  final PayoutInfo? payout;

  /// Opens the page as customers see it.
  final VoidCallback? onViewPage;

  /// Opens the deposit, free-cancellation and payout settings.
  final VoidCallback? onOpenPayments;

  /// Opens the booking link and QR code.
  final VoidCallback? onOpenShareLink;
  final Future<void> Function()? onAddService;
  final Future<void> Function(ProviderServiceModel)? onToggleService;

  /// Kept for callers; the switch itself is the pill on Today.
  final VoidCallback? onToggleAccepting;
  final VoidCallback? onToggleInstantBooking;
  final VoidCallback? onEditDetails;
  final VoidCallback? onEditAvailability;
  final Future<void> Function(ProviderServiceModel)? onEditService;

  /// Opens the customer side with the same account.
  final VoidCallback? onSwitchToBooking;
  final VoidCallback? onSignOut;

  /// Starts account deletion; the business goes with the account.
  final VoidCallback? onDeleteAccount;

  /// Opens the business's reviews, where it can reply.
  final VoidCallback? onOpenReviews;

  /// Opens the cover and gallery editor.
  final VoidCallback? onOpenPhotos;

  /// Opens this month's numbers from the business's own bookings.
  final VoidCallback? onOpenInsights;

  String get _servicesLine {
    final int on = services.where((s) => s.isActive).length;
    final int off = services.length - on;
    if (services.isEmpty) return 'Add what customers can book';
    return off == 0 ? '$on on offer' : '$on on offer · $off paused';
  }

  String get _payoutLine {
    final PayoutInfo? p = payout;
    if (p == null) return 'Where Chapa sends your share';
    if (!p.ready) return 'Not set yet';
    final String end = p.accountNumberEnd == null
        ? ''
        : ' ·••• ${p.accountNumberEnd}';
    return '${p.bankName ?? 'Account'}$end';
  }

  int get _photoCount =>
      business.gallery.length + (business.coverImageUrl == null ? 0 : 1);

  void _openServices(BuildContext context) {
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => ProviderServicesPage(
          read: readServices ?? () => services,
          onAdd: onAddService,
          onToggle: onToggleService,
          onEdit: onEditService,
        ),
      ),
    );
  }

  void _explainVerification(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                business.isVerified ? 'Verified' : 'Waiting for review',
                style: AppTypography.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                business.isVerified
                    ? 'Our team has checked your business. Customers see a '
                          'Verified badge next to its name.'
                    : 'Your page is live and customers can book it. Our team '
                          'will check it soon; then customers see a Verified '
                          'badge next to its name.',
                style: AppTypography.bodyLarge.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double bottom =
        MediaQuery.paddingOf(context).bottom + kBotaTabBarClearance;
    final List<Widget> children = <Widget>[
      Semantics(
        header: true,
        child: Text(
          'Business',
          style: AppTypography.display.copyWith(
            fontSize: 34,
            height: 40 / 34,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.9,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      const SizedBox(height: 20),
      _PageCard(
        business: business,
        onViewPage: onViewPage,
        onVerification: () => _explainVerification(context),
      ),
      const SizedBox(height: 10),
      _Row(
        icon: BotaIcons.listChecksFill,
        title: 'Services',
        value: _servicesLine,
        onTap: () => _openServices(context),
      ),
      _Row(
        icon: BotaIcons.clockFill,
        title: 'Hours',
        value: business.formattedHourRange,
        onTap: onEditAvailability,
      ),
      _Row(
        icon: BotaIcons.coinsFill,
        title: 'Deposit',
        value:
            '${business.deposit.label} · free cancelling '
            '${cancelWindowLabel(business.cancelWindowHours).toLowerCase()}',
        onTap: onOpenPayments,
      ),
      _Row(
        icon: BotaIcons.walletFill,
        title: 'Payout',
        value: _payoutLine,
        attention: payout != null && !payout!.ready,
        onTap: onOpenPayments,
      ),
      _Row(
        icon: BotaIcons.imageFill,
        title: 'Photos',
        value: _photoCount == 0
            ? 'Add photos'
            : '$_photoCount photo${_photoCount == 1 ? '' : 's'}',
        onTap: onOpenPhotos,
      ),
      _Row(
        icon: BotaIcons.shareNetworkFill,
        title: 'Share your page',
        value: business.shareUrl == null
            ? 'Ready once BOTA is online'
            : 'Link and QR code',
        onTap: business.shareUrl == null ? null : onOpenShareLink,
      ),
      _Row(
        icon: BotaIcons.lightningFill,
        title: 'Instant booking',
        value: business.instantBooking
            ? 'New bookings are confirmed at once'
            : 'You accept each new booking',
        trailing: Switch(
          value: business.instantBooking,
          onChanged: onToggleInstantBooking == null
              ? null
              : (_) => onToggleInstantBooking!(),
        ),
        onTap: onToggleInstantBooking,
      ),
      const SizedBox(height: 26),
      Text(
        'More',
        style: AppTypography.labelLarge.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
      const SizedBox(height: 4),
      _Row(
        icon: BotaIcons.starFill,
        title: 'Reviews',
        value: business.reviewCount == 0
            ? 'None yet'
            : '${business.formattedRating} from ${business.reviewCount} '
                  'review${business.reviewCount == 1 ? '' : 's'}',
        onTap: onOpenReviews,
      ),
      _Row(
        icon: BotaIcons.chartBarFill,
        title: 'Insights',
        value: 'This month from your bookings',
        onTap: onOpenInsights,
      ),
      _Row(
        icon: BotaIcons.pencilSimpleFill,
        title: 'Details and location',
        value: business.address ?? business.area,
        onTap: onEditDetails,
      ),
      _Row(
        icon: BotaIcons.questionFill,
        title: 'Help for businesses',
        onTap: () => Navigator.of(context).push(
          AppPageRoute<void>(
            builder: (_) => const HelpScreen(forBusiness: true),
          ),
        ),
      ),
      const SizedBox(height: 26),
      _SwitchButton(onPressed: onSwitchToBooking),
      const SizedBox(height: 18),
      _Row(
        icon: BotaIcons.signOutFill,
        title: 'Sign out',
        onTap: onSignOut,
        divider: onDeleteAccount != null,
      ),
      if (onDeleteAccount != null)
        _Row(
          icon: BotaIcons.trashFill,
          title: 'Delete account',
          destructive: true,
          onTap: onDeleteAccount,
          divider: false,
        ),
      const SizedBox(height: 20),
      Center(
        child: Text(
          'BOTA for businesses',
          style: AppTypography.labelSmall.copyWith(
            color: AppColors.textPlaceholder,
          ),
        ),
      ),
    ];

    final bool reduce = AppMotion.reduceMotionOf(context);
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 16),
          children: <Widget>[
            for (int i = 0; i < children.length; i++)
              reduce || i > 12
                  ? children[i]
                  : _Rise(index: i, child: children[i]),
          ],
        ),
      ),
    );
  }
}

/// Fade and rise once on first build, 40 ms apart (the prototype's stagger).
class _Rise extends StatelessWidget {
  const _Rise({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: 1),
    duration: Duration(milliseconds: 400 + index * 40),
    curve: Interval(
      (index * 40) / (400 + index * 40),
      1,
      curve: AppMotion.emDec,
    ),
    builder: (BuildContext context, double t, Widget? child) => Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: child),
    ),
    child: child,
  );
}

/// The page as customers see it: cover, profile photo on its edge, name,
/// category and area, and View page.
class _PageCard extends StatelessWidget {
  const _PageCard({
    required this.business,
    this.onViewPage,
    this.onVerification,
  });

  final ProviderBusinessModel business;
  final VoidCallback? onViewPage;
  final VoidCallback? onVerification;

  @override
  Widget build(BuildContext context) {
    final String? cover = business.coverImageUrl;
    final String? face = business.gallery.isNotEmpty
        ? business.gallery.first
        : null;
    final GlassKind kind = glassKindFor(
      '${business.category.titleEn} ${business.name}',
    );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: 150,
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: <Widget>[
                if (cover != null)
                  Image.network(
                    cover,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _CoverFallback(kind: kind),
                  )
                else
                  _CoverFallback(kind: kind),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -30),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primarySoft,
                      border: Border.all(color: AppColors.surface, width: 3),
                    ),
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    child: face != null
                        ? Image.network(
                            face,
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => _Initial(business),
                          )
                        : _Initial(business),
                  ),
                ],
              ),
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          business.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleLarge.copyWith(
                            fontSize: 20,
                            height: 26 / 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${business.category.titleEn} · ${business.area}',
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _VerifiedLine(
                          verified: business.isVerified,
                          onTap: onVerification,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: onViewPage,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.textPrimary),
                      shape: const StadiumBorder(),
                      textStyle: AppTypography.labelLarge.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('View page'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback({required this.kind});

  final GlassKind kind;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0xFFF3ECFD), Color(0xFFE6D8FA)],
      ),
    ),
    child: Center(child: BotaGlassIcon(kind, size: 64)),
  );
}

class _Initial extends StatelessWidget {
  const _Initial(this.business);

  final ProviderBusinessModel business;

  @override
  Widget build(BuildContext context) => Text(
    business.initial,
    style: AppTypography.titleLarge.copyWith(
      fontWeight: FontWeight.w700,
      color: AppColors.primaryHover,
    ),
  );
}

class _VerifiedLine extends StatelessWidget {
  const _VerifiedLine({required this.verified, this.onTap});

  final bool verified;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            verified ? BotaIcons.sealCheckFill : BotaIcons.clockFill,
            size: 16,
            color: verified ? AppColors.primary : AppColors.textSecondary,
          ),
          const SizedBox(width: 5),
          Text(
            verified ? 'Verified' : 'Waiting for review',
            style: AppTypography.labelMedium.copyWith(
              color: verified
                  ? AppColors.primaryHover
                  : AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

/// One settings row: a violet icon tile, the name, the current value under
/// it, and a caret (or a control).
class _Row extends StatelessWidget {
  const _Row({
    this.icon,
    required this.title,
    this.value,
    this.onTap,
    this.trailing,
    this.attention = false,
    this.destructive = false,
    this.divider = true,
  });

  final IconData? icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;
  final Widget? trailing;

  /// The value needs doing (payout not set): it reads in violet.
  final bool attention;
  final bool destructive;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final Color ink = destructive ? AppColors.error : AppColors.textPrimary;
    return Semantics(
      button: onTap != null && trailing == null,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: divider
                ? const Border(bottom: BorderSide(color: AppColors.border))
                : null,
          ),
          child: Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: destructive
                        ? AppColors.errorSoft
                        : AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon!,
                    size: 20,
                    color: destructive ? AppColors.error : AppColors.primary,
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AppTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w500,
                        color: ink,
                      ),
                    ),
                    if (value != null)
                      Text(
                        value!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySmall.copyWith(
                          color: attention
                              ? AppColors.primaryHover
                              : AppColors.textSecondary,
                          fontWeight: attention ? FontWeight.w600 : null,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ??
                  (onTap == null || destructive
                      ? const SizedBox.shrink()
                      : const Icon(
                          BotaIcons.caretRight,
                          size: 16,
                          color: AppColors.textPlaceholder,
                        )),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchButton extends StatelessWidget {
  const _SwitchButton({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(BotaIcons.arrowsLeftRight, size: 18),
      label: const Text('Switch to booking'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        side: const BorderSide(color: AppColors.textPrimary),
        shape: const StadiumBorder(),
        textStyle: AppTypography.button,
      ),
    ),
  );
}

/// The service menu, one row each with its switch; tap a row to edit it.
/// [read] gives the live list after every change.
class ProviderServicesPage extends StatefulWidget {
  const ProviderServicesPage({
    super.key,
    required this.read,
    this.onAdd,
    this.onToggle,
    this.onEdit,
  });

  final List<ProviderServiceModel> Function() read;
  final Future<void> Function()? onAdd;
  final Future<void> Function(ProviderServiceModel)? onToggle;
  final Future<void> Function(ProviderServiceModel)? onEdit;

  @override
  State<ProviderServicesPage> createState() => _ProviderServicesPageState();
}

class _ProviderServicesPageState extends State<ProviderServicesPage> {
  late List<ProviderServiceModel> _services = widget.read();

  Future<void> _then(Future<void> action) async {
    await action;
    if (mounted) setState(() => _services = widget.read());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.surface,
    appBar: AppBar(
      title: const Text('Services'),
      actions: <Widget>[
        if (widget.onAdd != null)
          TextButton.icon(
            onPressed: () => _then(widget.onAdd!()),
            icon: const Icon(BotaIcons.plus, size: 18),
            label: const Text('Add'),
          ),
        const SizedBox(width: 8),
      ],
    ),
    body: _services.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'No services yet. Add what customers can book, with its '
                'time and price.',
                textAlign: TextAlign.center,
                style: AppTypography.bodyLarge.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          )
        : ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: <Widget>[
              for (final ProviderServiceModel s in _services)
                _Row(
                  title: s.name,
                  value:
                      '${s.formattedDuration} · ${s.formattedPrice}'
                      '${s.isActive ? '' : ' · paused'}',
                  onTap: widget.onEdit == null
                      ? null
                      : () => _then(widget.onEdit!(s)),
                  trailing: Switch(
                    value: s.isActive,
                    onChanged: widget.onToggle == null
                        ? null
                        : (_) => _then(widget.onToggle!(s)),
                  ),
                ),
            ],
          ),
  );
}
