import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/availability_models.dart';
import '../services/links.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../services/favorite_storage.dart';
import '../models/review_model.dart';
import '../models/service_model.dart';
import '../models/service_provider_model.dart';
import '../widgets/cancellation_policy_section.dart';
import '../widgets/gallery_strip.dart';
import '../widgets/availability_section.dart';
import '../widgets/reviews_section.dart';
import '../widgets/section_empty_widget.dart';
import '../widgets/section_error_widget.dart';
import '../widgets/section_header.dart';
import '../widgets/shimmer_skeleton.dart';
import '../widgets/verified_badge.dart';

/// Data-load state of the profile screen. Loading and error render
/// screen-level variants (§16, §18.2); empty is the no-services dead end.
enum ProfileLoadState { loading, loaded, empty, error }

/// Customer-facing provider profile (§19.3).
///
/// Scrolling layout: cover + profile header (identity, rating, status,
/// Available-today pill) → About → Contact & location → **Availability**
/// (day strip + slot chips) → **Services** → **Reviews**. A sticky bottom
/// "Book a Service" bar completes the booking path; back and favorite
/// float over the cover image. Favorites are stored locally until the backend
/// provides a customer favorites endpoint.
///
/// Business and service content comes from the public customer API. The API
/// does not currently expose availability or reviews, so those sections
/// receive empty lists rather than generated demo content.
///
/// Implementation note (§19.3.5): the header deliberately does **not** use a
/// `SliverAppBar` + `SliverToBoxAdapter` pair. A viewport paints its first
/// sliver on top (`SliverPaintOrder.decreasing`), which would hide the
/// identity card's overlap onto the cover. Siblings inside a `Column` paint
/// first→last instead, so a plain `SingleChildScrollView` + `Column` renders
/// the straddling avatar correctly while back/favorite stay visible in a
/// floating overlay bar.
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

  /// Week-ahead availability, if supplied by a future customer API.
  final ProviderAvailabilityModel? availability;

  /// Verified-customer reviews, if supplied by a future customer API.
  final List<ReviewModel>? reviews;

  /// Data-load state of the screen content.
  final ProfileLoadState state;

  /// Starts the booking flow for a service. Demo snackbar in production
  /// stub until Prompt 4.
  final ValueChanged<ServiceModel>? onBook;

  /// Observes slot selection (analytics / booking-payload wiring). The
  /// screen owns selection state internally.
  final ValueChanged<TimeSlotModel>? onSlotSelected;

  /// Invoked by the error state's Retry button.
  final VoidCallback? onRetry;
  final ValueChanged<bool>? onFavoriteChanged;

  @override
  State<ProviderProfileScreen> createState() => _ProviderProfileScreenState();
}

class _ProviderProfileScreenState extends State<ProviderProfileScreen> {
  /// Cover height minus the overlay bar's extent — past this offset the
  /// floating bar gains a solid surface so its controls stay legible.
  static const double _barBackgroundThreshold = 200;

  bool _isFavorite = false;
  bool _showBarBackground = false;
  String? _selectedSlotId;

  late final ScrollController _scrollController;

  // API-loaded services (falls back to widget.services / mock when null).
  List<ServiceModel>? _apiServices;
  bool _loadingServices = false;
  String? _servicesError;

  /// Small translation helper while `.arb` localization hasn't landed yet.
  bool get _isAmharic => Localizations.localeOf(context).languageCode == 'am';

