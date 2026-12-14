import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'gift_screens.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/glass_icon.dart';
import '../design_system/widgets/glass_surface.dart';
import '../models/availability_models.dart';
import '../models/review_model.dart';
import '../models/service_model.dart';
import '../models/service_provider_model.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../services/favorite_storage.dart';
import '../services/links.dart';
import '../services/sign_in.dart';
import '../widgets/app_page_route.dart';
import '../widgets/growth_strip.dart';
import '../widgets/settings_parts.dart' show SettingsRow;
import '../widgets/queue_card.dart';
import '../widgets/availability_section.dart';
import '../widgets/cancellation_policy_section.dart';
import '../widgets/reviews_section.dart';
import '../widgets/section_empty_widget.dart';
import '../widgets/section_error_widget.dart';
import '../widgets/shimmer_skeleton.dart';
import '../widgets/verified_badge.dart';

/// Data-load state of the profile screen. Loading and error render
/// screen-level variants; empty is the no-services dead end.
enum ProfileLoadState { loading, loaded, empty, error }

/// The business page, as in the approved booking prototype (FOUNDATIONS,
/// "Business page and booking flow"):
/// - a swipeable photo gallery with a counter, under glass Back, Share and
///   Save buttons;
/// - a white sheet that overlaps the photos, with the profile photo on its
///   edge, the name, rating, area and today's hours;
/// - Call, Directions, Share and Save;
/// - services, each with a "+" that turns into a check and starts booking;
/// - free times today, the deposit and cancelling rule, and reviews;
/// - a floating glass bar with the lowest price and Book.
///
/// The page is a plain `SingleChildScrollView` + `Column`, not slivers: a
/// viewport paints its first sliver on top, which would hide the profile
/// photo where it overlaps the gallery.
class ProviderProfileScreen extends StatefulWidget {
  const ProviderProfileScreen({
    super.key,
    required this.provider,
    this.services,
    this.availability,
    this.reviews,
    this.state = ProfileLoadState.loaded,
    this.onBook,
    this.onSlotSelected,
    this.onRetry,
    this.onFavoriteChanged,
  });

  /// The business to display.
  final ServiceProviderModel provider;

  /// Service menu supplied by the public provider detail endpoint.
  final List<ServiceModel>? services;

  /// The coming days' free times for the first service.
  final ProviderAvailabilityModel? availability;

  /// Verified-customer reviews.
  final List<ReviewModel>? reviews;

  /// Data-load state of the screen content.
  final ProfileLoadState state;

  /// Starts the booking flow for a service.
  final ValueChanged<ServiceModel>? onBook;

  /// Told when a free time is tapped, so booking can start with it chosen.
  final ValueChanged<TimeSlotModel>? onSlotSelected;

  /// Invoked by the error state's Retry button.
  final VoidCallback? onRetry;
  final ValueChanged<bool>? onFavoriteChanged;

  @override
  State<ProviderProfileScreen> createState() => _ProviderProfileScreenState();
}

class _ProviderProfileScreenState extends State<ProviderProfileScreen> {
  /// Gallery height. Past this scroll offset the glass title bar shows.
  static const double _galleryHeight = 340;

  bool _isFavorite = false;
  bool _showTitleBar = false;
  String? _addedServiceId;
  String? _pickedSlotId;

  late final ScrollController _scrollController;

  List<ServiceModel>? _apiServices;
  bool _loadingServices = false;
  String? _servicesError;

  bool get _isAmharic => Localizations.localeOf(context).languageCode == 'am';

  ProviderAvailabilityModel get _availability =>
      widget.availability ?? const ProviderAvailabilityModel(days: []);

  List<ReviewModel> get _reviews => widget.reviews ?? const <ReviewModel>[];

