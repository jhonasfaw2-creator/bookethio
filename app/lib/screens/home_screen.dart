import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/glass_icon.dart';
import '../design_system/widgets/glass_surface.dart';
import '../models/booking_models.dart';
import '../models/category_model.dart';
import '../models/service_provider_model.dart';
import '../services/api_client.dart';
import '../services/area_preference.dart';
import '../services/customer_api.dart';
import '../services/favorite_storage.dart';
import '../services/sign_in.dart';
import '../widgets/bota_tab_bar.dart';
import '../widgets/business_card.dart';
import '../widgets/location_selector_bar.dart';
import '../widgets/shimmer_skeleton.dart';

/// Where the Home feed is: still loading, shown, or failed.
enum HomeState { loading, loaded, error }

/// BOTA Home (locked prototype v5, docs/design/prototypes/home.html).
///
/// A short violet band holds the location, the bell, the avatar and a
/// one-line greeting; the search field sits on its bottom edge. Scrolling
/// folds the band away and docks the search on a white strip. Below:
/// Book again, Your next booking, the glass category grid, the Popular rail
/// and the Top rated cards.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenSearch,
    required this.onBook,
    this.onOpenProvider,
    this.onCategorySelected,
    this.onOpenNotifications,
    this.onOpenProfile,
    this.onOpenBookings,
    this.userName = '',
    this.unreadNotifications = 0,
    this.bookingsRevision = 0,
  });

  final VoidCallback onOpenSearch;
  final ValueChanged<ServiceProviderModel> onBook;
  final ValueChanged<ServiceProviderModel>? onOpenProvider;
  final ValueChanged<CategoryModel>? onCategorySelected;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenBookings;

  /// First name for the greeting; empty for a guest.
  final String userName;
  final int unreadNotifications;

  /// Bumped by the shell when bookings change, so Home reloads its row.
  final int bookingsRevision;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeState _state = HomeState.loading;
  DeliveryArea _area = DeliveryArea.all;

  List<ServiceProviderModel> _topRated = const <ServiceProviderModel>[];
  List<ServiceProviderModel> _popular = const <ServiceProviderModel>[];
  List<CategoryModel> _categories = const <CategoryModel>[];
  List<CustomerBookingModel> _bookings = const <CustomerBookingModel>[];
  Set<String> _saved = const <String>{};

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (old.bookingsRevision != widget.bookingsRevision ||
        old.userName != widget.userName) {
      _loadBookings();
    }
  }

  Future<void> _start() async {
    final DeliveryArea area = await AreaPreference.instance.load();
    final Set<String> saved = await FavoriteStorage.instance.load();
    if (!mounted) return;
    _area = area;
    _saved = saved;
    await Future.wait<void>(<Future<void>>[_load(), _loadBookings()]);
  }

  Future<void> _load() async {
    if (_state != HomeState.loaded) setState(() => _state = HomeState.loading);
    try {
      final List<dynamic> v = await Future.wait<dynamic>(<Future<dynamic>>[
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
      setState(() {
        _topRated = (v[0] as ProviderListResult).providers;
        _popular = (v[1] as ProviderListResult).providers;
        _categories = v[2] as List<CategoryModel>;
        _state = HomeState.loaded;
      });
    } on ApiException {
      if (mounted) setState(() => _state = HomeState.error);
    }
  }

  /// Book again and Your next booking need an account; a guest has neither.
  Future<void> _loadBookings() async {
    if (!isSignedIn) {
      if (_bookings.isNotEmpty) setState(() => _bookings = const []);
      return;
    }
    try {
      final List<CustomerBookingModel> list = await CustomerApi.instance
          .listMyBookings();
      if (mounted) setState(() => _bookings = list);
    } on ApiException {
      // Home still works without them.
    }
  }

  Future<void> _refresh() async {
    HapticFeedback.lightImpact();
    await Future.wait<void>(<Future<void>>[_load(), _loadBookings()]);
  }

  Future<void> _pickArea() async {
    final DeliveryArea? area = await showAreaSheet(
      context,
      areaName: _area.name,
    );
    if (area == null || area.id == _area.id || !mounted) return;
    setState(() => _area = area);
    AreaPreference.instance.save(area);
    _load();
  }

  Future<void> _toggleSave(ServiceProviderModel p) async {
    HapticFeedback.lightImpact();
    final bool was = _saved.contains(p.id);
    final Set<String> next = await FavoriteStorage.instance.toggle(p.id);
    if (!mounted) return;
    setState(() => _saved = next);
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text(was ? 'Removed from saved' : 'Saved ${p.name}'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            final Set<String> back = await FavoriteStorage.instance.toggle(
              p.id,
            );
            if (mounted) setState(() => _saved = back);
          },
        ),
      ),
    );
  }

  void _open(ServiceProviderModel p) =>
      (widget.onOpenProvider ?? widget.onBook)(p);

  /// The soonest booking that is still ahead.
  CustomerBookingModel? get _next {
    final DateTime now = DateTime.now();
    final List<CustomerBookingModel> ahead =
        _bookings
            .where(
              (b) => upcomingStatuses.contains(b.status) && _at(b).isAfter(now),
            )
            .toList()
          ..sort((a, b) => _at(a).compareTo(_at(b)));
    return ahead.isEmpty ? null : ahead.first;
  }

  /// One shortcut per place and service you finished there, newest first.
  List<CustomerBookingModel> get _again {
    final List<CustomerBookingModel> done =
        _bookings.where((b) => b.status == BookingStatus.completed).toList()
          ..sort((a, b) => _at(b).compareTo(_at(a)));
    final Set<String> seen = <String>{};
    return <CustomerBookingModel>[
      for (final CustomerBookingModel b in done)
        if (seen.add('${b.provider.id}/${b.service.id}')) b,
    ].take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final CustomerBookingModel? next = _next;
    final List<CustomerBookingModel> again = _again;
    final String first = widget.userName.split(' ').first;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        backgroundColor: AppColors.surface,
        edgeOffset: mq.padding.top + 68,
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            SliverPersistentHeader(
              pinned: true,
              delegate: _BandDelegate(
                topPadding: mq.padding.top,
                textScale: mq.textScaler.scale(1),
                areaName: _area.id == DeliveryArea.all.id
                    ? 'Addis Ababa'
                    : _area.name,
                greeting: first.isEmpty
                    ? 'Selam. What can we book?'
                    : 'Selam, $first. What can we book?',
                initials: _initials(widget.userName),
                unread: widget.unreadNotifications,
                onArea: _pickArea,
                onBell: widget.onOpenNotifications,
                onAvatar: widget.onOpenProfile,
                onSearch: widget.onOpenSearch,
              ),
            ),
            if (again.isNotEmpty)
              SliverToBoxAdapter(
                child: _BookAgainRow(
                  items: again,
                  onTap: (b) => _open(b.provider),
                ),
              ),
            if (next != null) ...<Widget>[
              const _Heading('Your next booking'),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _NextBookingCard(
                    booking: next,
                    at: _at(next),
                    onTap: widget.onOpenBookings,
                  ),
                ),
              ),
            ],
            ..._feed(context),
            SliverToBoxAdapter(
              child: SizedBox(height: kBotaTabBarClearance + 24),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _feed(BuildContext context) {
    if (_state == HomeState.error) {
      return <Widget>[SliverToBoxAdapter(child: _ErrorBlock(onRetry: _load))];
    }
    final bool loading = _state == HomeState.loading;
    return <Widget>[
      const _Heading('Categories'),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        sliver: SliverToBoxAdapter(
          child: loading
              ? const _CategorySkeleton()
              : _CategoryGrid(
                  categories: _categories,
                  onTap: (c) => widget.onCategorySelected?.call(c),
                  onMore: widget.onOpenSearch,
                ),
        ),
      ),
      if (loading || _popular.isNotEmpty) ...<Widget>[
        _Heading(
          'Popular near you',
          action: loading ? null : widget.onOpenSearch,
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 140 + 64 * MediaQuery.textScalerOf(context).scale(1),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: loading ? 3 : _popular.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, i) => loading
                  ? const _CardSkeleton(width: 236, height: 140)
                  : BusinessCard(
                      provider: _popular[i],
                      saved: _saved.contains(_popular[i].id),
                      onToggleSave: () => _toggleSave(_popular[i]),
                      onTap: () => _open(_popular[i]),
                    ),
            ),
          ),
        ),
      ],
      if (loading || _topRated.isNotEmpty) ...<Widget>[
        const _Heading('Top rated near you'),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.separated(
            itemCount: loading ? 2 : _topRated.length,
            separatorBuilder: (_, _) => const SizedBox(height: 24),
            itemBuilder: (context, i) => loading
                ? const _CardSkeleton(height: 210)
                : BusinessCard(
                    wide: true,
                    provider: _topRated[i],
                    saved: _saved.contains(_topRated[i].id),
                    onToggleSave: () => _toggleSave(_topRated[i]),
                    onTap: () => _open(_topRated[i]),
                  ),
          ),
        ),
      ],
      if (!loading && _popular.isEmpty && _topRated.isEmpty)
        SliverToBoxAdapter(
          child: _EmptyArea(areaName: _area.name, onChangeArea: _pickArea),
        ),
    ];
  }
}