  /// Resolved data with deterministic defaults.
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
    // Load real services from the API when the caller didn't provide any.
    if (widget.services == null) {
      _loadServices();
    }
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
    final bool show =
        _scrollController.hasClients &&
        _scrollController.offset > _barBackgroundThreshold;
    if (show != _showBarBackground) {
      setState(() => _showBarBackground = show);
    }
  }

  @override
  void didUpdateWidget(covariant ProviderProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Clear a stale selection when the availability data changes identity —
    // the previously picked slot may no longer exist or be bookable.
    if (!identical(oldWidget.availability, widget.availability) &&
        _selectedSlotId != null) {
      final bool stillExists = _availability.days.any(
        (DayAvailabilityModel day) =>
            day.slots.any((TimeSlotModel slot) => slot.id == _selectedSlotId),
      );
      if (!stillExists) setState(() => _selectedSlotId = null);
    }
  }

  // ── Status predicates driving the sticky CTA and banner ─────────────────

  bool get _closedToday => !(_availability.today?.isOpen ?? false);

  bool get _fullyBookedToday => (_availability.today?.isFullyBooked ?? false);

  /// Selected slot model, when the id still resolves to an available slot.
  TimeSlotModel? get _selectedSlot {
    if (_selectedSlotId == null) return null;
    for (final DayAvailabilityModel day in _availability.days) {
      for (final TimeSlotModel slot in day.slots) {
        if (slot.id == _selectedSlotId) return slot;
      }
    }
    return null;
  }

  /// Label + enabled state for the sticky booking bar (§19.3.7).
  (String label, bool enabled)? get _bookBar {
    switch (widget.state) {
      case ProfileLoadState.loading:
      case ProfileLoadState.error:
        return null; // bar hidden while the content isn't bookable
      case ProfileLoadState.empty:
        return null; // §17: empty replaces the booking path entirely
      case ProfileLoadState.loaded:
        if (_closedToday && !_availability.hasAnyAvailability) {
          return ('Closed today', false);
        }
        if (_fullyBookedToday && _selectedSlot == null) {
          return ('Fully booked today', false);
        }
        final TimeSlotModel? slot = _selectedSlot;
        final String timeSuffix = slot == null
            ? ''
            : ' · ${slot.formattedTime}';
        return ('Book a Service$timeSuffix', true);
    }
  }

  void _handleSlotSelected(TimeSlotModel slot) {
    setState(() => _selectedSlotId = slot.id);
    widget.onSlotSelected?.call(slot);
  }

  void _handleBook() {
    final TimeSlotModel? slot = _selectedSlot;
    final List<ServiceModel> services = _services;

    // Booking always starts from a concrete service; without a picked
    // service we route to the first listed one — the screen's own CTA is
    // the entry point, the Services section is the chooser.
    if (services.isEmpty) return;

    final ServiceModel service = services.first;
    final ValueChanged<ServiceModel>? handler = widget.onBook;
    if (handler != null) {
      handler(service);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            slot == null
                ? 'Booking ${service.name} at ${widget.provider.name}'
                : 'Booking ${service.name} · ${slot.formattedTime}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ServiceProviderModel provider = widget.provider;

    final (String label, bool enabled)? bookBar = _bookBar;

    return Scaffold(
      backgroundColor: AppColors.background,
      // Sticky bottom booking bar (§19.3.7) — SafeArea-wrapped by Scaffold.
      bottomNavigationBar: bookBar == null
          ? null
          : _BookingBar(
              label: bookBar.$1,
              enabled: bookBar.$2,
              onPressed: _handleBook,
            ),
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: switch (widget.state) {
              ProfileLoadState.loading => const _LoadingBody(),
              ProfileLoadState.error => _ErrorBody(
                isAmharic: _isAmharic,
                onRetry:
                    widget.onRetry ??
                    () {}, // screen-owned retry is a no-op stub
              ),
              ProfileLoadState.empty => _EmptyBody(isAmharic: _isAmharic),
              ProfileLoadState.loaded => _LoadedBody(
                key: ValueKey<String>('profile-${provider.id}'),
                controller: _scrollController,
                provider: provider,
                availability: _availability,
                reviews: _reviews,
                services: _services,
                servicesLoading: _loadingServices,
                servicesError: _servicesError,
                onServicesRetry: _loadServices,
                selectedSlotId: _selectedSlotId,
                onSlotSelected: _handleSlotSelected,
                onBookService: _handleBookService,
              ),
            },
          ),
          // Floating top bar: back + favorite over the cover, gaining a
          // solid surface once the cover scrolls away.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _TopBar(
              showBackground: _showBarBackground,
              title: provider.name,
              isFavorite: _isFavorite,
              isAmharic: _isAmharic,
              onBack: () => Navigator.of(context).maybePop(),
              onToggleFavorite: () async {
                final ids = await FavoriteStorage.instance.toggle(provider.id);
                if (mounted) {
                  setState(() => _isFavorite = ids.contains(provider.id));
                  widget.onFavoriteChanged?.call(_isFavorite);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  void _handleBookService(ServiceModel service) {
    final ValueChanged<ServiceModel>? handler = widget.onBook;
    if (handler != null) {
      handler(service);
    } else {
      final TimeSlotModel? slot = _selectedSlot;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            slot == null
                ? 'Booking ${service.name} at ${widget.provider.name}'
                : 'Booking ${service.name} · ${slot.formattedTime}',
          ),
        ),
      );
    }
  }
}