  List<ServiceModel> get _services =>
      widget.services ?? _apiServices ?? const <ServiceModel>[];

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScroll);
    FavoriteStorage.instance.load().then((ids) {
      if (mounted) {
        setState(() => _isFavorite = ids.contains(widget.provider.id));
      }
    });
    if (widget.services == null) _loadServices();
  }

  Future<void> _loadServices() async {
    setState(() {
      _loadingServices = true;
      _servicesError = null;
    });
    try {
      final list = await CustomerApi.instance.getProviderServices(
        widget.provider.id,
      );
      if (!mounted) return;
      setState(() {
        _apiServices = list;
        _loadingServices = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _servicesError = e.message;
        _loadingServices = false;
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final double top = MediaQuery.paddingOf(context).top;
    final bool show =
        _scrollController.hasClients &&
        _scrollController.offset > _galleryHeight - top - 76;
    if (show != _showTitleBar) setState(() => _showTitleBar = show);
  }

  Future<void> _toggleFavorite() async {
    HapticFeedback.selectionClick();
    final ids = await FavoriteStorage.instance.toggle(widget.provider.id);
    if (!mounted) return;
    setState(() => _isFavorite = ids.contains(widget.provider.id));
    widget.onFavoriteChanged?.call(_isFavorite);
  }

  Future<void> _share() async {
    final ServiceProviderModel p = widget.provider;
    await SharePlus.instance.share(
      ShareParams(text: '${p.name}, ${p.location}. Book it on BOTA.'),
    );
  }

  /// Booking always starts from a concrete service. Book on the bar starts
  /// with the first one; the time sheet lets the person change it.
  void _book([ServiceModel? service]) {
    final List<ServiceModel> services = _services;
    if (services.isEmpty) return;
    widget.onBook?.call(service ?? services.first);
  }

  /// The "+" turns into a check, then booking starts with that service.
  void _addService(ServiceModel service) {
    HapticFeedback.selectionClick();
    setState(() => _addedServiceId = service.id);
    final bool reduce = AppMotion.reduceMotionOf(context);
    Future<void>.delayed(Duration(milliseconds: reduce ? 0 : 220), () {
      if (!mounted) return;
      _book(service);
      // Back on this page, the row shows "+" again.
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        if (mounted) setState(() => _addedServiceId = null);
      });
    });
  }

  void _pickTime(TimeSlotModel slot) {
    HapticFeedback.selectionClick();
    setState(() => _pickedSlotId = slot.id);
    widget.onSlotSelected?.call(slot);
    _book();
  }

  @override
  Widget build(BuildContext context) {
    final ServiceProviderModel provider = widget.provider;
    final bool bookable =
        widget.state == ProfileLoadState.loaded && _services.isNotEmpty;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0x00000000),
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(
          children: <Widget>[
            Positioned.fill(
              child: switch (widget.state) {
                ProfileLoadState.loading => const _LoadingBody(),
                ProfileLoadState.error => _ErrorBody(
                  isAmharic: _isAmharic,
                  onRetry: widget.onRetry ?? () {},
                ),
                ProfileLoadState.empty => _EmptyBody(isAmharic: _isAmharic),
                ProfileLoadState.loaded => SingleChildScrollView(
                  key: ValueKey<String>('profile-${provider.id}'),
                  controller: _scrollController,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _Gallery(provider: provider, height: _galleryHeight),
                      _Sheet(
                        provider: provider,
                        services: _services,
                        servicesLoading: _loadingServices,
                        servicesError: _servicesError,
                        onServicesRetry: _loadServices,
                        availability: _availability,
                        reviews: _reviews,
                        isFavorite: _isFavorite,
                        addedServiceId: _addedServiceId,
                        pickedSlotId: _pickedSlotId,
                        onAddService: _addService,
                        onPickTime: _pickTime,
                        onShare: _share,
                        onToggleFavorite: _toggleFavorite,
                      ),
                    ],
                  ),
                ),
              },
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _TopControls(
                title: provider.name,
                showTitle: _showTitleBar,
                isFavorite: _isFavorite,
                onBack: () => Navigator.of(context).maybePop(),
                onShare: _share,
                onToggleFavorite: _toggleFavorite,
              ),
            ),
            if (bookable)
              Positioned(
                left: 12,
                right: 12,
                bottom: MediaQuery.paddingOf(context).bottom + 14,
                child: _BookBar(
                  fromPrice: _lowestPrice(_services),
                  hasDeposit: _services.any(
                    (ServiceModel s) => (s.depositETB ?? 0) > 0,
                  ),
                  onBook: () => _book(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _lowestPrice(List<ServiceModel> services) {
  final ServiceModel cheapest = services.reduce(
    (ServiceModel a, ServiceModel b) => a.priceETB <= b.priceETB ? a : b,
  );
  return cheapest.formattedPrice;
}

// ── Gallery ──────────────────────────────────────────────────────────────────

/// The cover photo and the business's other photos, swiped sideways, with a
/// "1 / 5" counter. With no photos, the category's soft tint and glass icon
/// stand in, as on the Home cards.
class _Gallery extends StatefulWidget {
  const _Gallery({required this.provider, required this.height});

  final ServiceProviderModel provider;
  final double height;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _page = 0;

  List<String> get _photos => <String>[
    if (widget.provider.imageUrl case final String url when url.isNotEmpty) url,
    ...widget.provider.gallery.where((String u) => u.isNotEmpty),
  ];

  @override
  Widget build(BuildContext context) {
    final GlassKind kind = glassKindFor(widget.provider.category.titleEn);
    final Widget placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            kind.light.withValues(alpha: 0.20),
            kind.light.withValues(alpha: 0.48),
          ],
        ),
      ),
      child: Align(
        alignment: const Alignment(0.55, 0.1),
        child: BotaGlassIcon(kind, size: 128),
      ),
    );
    final List<String> photos = _photos;

    return SizedBox(
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (photos.isEmpty)
            placeholder
          else
            PageView.builder(
              itemCount: photos.length,
              onPageChanged: (int i) => setState(() => _page = i),
              itemBuilder: (BuildContext context, int i) => Image.network(
                photos[i],
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
            ),
          if (photos.length > 1)
            Positioned(
              right: 16,
              bottom: 40,
              child: Semantics(
                label: 'Photo ${_page + 1} of ${photos.length}',
                excludeSemantics: true,
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0x6B141418),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    transitionBuilder: (Widget child, Animation<double> a) =>
                        FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.4),
                              end: Offset.zero,
                            ).animate(a),
                            child: child,
                          ),
                        ),
                    child: Text(
                      '${_page + 1} / ${photos.length}',
                      key: ValueKey<int>(_page),
                      style: AppTypography.labelMedium.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── The white sheet ──────────────────────────────────────────────────────────

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.provider,
    required this.services,
    required this.servicesLoading,
    required this.servicesError,
    required this.onServicesRetry,
    required this.availability,
    required this.reviews,
    required this.isFavorite,
    required this.addedServiceId,
    required this.pickedSlotId,
    required this.onAddService,
    required this.onPickTime,
    required this.onShare,
    required this.onToggleFavorite,
  });

  final ServiceProviderModel provider;
  final List<ServiceModel> services;
  final bool servicesLoading;
  final String? servicesError;
  final VoidCallback onServicesRetry;
  final ProviderAvailabilityModel availability;
  final List<ReviewModel> reviews;
  final bool isFavorite;
  final String? addedServiceId;
  final String? pickedSlotId;
  final ValueChanged<ServiceModel> onAddService;
  final ValueChanged<TimeSlotModel> onPickTime;
  final VoidCallback onShare;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final List<String> sub = <String>[
      if (!provider.isNew)
        '★ ${provider.ratingText} · ${provider.reviewCount} '
            '${provider.reviewCount == 1 ? 'review' : 'reviews'}'
      else
        'New on BOTA',
      provider.location,
      if (provider.distanceKm != null)
        '${provider.distanceKm!.toStringAsFixed(1)} km',
    ];
    final bool hasHours =
        provider.openTime != null && provider.closeTime != null;

    return Transform.translate(
      // The sheet overlaps the gallery by 24, as in the prototype.
      offset: const Offset(0, -24),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 48, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              provider.name,
                              style: AppTypography.titleLarge.copyWith(
                                fontSize: 26,
                                height: 32 / 26,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                          if (provider.isVerified) ...<Widget>[
                            const SizedBox(width: 6),
                            const VerifiedBadge(size: 22),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub.join(' · '),
                        style: AppTypography.bodyMedium.copyWith(
                          fontSize: 15,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (hasHours) ...<Widget>[
                        const SizedBox(height: 8),
                        Row(
                          children: <Widget>[
                            Icon(
                              BotaIcons.clock,
                              size: 16,
                              color: provider.isOpenNow
                                  ? AppColors.primaryHover
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              provider.formattedHours,
                              style: AppTypography.labelMedium.copyWith(
                                fontWeight: FontWeight.w600,
                                color: provider.isOpenNow
                                    ? AppColors.primaryHover
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 18),
                      _Actions(
                        provider: provider,
                        isFavorite: isFavorite,
                        onShare: onShare,
                        onToggleFavorite: onToggleFavorite,
                      ),
                      QueueCard(
                        businessId: provider.id,
                        services: services,
                        onSignIn: () => requireSignIn(context),
                      ),
                      GrowthStrip(provider: provider),
                      if (provider.takesGifts)
                        SettingsRow(
                          icon: BotaIcons.giftFill,
                          title: 'Send a gift',
                          value: 'Money to spend here, sent by text',
                          divider: false,
                          onTap: () async {
                            final NavigatorState nav = Navigator.of(context);
                            if (!await requireSignIn(context)) return;
                            nav.push(
                              AppPageRoute<void>(
                                builder: (_) => SendGiftScreen(
                                  businessId: provider.id,
                                  businessName: provider.name,
                                ),
                              ),
                            );
                          },
                        ),
                      const _Rule(),
                      const _H3('Services'),
                      _ServicesList(
                        services: services,
                        loading: servicesLoading,
                        error: servicesError,
                        onRetry: onServicesRetry,
                        addedServiceId: addedServiceId,
                        onAdd: onAddService,
                      ),
                      const _Rule(),
                      const _H3('Free times today'),
                      _FreeTimesToday(
                        availability: availability,
                        pickedSlotId: pickedSlotId,
                        onPick: onPickTime,
                      ),
                      const _Rule(),
                      const _H3('Deposit and cancelling'),
                      Text(
                        _depositRule(services, provider),
                        style: AppTypography.bodyMedium.copyWith(
                          fontSize: 15,
                          height: 23 / 15,
                          color: const Color(0xFF4F4F4F),
                        ),
                      ),
                      const _Rule(),
                    ],
                  ),
                ),
                // The reviews block brings its own 16 px side padding.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ReviewsSection(
                    rating: provider.rating,
                    reviewCount: provider.reviewCount,
                    reviews: reviews,
                  ),
                ),
                const SizedBox(height: 150),
              ],
            ),
            Positioned(
              left: 20,
              top: -36,
              child: _ProfilePhoto(provider: provider),
            ),
          ],
        ),
      ),
    );
  }
}