DateTime _at(CustomerBookingModel b) =>
    DateTime(b.date.year, b.date.month, b.date.day, b.slot.hour, b.slot.minute);

String _initials(String name) {
  final List<String> parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '';
  final String a = parts.first.characters.first;
  final String b = parts.length > 1 ? parts.last.characters.first : '';
  return (a + b).toUpperCase();
}

// ── The violet band that folds into a docked search strip ─────────────────

class _BandDelegate extends SliverPersistentHeaderDelegate {
  _BandDelegate({
    required this.topPadding,
    required this.textScale,
    required this.areaName,
    required this.greeting,
    required this.initials,
    required this.unread,
    required this.onArea,
    required this.onBell,
    required this.onAvatar,
    required this.onSearch,
  });

  final double topPadding;
  final double textScale;
  final String areaName;
  final String greeting;
  final String initials;
  final int unread;
  final VoidCallback onArea;
  final VoidCallback? onBell;
  final VoidCallback? onAvatar;
  final VoidCallback onSearch;

  static const double _search = 52;
  double get _greetH => 30 * math.max(1, textScale);

  @override
  double get maxExtent =>
      topPadding + 10 + 48 + 14 + _greetH + 18 + _search + 14;

  @override
  double get minExtent => topPadding + 8 + _search + 8;

