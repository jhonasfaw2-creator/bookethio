import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/area_preference.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/category_model.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../models/service_provider_model.dart';
import '../widgets/animated_swap.dart';
import '../widgets/app_content.dart';
import '../widgets/location_selector_bar.dart';
import '../widgets/provider_card_available.dart';
import '../widgets/provider_card_popular.dart';
import '../widgets/section_empty_widget.dart';
import '../widgets/section_error_widget.dart';
import '../widgets/section_header.dart';
import '../widgets/shimmer_skeleton.dart';

/// Demo-visible section states for the Home screen content.
enum HomeState { loaded, loading, empty, error }

/// The customer home screen (§19.1).
///
/// Layout order: greeting header (location + notifications) → search trigger
/// → horizontally scrollable category row → **Top Rated** priority
/// section → **Popular Near You** horizontal rail. Every section renders a
/// skeleton / empty / error variant driven by [state].
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenSearch,
    required this.onBook,
    this.onOpenProvider,
    this.onCategorySelected,
    this.onOpenNotifications,
    this.userName = '',
    this.unreadNotifications = 0,
  });

  /// Routed from the search trigger — `/search` in production.
  final VoidCallback onOpenSearch;

  /// Starts the booking flow for a provider.
  final ValueChanged<ServiceProviderModel> onBook;

  /// Opens the provider profile screen. Defaults to a demo snackbar so
  /// standalone previews keep working before navigation is wired.
  final ValueChanged<ServiceProviderModel>? onOpenProvider;
  final ValueChanged<CategoryModel>? onCategorySelected;
  final VoidCallback? onOpenNotifications;

  /// Display name for the greeting; empty disables personalization.
  final String userName;

  /// Unread notification count; 0 hides the badge.
  final int unreadNotifications;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Real data-load state — driven by the API, not a demo toggle.
  HomeState _state = HomeState.loading;

  DeliveryArea _area = DeliveryArea.all;

  List<ServiceProviderModel> _availableToday = const [];
  List<ServiceProviderModel> _popular = const [];
  List<CategoryModel> _categories = const [];

  @override
  void initState() {
    super.initState();
    _start();
  }

  /// Starts in the customer's preferred area (whole city until they pick).
  Future<void> _start() async {
    final DeliveryArea area = await AreaPreference.instance.load();
    if (!mounted) return;
    _area = area;
    await _load();
  }

  Future<void> _load() async {
    setState(() => _state = HomeState.loading);
    try {
      final values = await Future.wait<dynamic>([
        CustomerApi.instance.listProviders(
          sort: 'rating',
          location: _area.queryValue,
          limit: 5,
        ),
        CustomerApi.instance.listProviders(
          sort: 'popular',
          location: _area.queryValue,
          limit: 8,
        ),
        CustomerApi.instance.listCategories(),
      ]);

      if (!mounted) return;

      final List<ServiceProviderModel> featured =
          (values[0] as ProviderListResult).providers;
      final List<ServiceProviderModel> popular =
          (values[1] as ProviderListResult).providers;

      setState(() {
        _availableToday = featured;
        _popular = popular;
        _categories = values[2] as List<CategoryModel>;
        _state = featured.isEmpty && popular.isEmpty
            ? HomeState.empty
            : HomeState.loaded;
      });
    } on ApiException {
      if (!mounted) return;
      setState(() => _state = HomeState.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _HomeAppBar(
        isAmharic: isAmharic,
        userName: widget.userName,
        area: _area,
        unread: widget.unreadNotifications,
        onOpenNotifications: widget.onOpenNotifications,
        onAreaChanged: (DeliveryArea area) {
          setState(() => _area = area);
          AreaPreference.instance.save(area);
          _load();
        },
      ),
      // Wide viewports get a centred, capped column; phones are unaffected
      // because the cap is wider than the screen.
      body: AppContent(
        child: RefreshIndicator(
          color: AppColors.primary,
          backgroundColor: AppColors.surface,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: <Widget>[
              _SearchTrigger(onTap: widget.onOpenSearch),
              const SizedBox(height: 24),
              _CategoryRow(
                categories: _categories,
                onTap: (category) => widget.onCategorySelected?.call(category),
                onSeeAll: widget.onOpenSearch,
              ),
              const SizedBox(height: 24),
              // Demo-only state switcher — compiled out of release builds so
              // the toggle never ships to production.
              if (kDebugMode) ...<Widget>[
                _StateToggle(
                  current: _state,
                  onChanged: (HomeState s) => setState(() => _state = s),
                ),
                const SizedBox(height: 16),
              ],
              _AvailableTodaySection(
                state: _state,
                providers: _availableToday,
                onBook: widget.onBook,
                onProviderTap: _openProvider,
                onSeeAll: widget.onOpenSearch,
                onRetry: _load,
              ),
              const SizedBox(height: 24),
              _PopularSection(
                state: _state,
                providers: _popular,
                onProviderTap: _openProvider,
                onSeeAll: widget.onOpenSearch,
                onRetry: _load,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the provider profile, falling back to a demo snackbar when no
  /// navigation callback was provided (standalone previews, early tests).
  void _openProvider(ServiceProviderModel provider) {
    final ValueChanged<ServiceProviderModel>? handler = widget.onOpenProvider;
    if (handler != null) {
      handler(provider);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Selected ${provider.name}')));
    }
  }
}

/// App bar row: greeting + subtitle, location bar, notification bell.
class _HomeAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _HomeAppBar({
    required this.isAmharic,
    required this.userName,
    required this.area,
    required this.unread,
    required this.onAreaChanged,
    required this.onOpenNotifications,
  });

  final bool isAmharic;
  final String userName;
  final DeliveryArea area;
  final int unread;
  final ValueChanged<DeliveryArea> onAreaChanged;
  final VoidCallback? onOpenNotifications;

  /// Greeting row (48px incl. icon button) + subtitle + location bar.
  @override
  Size get preferredSize => const Size.fromHeight(144);

  @override
  Widget build(BuildContext context) {
    final int hour = DateTime.now().hour;
    final String greeting = isAmharic
        ? 'እንደምን አመሹ 👋'
        : hour < 12
        ? 'Good morning 👋'
        : hour < 17
        ? 'Good afternoon 👋'
        : 'Good evening 👋';
    final String nameSuffix = userName.isEmpty ? '' : ', $userName';

    return SafeArea(
      bottom: false,
      child: AppContent(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '$greeting$nameSuffix',
                          style: AppTypography.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isAmharic ? 'ምን ይፈልጋሉ?' : 'What are you looking for?',
                          style: AppTypography.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _NotificationButton(
                    unread: unread,
                    onPressed: onOpenNotifications,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  LocationSelectorBar(
                    areaName: area.name,
                    onAreaChanged: onAreaChanged,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Notification bell with an unread count badge (§13.3).
class _NotificationButton extends StatelessWidget {
  const _NotificationButton({required this.unread, this.onPressed});

  final int unread;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    // The unread count is visual only unless it is stated in the label; a
    // screen reader would otherwise just say "Notifications".
    return Semantics(
      button: true,
      label: unread > 0 ? 'Notifications, $unread unread' : 'Notifications',
      // Excluding the child's semantics also drops its tap action, so the
      // replacement node has to carry the activation itself.
      onTap: onPressed,
      excludeSemantics: true,
      child: IconButton(
        tooltip: 'Notifications',
        onPressed: onPressed,
        icon: Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          backgroundColor: AppColors.error,
          textStyle: AppTypography.labelSmall.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
          child: const Icon(Icons.notifications_outlined, size: 24),
        ),
      ),
    );
  }
}

/// Non-editable visual search field (§19.1.2) — routes to /search on tap.
class _SearchTrigger extends StatelessWidget {
  const _SearchTrigger({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Reads as a search field to assistive tech, not as a line of static text.
    return Semantics(
      button: true,
      label: 'Search services or businesses',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderStrong),
            ),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.search,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Search services or businesses',
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textPlaceholder,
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

/// Horizontally scrollable categories + trailing "See all" item (§19.1.3).
///
/// Launch set (§19.1): the seven spec'd verticals — Beauty, Barber, Fitness,
/// Medical, Auto, Photography, Cleaning. [MockData.categories] additionally
/// carries `moving`, which ships with the categories destination later.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.categories,
    required this.onTap,
    required this.onSeeAll,
  });

  final List<CategoryModel> categories;
  final ValueChanged<CategoryModel> onTap;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final List<CategoryModel> visibleCategories = categories
        .take(7)
        .toList(growable: false);

    return SizedBox(
      // Grows with the text scale so the tile labels never clip.
      height: AppContent.scaledHeight(context, 88),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: visibleCategories.length + 1, // + "See all"
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (BuildContext context, int index) {
          // Trailing "See all" tile.
          if (index == visibleCategories.length) {
            return _CategoryTile.seeAll(onTap: onSeeAll);
          }
          final CategoryModel category = visibleCategories[index];
          return _CategoryTile(
            category: category,
            onTap: () => onTap(category),
          );
        },
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.onTap})
    : isSeeAll = false;

  const _CategoryTile.seeAll({required this.onTap})
    : category = null,
      isSeeAll = true;

  final CategoryModel? category;
  final VoidCallback onTap;
  final bool isSeeAll;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    if (isSeeAll) {
      final String label = isAmharic ? 'ሁሉንም' : 'See all';
      return Semantics(
        button: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: _tile(
          icon: const Icon(
            Icons.grid_view_outlined,
            size: 20,
            color: AppColors.primary,
          ),
          label: label,
        ),
      );
    }

    final String title = category!.titleFor(Localizations.localeOf(context));

    return Semantics(
      button: true,
      label: title,
      onTap: onTap,
      excludeSemantics: true,
      child: _tile(
        icon: Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: AppColors.primarySoft,
            shape: BoxShape.circle,
          ),
          child: Icon(category!.icon, size: 20, color: AppColors.primary),
        ),
        label: title,
      ),
    );
  }

  /// Shared 72px tile chrome for the category and "See all" tiles.
  Widget _tile({required Widget icon, required String label}) {
    return Container(
      width: 72,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            icon,
            const SizedBox(height: 8),
            Text(
              label,
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// Demo state switcher: Loaded → Loading → Empty → Error chips.
/// Rendered only in debug builds (gated by [kDebugMode] at the call site).
class _StateToggle extends StatelessWidget {
  const _StateToggle({required this.current, required this.onChanged});

  final HomeState current;
  final ValueChanged<HomeState> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: <Widget>[
        for (final HomeState s in HomeState.values)
          ChoiceChip(
            label: Text(s.name),
            selected: s == current,
            onSelected: (_) => onChanged(s),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }
}

/// "Available Today" priority section with full state variants.
class _AvailableTodaySection extends StatelessWidget {
  const _AvailableTodaySection({
    required this.state,
    required this.providers,
    required this.onBook,
    required this.onProviderTap,
    required this.onSeeAll,
    required this.onRetry,
  });

  final HomeState state;
  final List<ServiceProviderModel> providers;
  final ValueChanged<ServiceProviderModel> onBook;
  final ValueChanged<ServiceProviderModel> onProviderTap;
  final VoidCallback onSeeAll;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeader(
          title: isAmharic ? 'ከፍተኛ ደረጃ ያላቸው' : 'Top Rated Near You',
          onSeeAll: state == HomeState.loaded && providers.isNotEmpty
              ? onSeeAll
              : null,
        ),
        const SizedBox(height: 12),
        // Crossfade between skeleton, list, empty and error instead of a
        // hard cut when the request resolves.
        AnimatedSwap(
          child: switch (state) {
            HomeState.loaded when providers.isEmpty => SectionEmptyWidget(
              key: const ValueKey<String>('available-empty'),
              icon: Icons.storefront_outlined,
              title: isAmharic ? 'ንግድ አልተገኘም' : 'No businesses found',
              message: isAmharic
                  ? 'ሌላ አካባቢ ይምረጡ።'
                  : 'Try another area to discover businesses.',
            ),
            HomeState.loaded => Column(
              key: const ValueKey<String>('available-loaded'),
              children: <Widget>[
                for (final ServiceProviderModel provider in providers)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ProviderCardAvailable(
                      provider: provider,
                      onTap: () => onProviderTap(provider),
                      onBook: () => onBook(provider),
                    ),
                  ),
              ],
            ),
            HomeState.loading => Column(
              key: const ValueKey<String>('available-loading'),
              children: <Widget>[
                for (int i = 0; i < 3; i++)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: ProviderCardSkeleton(),
                  ),
              ],
            ),
            HomeState.empty => SectionEmptyWidget(
              key: const ValueKey<String>('available-empty'),
              icon: Icons.storefront_outlined,
              title: isAmharic ? 'ንግድ አልተገኘም' : 'No businesses found',
              message: isAmharic
                  ? 'ሌላ አካባቢ ይምረጡ።'
                  : 'Try another area to discover businesses.',
            ),
            HomeState.error => SectionErrorWidget(
              key: const ValueKey<String>('available-error'),
              variant: SectionErrorVariant.banner,
              message: isAmharic
                  ? 'ንግዶችን መጫን አልተቻለም።'
                  : "We couldn't load top rated businesses.",
              onRetry: onRetry,
            ),
          },
        ),
      ],
    );
  }
}

/// "Popular Near You" horizontal rail with state variants.
class _PopularSection extends StatelessWidget {
  const _PopularSection({
    required this.state,
    required this.providers,
    required this.onProviderTap,
    required this.onSeeAll,
    required this.onRetry,
  });

  final HomeState state;
  final List<ServiceProviderModel> providers;
  final ValueChanged<ServiceProviderModel> onProviderTap;
  final VoidCallback onSeeAll;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SectionHeader(
          title: isAmharic ? 'አቅራቢያ ታዋቂ' : 'Popular Near You',
          onSeeAll: state == HomeState.loaded && providers.isNotEmpty
              ? onSeeAll
              : null,
        ),
        const SizedBox(height: 12),
        AnimatedSwap(
          child: switch (state) {
            HomeState.loaded => SizedBox(
              key: const ValueKey<String>('popular-loaded'),
              height: AppContent.scaledHeight(context, 280),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: providers.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (BuildContext context, int index) =>
                    ProviderCardPopular(
                      provider: providers[index],
                      onTap: () => onProviderTap(providers[index]),
                    ),
              ),
            ),
            HomeState.loading => SizedBox(
              key: const ValueKey<String>('popular-loading'),
              height: AppContent.scaledHeight(context, 280),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 3,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (BuildContext context, int index) =>
                    const PopularCardSkeleton(),
              ),
            ),
            HomeState.empty => SectionEmptyWidget(
              key: const ValueKey<String>('popular-empty'),
              icon: Icons.storefront_outlined,
              title: isAmharic ? 'እስካሁን ምንም የለም' : 'Nothing here yet',
              message: isAmharic
                  ? 'በቅርብ ጊዜ ይመልከቱ።'
                  : 'Popular businesses near you will show up here.',
            ),
            HomeState.error => SectionErrorWidget(
              key: const ValueKey<String>('popular-error'),
              variant: SectionErrorVariant.banner,
              message: isAmharic
                  ? 'መረጃውን ማምጣት አልተቻለም።'
                  : "We couldn't load popular providers.",
              onRetry: onRetry,
            ),
          },
        ),
      ],
    );
  }
}