/// The deposit and cancelling rule in plain words. It uses the server's
/// rule (free to cancel or move before the visit) and adds the business's
/// own note when it has one.
String _depositRule(List<ServiceModel> services, ServiceProviderModel p) {
  final bool deposit = services.any(
    (ServiceModel s) => (s.depositETB ?? 0) > 0,
  );
  final StringBuffer b = StringBuffer();
  if (deposit) {
    b.write(
      'A deposit holds your time; you pay the rest at the business. '
      "If you don't come, the deposit goes to the business. ",
    );
  }
  b.write(freeCancellationRule);
  final String? own = p.cancellationPolicy?.trim();
  if (own != null && own.isNotEmpty) b.write('\n\nFrom the business: $own');
  return b.toString();
}

class _H3 extends StatelessWidget {
  const _H3(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: AppTypography.titleMedium.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
          ),
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 22),
    child: Divider(height: 1, thickness: 1, color: Color(0xFFEBEBEB)),
  );
}

/// 72 px round profile photo on the sheet's top edge. Without a photo it
/// shows the business's first letter on its category colour.
class _ProfilePhoto extends StatelessWidget {
  const _ProfilePhoto({required this.provider});

  final ServiceProviderModel provider;

  @override
  Widget build(BuildContext context) {
    final GlassKind kind = glassKindFor(provider.category.titleEn);
    final String letter = provider.name.trim().isEmpty
        ? '?'
        : provider.name.trim().characters.first.toUpperCase();
    final Widget fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[kind.light, kind.mid],
        ),
      ),
      child: Center(
        child: Text(
          letter,
          style: AppTypography.titleLarge.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    final String? url = provider.imageUrl;
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x1F281450),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: url == null || url.isEmpty
            ? fallback
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

// ── Call, Directions, Share, Save ────────────────────────────────────────────

class _Actions extends StatelessWidget {
  const _Actions({
    required this.provider,
    required this.isFavorite,
    required this.onShare,
    required this.onToggleFavorite,
  });

  final ServiceProviderModel provider;
  final bool isFavorite;
  final VoidCallback onShare;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final String? phone = provider.phone;
    final String where = provider.fullAddress ?? provider.location;
    return Row(
      children: <Widget>[
        Expanded(
          child: _ActionTile(
            icon: BotaIcons.phoneFill,
            label: 'Call',
            onTap: phone == null
                ? null
                : () => openLink(context, phoneUri(phone)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ActionTile(
            icon: BotaIcons.navigationArrowFill,
            label: 'Directions',
            onTap: () => openLink(
              context,
              directionsTo(
                name: provider.name,
                address: where,
                lat: provider.lat,
                lng: provider.lng,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ActionTile(
            icon: BotaIcons.shareNetworkFill,
            label: 'Share',
            onTap: onShare,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ActionTile(
            icon: isFavorite ? BotaIcons.heartFill : BotaIcons.heart,
            label: isFavorite ? 'Saved' : 'Save',
            onTap: onToggleFavorite,
          ),
        ),
      ],
    );
  }
}

/// A soft grey tile with a violet gradient glyph. The glyph pops when
/// tapped; a tile with nothing to do (no phone number) is dimmed.
class _ActionTile extends StatefulWidget {
  const _ActionTile({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onTap != null;
    final bool reduce = AppMotion.reduceMotionOf(context);
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: Container(
            height: 76,
            decoration: BoxDecoration(
              color: const Color(0xFFF7F7F7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                AnimatedScale(
                  scale: _down && !reduce ? 0.8 : 1,
                  duration: const Duration(milliseconds: 160),
                  curve: AppMotion.std,
                  child: ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (Rect r) => const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[
                        Color(0xFFB98CF0),
                        AppColors.primaryHover,
                      ],
                    ).createShader(r),
                    child: Icon(widget.icon, size: 24, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    style: AppTypography.labelMedium.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Services ─────────────────────────────────────────────────────────────────

class _ServicesList extends StatelessWidget {
  const _ServicesList({
    required this.services,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.addedServiceId,
    required this.onAdd,
  });

  final List<ServiceModel> services;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final String? addedServiceId;
  final ValueChanged<ServiceModel> onAdd;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Column(
        children: <Widget>[
          for (int i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        ShimmerSkeleton.line(width: 150, height: 16),
                        const SizedBox(height: 8),
                        ShimmerSkeleton.line(width: 110, height: 12),
                      ],
                    ),
                  ),
                  ShimmerSkeleton.circle(size: 36),
                ],
              ),
            ),
        ],
      );
    }
    if (error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            error!,
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      );
    }
    if (services.isEmpty) {
      return Text(
        'No services listed yet.',
        style: AppTypography.bodyMedium.copyWith(
          color: AppColors.textSecondary,
        ),
      );
    }
    final List<ServiceModel> premium = services
        .where((ServiceModel s) => s.isPremium)
        .toList();
    final List<ServiceModel> regular = services
        .where((ServiceModel s) => !s.isPremium)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final ServiceModel s in premium)
          _PremiumCard(service: s, onBook: () => onAdd(s)),
        for (int i = 0; i < regular.length; i++)
          _ServiceRow(
            service: regular[i],
            first: i == 0,
            added: regular[i].id == addedServiceId,
            onAdd: () => onAdd(regular[i]),
          ),
      ],
    );
  }
}

/// A premium service on its own dark card, above the others: what it
/// includes, its price and deposit, and Book (the booking prototype's VIP
/// card, named "premium" as in the sign-up).
class _PremiumCard extends StatelessWidget {
  const _PremiumCard({required this.service, required this.onBook});

  final ServiceModel service;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    final String meta = <String>[
      service.formattedDuration,
      service.formattedPrice,
      if (service.formattedDeposit != null)
        '${service.formattedDeposit} to book',
    ].join(' · ');
    return Semantics(
      button: true,
      label: 'Book premium ${service.name}, $meta',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onBook,
        child: Container(
          margin: const EdgeInsets.only(top: 6, bottom: 10),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            // Violet light in the top corner over near-black ink: with a
            // gradient set, BoxDecoration ignores color, so the ink is the
            // gradient's last stop.
            gradient: const RadialGradient(
              center: Alignment.topRight,
              radius: 1.2,
              colors: <Color>[Color(0xFF5A348B), Color(0xFF17151C)],
              stops: <double>[0, 0.55],
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x2417151C),
                blurRadius: 22,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                height: 26,
                constraints: const BoxConstraints(maxWidth: 96),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0x1FFFFFFF),
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Text(
                  'PREMIUM',
                  style: AppTypography.labelSmall.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: const Color(0xFFEBDDFB),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                service.name,
                style: AppTypography.titleMedium.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              Text(
                meta,
                style: AppTypography.bodyMedium.copyWith(
                  color: const Color(0xB3FFFFFF),
                ),
              ),
              if (service.included.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                for (final String item in service.included)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          BotaIcons.check,
                          size: 14,
                          color: Color(0xFFC9A7F5),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item,
                            style: AppTypography.bodyMedium.copyWith(
                              color: const Color(0xE6FFFFFF),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Book premium',
                  style: AppTypography.labelLarge.copyWith(
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF17151C),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.service,
    required this.first,
    required this.added,
    required this.onAdd,
  });

  final ServiceModel service;
  final bool first;
  final bool added;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    final String meta = <String>[
      service.formattedDuration,
      service.formattedPrice,
      if (service.formattedDeposit != null)
        '${service.formattedDeposit} to book',
    ].join(' · ');
    return Semantics(
      button: true,
      label: 'Book ${service.name}, $meta',
      excludeSemantics: true,
      child: InkWell(
        onTap: onAdd,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            border: first
                ? null
                : const Border(top: BorderSide(color: Color(0xFFEFEFEF))),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      service.name,
                      style: AppTypography.titleSmall.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (service.description case final String d
                        when d.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        d,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AnimatedContainer(
                duration: Duration(milliseconds: reduce ? 0 : 200),
                curve: AppMotion.std,
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: added ? AppColors.textPrimary : Colors.transparent,
                  border: Border.all(
                    color: added
                        ? AppColors.textPrimary
                        : const Color(0xFFDDDDDD),
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: reduce ? 0 : 200),
                  transitionBuilder: (Widget c, Animation<double> a) =>
                      ScaleTransition(scale: a, child: c),
                  child: Icon(
                    added ? BotaIcons.check : BotaIcons.plus,
                    key: ValueKey<bool>(added),
                    size: 16,
                    color: added ? Colors.white : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Free times today ─────────────────────────────────────────────────────────

class _FreeTimesToday extends StatelessWidget {
  const _FreeTimesToday({
    required this.availability,
    required this.pickedSlotId,
    required this.onPick,
  });

  final ProviderAvailabilityModel availability;
  final String? pickedSlotId;
  final ValueChanged<TimeSlotModel> onPick;

  @override
  Widget build(BuildContext context) {
    final DayAvailabilityModel? today = availability.today;
    final List<TimeSlotModel> free = today == null
        ? const <TimeSlotModel>[]
        : today.sortedSlots.where((TimeSlotModel s) => s.isAvailable).toList();
    if (free.isEmpty) {
      final String why = today == null || today.isClosed
          ? 'Closed today.'
          : 'Fully booked today.';
      return Text(
        '$why Tap Book to see the next free times.',
        style: AppTypography.bodyMedium.copyWith(
          fontSize: 15,
          color: AppColors.textSecondary,
        ),
      );
    }
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: free.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int i) {
          final TimeSlotModel slot = free[i];
          final bool on = slot.id == pickedSlotId;
          return Semantics(
            button: true,
            selected: on,
            label: 'Book today at ${slot.formattedTime}',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => onPick(slot),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? AppColors.textPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: on ? AppColors.textPrimary : const Color(0xFFDDDDDD),
                  ),
                ),
                child: Text(
                  slot.formattedTime,
                  style: AppTypography.titleSmall.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: on ? Colors.white : AppColors.textPrimary,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Floating controls and the Book bar ──────────────────────────────────────

/// Glass Back, Share and Save over the photos. Once the photos scroll away
/// a glass title bar with the business name fades in behind them.
class _TopControls extends StatelessWidget {
  const _TopControls({
    required this.title,
    required this.showTitle,
    required this.isFavorite,
    required this.onBack,
    required this.onShare,
    required this.onToggleFavorite,
  });

  final String title;
  final bool showTitle;
  final bool isFavorite;
  final VoidCallback onBack;
  final VoidCallback onShare;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) {
    final double top = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: top + 64,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: showTitle ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: const GlassSurface(
                  borderRadius: BorderRadius.zero,
                  shadow: false,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: top + 10,
            height: 44,
            child: Row(
              children: <Widget>[
                const SizedBox(width: 16),
                _GlassCircle(
                  icon: BotaIcons.caretLeft,
                  label: 'Back',
                  onTap: onBack,
                ),
                Expanded(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: showTitle ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: AppTypography.titleSmall.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                _GlassCircle(
                  icon: BotaIcons.shareNetwork,
                  label: 'Share',
                  onTap: onShare,
                ),
                const SizedBox(width: 8),
                _GlassCircle(
                  icon: isFavorite ? BotaIcons.heartFill : BotaIcons.heart,
                  label: isFavorite ? 'Saved' : 'Save',
                  color: isFavorite ? AppColors.primary : null,
                  onTap: onToggleFavorite,
                ),
                const SizedBox(width: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassCircle extends StatelessWidget {
  const _GlassCircle({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: GlassSurface(
            borderRadius: BorderRadius.circular(22),
            child: Center(
              child: Icon(
                icon,
                size: 20,
                color: color ?? AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BookBar extends StatelessWidget {
  const _BookBar({
    required this.fromPrice,
    required this.hasDeposit,
    required this.onBook,
  });

  final String fromPrice;
  final bool hasDeposit;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 76,
      child: GlassSurface(
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'From $fromPrice',
                      style: AppTypography.titleSmall.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      hasDeposit
                          ? 'A deposit holds your time'
                          : 'Pay at the business',
                      style: AppTypography.labelMedium.copyWith(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              BotaButton(label: 'Book', onPressed: onBook, expand: false),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Loading, empty and error bodies ──────────────────────────────────────────

/// Loading body (§16): cover-sized shimmer block plus skeleton replicas of
/// every section, so content doesn't jump when data lands.
class _LoadingBody extends StatelessWidget {
  const _LoadingBody();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Cover block.
          ShimmerSkeleton.block(width: double.infinity, height: 260),
          const SizedBox(height: 16),
          // Header card replica.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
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
                      ShimmerSkeleton.circle(size: 64),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ShimmerSkeleton.line(width: 180, height: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ShimmerSkeleton.line(width: 140, height: 14),
                  const SizedBox(height: 8),
                  ShimmerSkeleton.line(width: 200, height: 12),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const AvailabilitySectionSkeleton(),
          const SizedBox(height: 24),
          // Services skeleton: three card replicas.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ShimmerSkeleton.line(width: 110, height: 20),
                const SizedBox(height: 12),
                for (int i = 0; i < 3; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: 12),
                  Container(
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
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            ShimmerSkeleton.line(width: 150, height: 16),
                            ShimmerSkeleton.block(width: 70, height: 24),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ShimmerSkeleton.line(width: double.infinity),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            ShimmerSkeleton.line(width: 90, height: 16),
                            ShimmerSkeleton.block(width: 90, height: 40),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          const ReviewsSectionSkeleton(),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

/// Empty body: the provider has no bookable services — a dead end, but the
/// customer can still browse the profile's identity and contact info.
class _EmptyBody extends StatelessWidget {
  const _EmptyBody({required this.isAmharic});

  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: <Widget>[
        // Static cover block — no shimmer here; shimmer means loading.
        Container(
          height: 200,
          width: double.infinity,
          color: AppColors.surfaceAlt,
        ),
        Padding(
          padding: const EdgeInsets.all(24),
          child: SectionEmptyWidget(
            icon: BotaIcons.storefrontFill,
            title: isAmharic ? 'እስካሁን አገልግሎቶች የሉም' : 'No services yet',
            message: isAmharic
                ? 'ንግዱ አገልግሎቶቹን ሲያስገባ እዚህ ይታያሉ።'
                : 'This business hasn\'t listed bookable services yet. '
                      'Check back soon.',
          ),
        ),
      ],
    );
  }
}

/// Friendly recoverable error body (§18.2) with a mandatory Retry action.
class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.isAmharic, required this.onRetry});

  final bool isAmharic;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SectionErrorWidget(
        variant: SectionErrorVariant.full,
        title: isAmharic ? 'መረጃውን ማምጣት አልተቻለም' : "Couldn't load this business",
        message: isAmharic
            ? 'እባክዎ ግንኙነትዎን ያረጋግጡ እና እንደገና ይሞክሩ።'
            : 'Check your connection and try again — the business page '
                  'will be right here.',
        onRetry: onRetry,
      ),
    );
  }
}