  @override
  bool shouldRebuild(_BandDelegate old) =>
      old.topPadding != topPadding ||
      old.textScale != textScale ||
      old.areaName != areaName ||
      old.greeting != greeting ||
      old.initials != initials ||
      old.unread != unread;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final double range = maxExtent - minExtent;
    final double t = (shrinkOffset / range).clamp(0.0, 1.0);
    final double height = maxExtent - shrinkOffset.clamp(0.0, range);
    // Violet runs to the middle of the search field, so it sits half on.
    final double violetBottom = height - 14 * (1 - t) - _search / 2;
    final double fade = (1 - t * 1.8).clamp(0.0, 1.0);
    final double dock = Curves.easeOut.transform(
      ((t - 0.55) / 0.45).clamp(0.0, 1.0),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        // Light icons on violet, dark once the white strip docks.
        statusBarIconBrightness: dock > 0.5
            ? Brightness.dark
            : Brightness.light,
        statusBarBrightness: dock > 0.5 ? Brightness.light : Brightness.dark,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          // White glass strip once docked.
          Positioned.fill(
            child: Opacity(
              opacity: dock,
              child: const GlassSurface(
                borderRadius: BorderRadius.zero,
                shadow: false,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: SizedBox.expand(),
                ),
              ),
            ),
          ),
          // The band.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: math.max(0, violetBottom),
            child: Opacity(
              opacity: 1 - dock,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(28),
                  ),
                ),
              ),
            ),
          ),
          // Location, bell, avatar, greeting: they fold up and fade.
          Positioned(
            left: 20,
            right: 20,
            top: topPadding + 10 - shrinkOffset * 0.6,
            child: IgnorePointer(
              ignoring: fade < 0.3,
              child: Opacity(
                opacity: fade,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        _LocationPill(areaName: areaName, onTap: onArea),
                        const Spacer(),
                        _BellButton(unread: unread, onTap: onBell),
                        const SizedBox(width: 10),
                        _Avatar(initials: initials, onTap: onAvatar),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: _greetH,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          greeting,
                          maxLines: 1,
                          style: AppTypography.sectionTitle.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Search: on the band's edge, then docked.
          Positioned(
            left: 20,
            right: 20,
            bottom: 14 * (1 - t) + 8 * t,
            height: _search,
            child: _SearchField(docked: dock, onTap: onSearch),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.docked, required this.onTap});

  final double docked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Search services, places or areas',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: Color.lerp(Colors.white, const Color(0xFFEFEFF2), docked),
            borderRadius: BorderRadius.circular(26),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(
                  0xFF1E0A3C,
                ).withValues(alpha: 0.09 * (1 - docked)),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: <Widget>[
              const Icon(
                BotaIcons.magnifyingGlass,
                size: 22,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Search services, places or areas',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyLarge.copyWith(
                    color: AppColors.textSecondary,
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

/// Translucent white on violet: the band's "glass".
const Color _onBand = Color(0x33FFFFFF);
const Color _onBandEdge = Color(0x40FFFFFF);

class _LocationPill extends StatelessWidget {
  const _LocationPill({required this.areaName, required this.onTap});

  final String areaName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Your location, $areaName. Change',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
          decoration: BoxDecoration(
            color: _onBand,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _onBandEdge),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(BotaIcons.mapPinFill, size: 20, color: Colors.white),
              const SizedBox(width: 8),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Your location',
                    style: AppTypography.labelSmall.copyWith(
                      fontSize: 11,
                      height: 1.2,
                      color: const Color(0xCCFFFFFF),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          areaName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleSmall.copyWith(
                            fontSize: 16,
                            height: 1.25,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Icon(
                        BotaIcons.caretDown,
                        size: 14,
                        color: Colors.white,
                      ),
                    ],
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

class _BellButton extends StatelessWidget {
  const _BellButton({required this.unread, this.onTap});

  final int unread;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: unread > 0 ? 'Notifications, $unread unread' : 'Notifications',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: _onBand,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _onBandEdge),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              const Icon(BotaIcons.bell, size: 22, color: Colors.white),
              if (unread > 0)
                Positioned(
                  right: 11,
                  top: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.primary, width: 1.5),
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

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials, this.onTap});

  final String initials;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Your account',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFE9DCFB),
            shape: BoxShape.circle,
            border: Border.all(color: _onBandEdge, width: 2),
          ),
          child: initials.isEmpty
              ? const Icon(
                  BotaIcons.userFill,
                  size: 22,
                  color: AppColors.primaryHover,
                )
              : Text(
                  initials,
                  style: AppTypography.titleSmall.copyWith(
                    fontSize: 16,
                    color: AppColors.primaryHover,
                  ),
                ),
        ),
      ),
    );
  }
}