// ── Screen bodies ────────────────────────────────────────────────────────────

/// Loaded content: cover → header → about → contact → availability →
/// services → reviews. The closed/fully-booked banner sits right under the
/// header so the status is impossible to miss.
class _LoadedBody extends StatelessWidget {
  const _LoadedBody({
    super.key,
    required this.controller,
    required this.provider,
    required this.availability,
    required this.reviews,
    required this.services,
    required this.selectedSlotId,
    required this.onSlotSelected,
    required this.onBookService,
    this.servicesLoading = false,
    this.servicesError,
    this.onServicesRetry,
  });

  /// Scroll controller owned by the screen — drives the top-bar background.
  final ScrollController controller;

  final ServiceProviderModel provider;
  final ProviderAvailabilityModel availability;
  final List<ReviewModel> reviews;
  final List<ServiceModel> services;
  final String? selectedSlotId;
  final ValueChanged<TimeSlotModel> onSlotSelected;
  final ValueChanged<ServiceModel> onBookService;

  /// True while services are being fetched — shows a small inline spinner.
  final bool servicesLoading;

  /// Error message from the services fetch; null when OK.
  final String? servicesError;

  /// Retry handler for the services fetch error.
  final VoidCallback? onServicesRetry;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';
    final bool closedToday = !(availability.today?.isOpen ?? false);
    final bool fullyBookedToday = availability.today?.isFullyBooked ?? false;

