import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/glass_icon.dart';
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

  /// The category chosen in the strip; null is "All".
  String? _categoryId;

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
          categoryId: _categoryId,
          location: _area.queryValue,
          limit: 5,
        ),
        CustomerApi.instance.listProviders(
          sort: 'popular',
          categoryId: _categoryId,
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

  void _selectCategory(String? id) {
    if (id == _categoryId) return;
    HapticFeedback.selectionClick();
    setState(() {
      _categoryId = id;
      _state = HomeState.loading;
    });
    _load();
  }

  String? get _categoryName {
    for (final CategoryModel c in _categories) {
      if (c.id == _categoryId) return c.titleEn;
    }
    return null;
  }

  String get _areaLabel =>
      _area.id == DeliveryArea.all.id ? 'Addis Ababa' : _area.name;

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

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        backgroundColor: AppColors.surface,
        edgeOffset: mq.padding.top + 160,
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            SliverPersistentHeader(
              pinned: true,
              delegate: _SearchHeaderDelegate(
                topPadding: mq.padding.top,
                textScale: mq.textScaler.scale(1),
                areaName: _areaLabel,
                unread: widget.unreadNotifications,
                categories: _categories,
                selectedId: _categoryId,
                onSelect: _selectCategory,
                onBell: widget.onOpenNotifications,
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
      if (loading || _popular.isNotEmpty) ...<Widget>[
        _Heading(
          _categoryId == null
              ? 'Popular in $_areaLabel'
              : '${_categoryName ?? 'Popular'} in $_areaLabel',
          onTitleTap: _pickArea,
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
        const _Heading('Top rated'),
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

// ── The header: a floating search pill and the category strip (Airbnb) ───

class _SearchHeaderDelegate extends SliverPersistentHeaderDelegate {
  _SearchHeaderDelegate({
    required this.topPadding,
    required this.textScale,
    required this.areaName,
    required this.unread,
    required this.categories,
    required this.selectedId,
    required this.onSelect,
    required this.onBell,
    required this.onSearch,
  });

  final double topPadding;
  final double textScale;
  final String areaName;
  final int unread;
  final List<CategoryModel> categories;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final VoidCallback? onBell;
  final VoidCallback onSearch;

  double get _ts => math.max(1, math.min(textScale, 1.3));
  double get _pill => 62 * _ts;
  double get _strip => 40 + 4 + 18 * _ts + 12;

  @override
  double get maxExtent => topPadding + 8 + _pill + 14 + _strip + 1;

  @override
  double get minExtent => maxExtent;

  @override
  bool shouldRebuild(_SearchHeaderDelegate old) =>
      old.topPadding != topPadding ||
      old.textScale != textScale ||
      old.areaName != areaName ||
      old.unread != unread ||
      old.categories != categories ||
      old.selectedId != selectedId;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final bool lifted = shrinkOffset > 0 || overlaps;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0x00000000),
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(
            bottom: BorderSide(
              color: lifted ? const Color(0x00000000) : AppColors.border,
            ),
          ),
          boxShadow: lifted
              ? const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 12,
                    offset: Offset(0, 2),
                  ),
                ]
              : const <BoxShadow>[],
        ),
        padding: EdgeInsets.only(top: topPadding + 8),
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SizedBox(
                height: _pill,
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: _SearchPill(areaName: areaName, onTap: onSearch),
                    ),
                    const SizedBox(width: 10),
                    _BellButton(unread: unread, onTap: onBell),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: _strip,
              child: _CategoryStrip(
                categories: categories,
                selectedId: selectedId,
                onSelect: onSelect,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Airbnb's search pill: one floating field with what, where and when.
class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.areaName, required this.onTap});

  final String areaName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Search. Any service in $areaName, any time',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: const Color(0x0A000000)),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 12,
                offset: Offset(0, 3),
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
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'What do you need?',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelLarge.copyWith(fontSize: 15),
                    ),
                    Text(
                      'Any service · $areaName · Any time',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sideways strip of glass categories; the chosen one is ink with an
/// underline, the rest are quieter (Airbnb's category bar).
class _CategoryStrip extends StatelessWidget {
  const _CategoryStrip({
    required this.categories,
    required this.selectedId,
    required this.onSelect,
  });

  final List<CategoryModel> categories;
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final Locale locale = Localizations.localeOf(context);
    final List<(String?, String, GlassKind)> items =
        <(String?, String, GlassKind)>[
          (null, 'All', GlassKind.all),
          for (final CategoryModel c in categories)
            (c.id, c.titleFor(locale), glassKindFor(c.titleEn)),
        ];
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(width: 4),
      itemBuilder: (context, i) {
        final (String? id, String label, GlassKind kind) = items[i];
        final bool on = id == selectedId;
        return Semantics(
          button: true,
          selected: on,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelect(id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                children: <Widget>[
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: on ? 1 : 0.72,
                    child: BotaGlassIcon(kind, size: 40),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    maxLines: 1,
                    style: AppTypography.labelMedium.copyWith(
                      color: on
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: AppMotion.std,
                    height: 2,
                    width: on ? 28 : 0,
                    color: AppColors.textPrimary,
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: const Color(0xB3FFFFFF),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFE4E4E8)),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              const Icon(
                BotaIcons.bell,
                size: 22,
                color: AppColors.textPrimary,
              ),
              if (unread > 0)
                Positioned(
                  right: 12,
                  top: 11,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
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

// ── Sections ──────────────────────────────────────────────────────────────

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.action, this.onTitleTap});

  final String title;
  final VoidCallback? action;

  /// Makes the title a button with a caret (e.g. "Popular in Bole ⌄").
  final VoidCallback? onTitleTap;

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
                button: onTitleTap != null,
                child: GestureDetector(
                  onTap: onTitleTap,
                  child: Row(
                    children: <Widget>[
                      // Shrinks to fit rather than cutting the area name
                      // off when the phone uses a large font.
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            title,
                            maxLines: 1,
                            style: AppTypography.titleMedium.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (onTitleTap != null) ...<Widget>[
                        const SizedBox(width: 6),
                        const Icon(
                          BotaIcons.caretDown,
                          size: 16,
                          color: AppColors.textPrimary,
                        ),
                      ],
                    ],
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