// ── Sections ──────────────────────────────────────────────────────────────

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.action});

  final String title;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 30, 12, 14),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: AppTypography.titleMedium.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (action != null)
              TextButton(
                onPressed: action,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text('View all'),
                    SizedBox(width: 2),
                    Icon(BotaIcons.caretRight, size: 14),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BookAgainRow extends StatelessWidget {
  const _BookAgainRow({required this.items, required this.onTap});

  final List<CustomerBookingModel> items;
  final ValueChanged<CustomerBookingModel> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.4),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final CustomerBookingModel b = items[i];
          final String place = b.provider.name.split(' ').first;
          return Semantics(
            button: true,
            label: 'Book again: ${b.provider.name}, ${b.service.name}',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => onTap(b),
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 0, 18, 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: const Color(0xFFE4E4E8)),
                ),
                child: Row(
                  children: <Widget>[
                    BotaGlassIcon(
                      glassKindFor(b.provider.category.titleEn),
                      size: 38,
                      lite: true,
                    ),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '$place · ${b.service.name}',
                          style: AppTypography.labelLarge,
                        ),
                        Text('Book again', style: AppTypography.labelMedium),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _NextBookingCard extends StatelessWidget {
  const _NextBookingCard({required this.booking, required this.at, this.onTap});

  final CustomerBookingModel booking;
  final DateTime at;
  final VoidCallback? onTap;

  static const List<String> _days = <String>[
    'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN', //
  ];

  String get _when {
    final DateTime now = DateTime.now();
    final int days = DateTime(
      at.year,
      at.month,
      at.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
    final String time =
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    final String rel = switch (days) {
      0 => 'today',
      1 => 'tomorrow',
      _ => 'in $days days',
    };
    return '$time · $rel';
  }

  (IconData, String, Color) get _status => switch (booking.status) {
    BookingStatus.awaitingPayment => (
      BotaIcons.clock,
      'Pay the deposit to keep it',
      AppColors.primaryHover,
    ),
    BookingStatus.pending => (
      BotaIcons.clock,
      'Waiting for the business',
      AppColors.textSecondary,
    ),
    _ => (BotaIcons.checkCircleFill, 'Confirmed', AppColors.primaryHover),
  };

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String label, Color color) = _status;
    return Semantics(
      button: true,
      label:
          'Your next booking: ${booking.provider.name}, ${booking.service.name}, '
          '$_when. $label.',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 52,
                height: 58,
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      _days[at.weekday - 1],
                      style: AppTypography.labelMedium.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryHover,
                      ),
                    ),
                    Text(
                      '${at.day}',
                      style: AppTypography.sectionTitle.copyWith(height: 1.1),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      booking.provider.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleSmall.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${booking.service.name} · $_when',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Icon(icon, size: 15, color: color),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.labelMedium.copyWith(
                              fontSize: 13,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(
                BotaIcons.caretRight,
                size: 18,
                color: AppColors.textPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.onTap,
    required this.onMore,
  });

  final List<CategoryModel> categories;
  final ValueChanged<CategoryModel> onTap;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final Locale locale = Localizations.localeOf(context);
    // Seven kinds and More, in two rows of four (the prototype's grid).
    final List<CategoryModel> shown = categories.take(7).toList();
    final List<Widget> cells = <Widget>[
      for (final CategoryModel c in shown)
        _CategoryCell(
          kind: glassKindFor(c.titleEn),
          label: c.titleFor(locale),
          onTap: () => onTap(c),
        ),
      _CategoryCell(kind: GlassKind.all, label: 'More', onTap: onMore),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final double w = box.maxWidth / 4;
        return Wrap(
          runSpacing: 12,
          children: <Widget>[
            for (final Widget c in cells) SizedBox(width: w, child: c),
          ],
        );
      },
    );
  }
}