    return SingleChildScrollView(
      controller: controller,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _CoverImage(height: 260, imageUrl: provider.imageUrl),
          _ProfileHeader(
            provider: provider,
            availableToday: availability.hasSlotsToday,
          ),
          // Closed / fully-booked banner (§19.3.3) — friendly, never red.
          if (closedToday || fullyBookedToday) ...<Widget>[
            Transform.translate(
              offset: const Offset(0, -12),
              child: _ClosedBanner(isClosed: closedToday, isAmharic: isAmharic),
            ),
          ] else
            const SizedBox(height: 10),
          if (provider.description != null) ...<Widget>[
            _AboutSection(description: provider.description!),
            const SizedBox(height: 24),
          ],
          if (provider.gallery.isNotEmpty) ...<Widget>[
            GalleryStrip(photos: provider.gallery),
            const SizedBox(height: 24),
          ],
          _ContactCard(provider: provider),
          const SizedBox(height: 24),
          AvailabilitySection(
            availability: availability,
            selectedSlotId: selectedSlotId,
            onSlotSelected: onSlotSelected,
          ),
          const SizedBox(height: 24),
          _ServicesSection(
            services: services,
            loading: servicesLoading,
            error: servicesError,
            onRetry: onServicesRetry,
            onBook: onBookService,
          ),
          const SizedBox(height: 24),
          CancellationPolicySection(
            businessPolicy: provider.cancellationPolicy,
          ),
          const SizedBox(height: 24),
          ReviewsSection(
            rating: provider.rating,
            reviewCount: provider.reviewCount,
            reviews: reviews,
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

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
            icon: Icons.storefront_outlined,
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

/// Friendly closed / fully-booked banner under the profile header.
class _ClosedBanner extends StatelessWidget {
  const _ClosedBanner({required this.isClosed, required this.isAmharic});

  final bool isClosed;
  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.warningSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            const Icon(
              Icons.info_outline,
              size: 20,
              color: AppColors.onWarningSoft,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isClosed
                    ? (isAmharic
                          ? 'ዛሬ አይከፍትም — የሚቀጥለውን ቀን ይመልከቱ።'
                          : 'Closed today — check the next open day below.')
                    : (isAmharic
                          ? 'ዛሬ ሁሉም ሰዓቶች ተይዘዋል — ከነገ ይምረጡ።'
                          : 'Fully booked today — pick a slot from another day.'),
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.onWarningSoft,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sticky bottom booking bar ────────────────────────────────────────────────

/// Sticky "Book a Service" CTA (§19.3.7): 56px-tall indigo fill, always
/// docked above the safe area. Disabled (surfaceAlt) in closed /
/// fully-booked / empty situations, with honest label copy.
class _BookingBar extends StatelessWidget {
  const _BookingBar({
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return BottomAppBar(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SizedBox(
        height: 48,
        child: FilledButton(
          onPressed: enabled ? onPressed : null,
          style: FilledButton.styleFrom(
            // Full-width, 48px — the screen's dominant action.
            minimumSize: const Size.fromHeight(48),
            textStyle: AppTypography.labelLarge.copyWith(fontSize: 16),
          ),
          child: Text(label),
        ),
      ),
    );
  }
}

// ── Top bar overlay ──────────────────────────────────────────────────────────

/// Floating top-bar overlay (§19.3): a scroll-aware solid surface plus a
/// controls row of 44px circular back and favorite buttons.
///
/// The surface layer and the scrolled title live under [IgnorePointer] so
/// drags starting on the bar still reach the scroll view beneath; only the
/// two buttons claim hits. The title only enters the tree once the cover
/// has scrolled away, so the business name stays unique for finders and
/// screen readers while the full header card is visible.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.showBackground,
    required this.title,
    required this.isFavorite,
    required this.isAmharic,
    required this.onBack,
    required this.onToggleFavorite,
  });

  final bool showBackground;
  final String title;
  final bool isFavorite;
  final bool isAmharic;
  final VoidCallback onBack;
  final VoidCallback onToggleFavorite;

  /// Controls row height: 44px buttons + 2×8px padding.
  static const double _barHeight = 60;

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.paddingOf(context).top;

    // A Stack with only Positioned children collapses to zero height when it
    // receives a loose height constraint (as it does from the outer
    // `Positioned(top: 0, left: 0, right: 0)`). Sizing the bar explicitly
    // keeps the hit-test region non-empty so the circular buttons receive
    // taps instead of throwing "Cannot hit test a render box with no size".
    return SizedBox(
      height: topInset + _barHeight,
      child: Stack(
        children: <Widget>[
          // Solid surface once the cover scrolls away. Pointer-transparent —
          // tight top/side constraints, loose bottom, so [height] applies.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                height: topInset + _barHeight,
                color: showBackground ? AppColors.surface : Colors.transparent,
              ),
            ),
          ),
          // Controls row — only the circular buttons claim hits.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: _barHeight,
                child: Row(
                  children: <Widget>[
                    _CircleIconButton(
                      icon: Icons.arrow_back,
                      tooltip: 'Back',
                      onTap: onBack,
                    ),
                    Expanded(
                      child: IgnorePointer(
                        child: showBackground
                            ? Text(
                                title,
                                style: AppTypography.titleSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              )
                            : null,
                      ),
                    ),
                    _CircleIconButton(
                      icon: isFavorite ? Icons.favorite : Icons.favorite_border,
                      tooltip: isAmharic ? 'ተወዳጅ' : 'Favorite',
                      iconColor: isFavorite ? AppColors.error : null,
                      onTap: onToggleFavorite,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 44px frosted circular control that floats over the cover image —
/// back and favorite (§19.3).
class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: AppColors.surface,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Tooltip(
            message: tooltip,
            triggerMode: TooltipTriggerMode.longPress,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                icon,
                size: 22,
                color: iconColor ?? AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Cover & identity header ──────────────────────────────────────────────────

/// Cover photo area at the top of the scroll view. Renders a `surfaceAlt`
/// block with a neutral placeholder when the URL is null or fails (§10.1) —
/// same rule as the provider cards.
class _CoverImage extends StatelessWidget {
  const _CoverImage({required this.imageUrl, this.height = 260});

  final String? imageUrl;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Container(
        color: AppColors.surfaceAlt,
        child: (imageUrl == null || imageUrl!.isEmpty)
            ? const Center(
                child: Icon(
                  Icons.storefront_outlined,
                  size: 48,
                  color: AppColors.textPlaceholder,
                ),
              )
            : Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Center(
                  child: Icon(
                    Icons.storefront_outlined,
                    size: 48,
                    color: AppColors.textPlaceholder,
                  ),
                ),
              ),
      ),
    );
  }
}

/// White identity card overlapping the cover: avatar, name + verified
/// badge, rating + review count, the open/closed status row, and the
/// "Available today" pill when slots remain (§19.3.3).
///
/// The card is painted 28px above its layout slot so the 64px avatar
/// straddles the cover's bottom edge. This relies on box-child paint order
/// (cover before card), which the Column guarantees.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.provider, this.availableToday = false});

  final ServiceProviderModel provider;

  /// Whether the business has bookable slots remaining today — shows the
  /// green "Available today" pill.
  final bool availableToday;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';
    final bool hasHours =
        provider.openTime != null && provider.closeTime != null;

    return Transform.translate(
      // Half the avatar's exposed height so the circle straddles the cover.
      offset: const Offset(0, -28),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                // Avatar top sits at the card's top edge; the card itself is
                // translated up 28px, so the avatar straddles the cover.
                _ProfileAvatar(provider: provider),
                const SizedBox(width: 12),
                // Nested Expanded: outer shares row space, inner ellipsizes
                // long business names on small phones.
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            provider.name,
                            style: AppTypography.titleLarge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (provider.isVerified) ...<Widget>[
                          const SizedBox(width: 6),
                          const VerifiedBadge(size: 22),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Rating row.
            Row(
              children: <Widget>[
                const Icon(Icons.star_rounded, size: 18, color: AppColors.star),
                const SizedBox(width: 4),
                Text(provider.ratingText, style: AppTypography.titleSmall),
                const SizedBox(width: 4),
                Text(provider.reviewCountText, style: AppTypography.bodySmall),
              ],
            ),
            const SizedBox(height: 8),
            // Status row: colored dot + Open/Closed copy, or a plain location
            // line when the business has no opening hours on file.
            Row(
              children: <Widget>[
                if (hasHours) ...<Widget>[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: provider.isOpenNow
                          ? AppColors.success
                          : AppColors.error,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      provider.formattedHours,
                      style: AppTypography.bodySmall.copyWith(
                        color: provider.isOpenNow
                            ? AppColors.success
                            : AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ] else ...<Widget>[
                  const Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      provider.location,
                      style: AppTypography.bodySmall,
                    ),
                  ),
                ],
                if (availableToday) ...<Widget>[
                  const SizedBox(width: 8),
                  _HeaderAvailablePill(
                    label: isAmharic ? 'ዛሬ ክፍት ነው' : 'Available today',
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Success-tinted "Available today" pill in the header status row.
class _HeaderAvailablePill extends StatelessWidget {
  const _HeaderAvailablePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: AppTypography.labelSmall.copyWith(
          color: AppColors.onSuccessSoft,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 64px circular profile photo overlapping the cover image, with the
/// category icon as the null/failed-URL fallback (§10.1 placeholder rule).
class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.provider});

  final ServiceProviderModel provider;

  @override
  Widget build(BuildContext context) {
    final bool hasImage =
        provider.imageUrl != null && provider.imageUrl!.isNotEmpty;

    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.border, width: 2),
      ),
      child: ClipOval(
        child: hasImage
            ? Image.network(
                provider.imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  provider.category.icon,
                  size: 28,
                  color: AppColors.primary,
                ),
              )
            : Icon(provider.category.icon, size: 28, color: AppColors.primary),
      ),
    );
  }
}

// ── About & contact ──────────────────────────────────────────────────────────

/// "About" block — short business description (§19.3).
class _AboutSection extends StatelessWidget {
  const _AboutSection({required this.description});

  final String description;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(title: isAmharic ? 'ስለ ንግዱ' : 'About'),
          const SizedBox(height: 8),
          Text(
            description,
            style: AppTypography.bodyLarge.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Contact & location card: phone, full address, area, hours.
/// Rows hide when the provider has no data for them.
class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.provider});

  final ServiceProviderModel provider;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(
            title: isAmharic ? 'እውቂያ እና አድራሻ' : 'Contact & Location',
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: <Widget>[
                if (provider.phone != null)
                  _ContactRow(
                    icon: Icons.phone_outlined,
                    title: isAmharic ? 'ስልክ' : 'Phone',
                    value: provider.phone!,
                    onTap: () => openLink(context, phoneUri(provider.phone!)),
                  ),
                if (provider.fullAddress != null) ...<Widget>[
                  if (provider.phone != null)
                    const Divider(height: 1, thickness: 1, indent: 56),
                  _ContactRow(
                    icon: Icons.location_on_outlined,
                    title: isAmharic ? 'አድራሻ' : 'Address',
                    value: provider.fullAddress!,
                    onTap: () =>
                        openLink(context, mapsUri(provider.fullAddress!)),
                  ),
                ],
                if (provider.openTime != null &&
                    provider.closeTime != null) ...<Widget>[
                  const Divider(height: 1, thickness: 1, indent: 56),
                  _ContactRow(
                    icon: Icons.access_time_outlined,
                    title: isAmharic ? 'ሰዓታት' : 'Hours',
                    value: '${provider.formattedHours} · ${provider.location}',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One tappable row inside [_ContactCard].
class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: AppColors.primarySoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: AppTypography.labelSmall),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: AppTypography.bodyMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textPlaceholder,
              ),
          ],
        ),
      ),
    );
  }
}

// ── Services ─────────────────────────────────────────────────────────────────

/// "Services" section — one white card per service with name, duration
/// chip, ETB price, one-line description, and an explicit Book button.
class _ServicesSection extends StatelessWidget {
  const _ServicesSection({
    required this.services,
    required this.onBook,
    this.loading = false,
    this.error,
    this.onRetry,
  });