class _CategoryCell extends StatefulWidget {
  const _CategoryCell({
    required this.kind,
    required this.label,
    required this.onTap,
  });

  final GlassKind kind;
  final String label;
  final VoidCallback onTap;

  @override
  State<_CategoryCell> createState() => _CategoryCellState();
}

class _CategoryCellState extends State<_CategoryCell> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: <Widget>[
              AnimatedScale(
                scale: _down && !reduce ? 0.9 : 1,
                duration: const Duration(milliseconds: 160),
                curve: AppMotion.std,
                child: BotaGlassIcon(widget.kind, size: 64),
              ),
              const SizedBox(height: 4),
              // Long names ("Photography") shrink a little instead of
              // being cut off.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.label,
                  maxLines: 1,
                  style: AppTypography.bodySmall.copyWith(
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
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

class _CategorySkeleton extends StatelessWidget {
  const _CategorySkeleton();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => Wrap(
        runSpacing: 22,
        children: <Widget>[
          for (int i = 0; i < 8; i++)
            SizedBox(
              width: box.maxWidth / 4,
              child: Center(
                child: ShimmerSkeleton(width: 64, height: 54, radius: 18),
              ),
            ),
        ],
      ),
    );
  }
}

class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton({this.width, required this.height});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ShimmerSkeleton(width: width, height: height, radius: 18),
          const SizedBox(height: 12),
          ShimmerSkeleton.line(width: 150, height: 14),
          const SizedBox(height: 8),
          ShimmerSkeleton.line(width: 110, height: 12),
        ],
      ),
    );
  }
}

class _ErrorBlock extends StatelessWidget {
  const _ErrorBlock({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 56, 32, 0),
      child: Column(
        children: <Widget>[
          const Icon(
            BotaIcons.warningCircle,
            size: 40,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 14),
          Text(
            "We can't reach BOTA right now",
            textAlign: TextAlign.center,
            style: AppTypography.titleSmall,
          ),
          const SizedBox(height: 6),
          Text(
            'Check your connection, then try again.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}

class _EmptyArea extends StatelessWidget {
  const _EmptyArea({required this.areaName, required this.onChangeArea});

  final String areaName;
  final VoidCallback onChangeArea;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 36, 32, 0),
      child: Column(
        children: <Widget>[
          const BotaGlassIcon(GlassKind.all, size: 72),
          const SizedBox(height: 14),
          Text(
            'No businesses in $areaName yet',
            textAlign: TextAlign.center,
            style: AppTypography.titleSmall,
          ),
          const SizedBox(height: 6),
          Text(
            'New places join every week. Try another area for now.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton(
            onPressed: onChangeArea,
            child: const Text('Change area'),
          ),
        ],
      ),
    );
  }
}