  final List<ServiceModel> services;
  final ValueChanged<ServiceModel> onBook;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionHeader(title: isAmharic ? 'አገልግሎቶች' : 'Services'),
          const SizedBox(height: 12),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.primary,
                  ),
                ),
              ),
            )
          else if (error != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  error!,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(isAmharic ? 'እንደገና ሞክር' : 'Retry'),
                ),
              ],
            )
          else if (services.isEmpty)
            Text(
              isAmharic ? 'እስካሁን አገልግሎቶች የሉም።' : 'No services listed yet.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            )
          else
            Column(
              children: <Widget>[
                for (int i = 0; i < services.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: 12),
                  _ServiceCard(
                    service: services[i],
                    onBook: () => onBook(services[i]),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

/// One bookable service row per §19.3.4.
class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.service, required this.onBook});

  final ServiceModel service;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Name + duration chip row.
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  service.name,
                  style: AppTypography.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.schedule,
                      size: 12,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      service.formattedDuration,
                      style: AppTypography.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (service.description != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              service.description!,
              style: AppTypography.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 12),
          // Price + Book action row.
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      service.formattedPrice,
                      style: AppTypography.titleSmall.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    if (service.formattedDeposit != null)
                      Text(
                        '${service.formattedDeposit} deposit to book',
                        style: AppTypography.bodySmall,
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 40,
                child: FilledButton(
                  onPressed: onBook,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    Localizations.localeOf(context).languageCode == 'am'
                        ? 'አስይዝ'
                        : 'Book',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
