import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import '../widgets/growth_strip.dart' show untilLabel;
import '../widgets/pen_refresh.dart';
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
    this.onListBusiness,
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

  /// "List your business" on Home, for guests and customers (null for
  /// someone who already has a business).
  final VoidCallback? onListBusiness;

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
  List<ProviderOffer> _offers = const <ProviderOffer>[];
  List<CategoryModel> _categories = const <CategoryModel>[];
  List<CustomerBookingModel> _bookings = const <CustomerBookingModel>[];
  Set<String> _saved = const <String>{};

  /// The "Have a business?" card, until it's closed (remembered).
  bool _bizCard = false;
  static const String _bizCardKey = 'home.listBusinessClosed';

  Future<void> _closeBizCard() async {
    setState(() => _bizCard = false);
    final SharedPreferences p = await SharedPreferences.getInstance();
    await p.setBool(_bizCardKey, true);
  }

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
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _area = area;
    _saved = saved;
    _bizCard = !(prefs.getBool(_bizCardKey) ?? false);
    await Future.wait<void>(<Future<void>>[_load(), _loadBookings()]);
  }

  /// Offers are a bonus: if they can't load, Home shows without them.
  Future<void> _loadOffers() async {
    try {
      final List<ProviderOffer> offers = await CustomerApi.instance
          .listOffers();
      if (mounted) setState(() => _offers = offers);
    } on ApiException {
      // Leave the rail out.
    }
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
      _loadOffers();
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

  /// Opens the business behind an offer (the page loads its own details).
  void _openOffer(ProviderOffer o) {
    final String? id = o.businessId;
    if (id == null) return;
    final ServiceProviderModel known =
        <ServiceProviderModel>[..._popular, ..._topRated].firstWhere(
          (p) => p.id == id,
          orElse: () => ServiceProviderModel(
            id: id,
            name: o.businessName ?? '',
            imageUrl: null,
            isVerified: false,
            rating: 0,
            reviewCount: 0,
            location: '',
            startingPriceETB: 0,
            category: const CategoryModel(
              id: 'other',
              titleEn: 'Business',
              titleAm: '',
              icon: BotaIcons.storefrontFill,
            ),
          ),
        );
    _open(known);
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
      body: PenRefresh(
        topOffset: mq.padding.top + 68,
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            SliverPersistentHeader(
              pinned: true,
              delegate: _HeaderDelegate(
                topPadding: mq.padding.top,
                textScale: mq.textScaler.scale(1),
                areaName: _area.id == DeliveryArea.all.id
                    ? 'Addis Ababa'
                    : _area.name,
                hello: first.isEmpty ? 'Selam' : 'Selam, $first',
                unread: widget.unreadNotifications,
                onArea: _pickArea,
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
      if (!loading && _offers.isNotEmpty) ...<Widget>[
        const _Heading('Offers'),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 104 * MediaQuery.textScalerOf(context).scale(1),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: _offers.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => _OfferCard(
                offer: _offers[i],
                onTap: () => _openOffer(_offers[i]),
              ),
            ),
          ),
        ),
      ],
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
      if (!loading && _bizCard && widget.onListBusiness != null)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
            child: ListBusinessCard(
              onTap: widget.onListBusiness!,
              onClose: _closeBizCard,
            ),
          ),
        ),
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

/// "Have a business?" on Home, so owners find the business sign-up without
/// hunting in the You tab (as Booking.com keeps "List your property" and
/// Airbnb "Airbnb your home" in view). Closed with its ×, and remembered.
class ListBusinessCard extends StatelessWidget {
  const ListBusinessCard({
    super.key,
    required this.onTap,
    required this.onClose,
  });

  final VoidCallback onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Material(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 8, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  BotaIcons.storefrontFill,
                  color: AppColors.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Have a business?',
                      style: AppTypography.titleMedium.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'List it free. Customers find you, book a time and '
                      'pay a deposit to hold it.',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.textPrimary,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'List your business',
                        style: AppTypography.labelLarge.copyWith(
                          color: AppColors.onPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onClose,
                tooltip: 'Close',
                icon: const Icon(
                  BotaIcons.x,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

DateTime _at(CustomerBookingModel b) =>
    DateTime(b.date.year, b.date.month, b.date.day, b.slot.hour, b.slot.minute);

// ── The header: a soft violet panel, folds into a docked search ───────────

/// Two faint concentric rings in the panel's top-right corner.
class _RingsPainter extends CustomPainter {
  const _RingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width - 6, 30);
    final Paint p = Paint()
      ..style = PaintingStyle.stroke
      ..color = AppColors.primary.withValues(alpha: 0.10);
    canvas
      ..drawCircle(c, 44, p..strokeWidth = 16)
      ..drawCircle(c, 82, p..strokeWidth = 9)
      ..drawCircle(c, 112, p..strokeWidth = 4);
  }

  @override
  bool shouldRepaint(_RingsPainter old) => false;
}

class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  _HeaderDelegate({
    required this.topPadding,
    required this.textScale,
    required this.areaName,
    required this.hello,
    required this.unread,
    required this.onArea,
    required this.onBell,
    required this.onSearch,
  });

  final double topPadding;
  final double textScale;
  final String areaName;
  final String hello;
  final int unread;
  final VoidCallback onArea;
  final VoidCallback? onBell;
  final VoidCallback onSearch;

  static const double _search = 52;
  double get _ts => math.max(1, math.min(textScale, 1.3));
  double get _textH => (22 + 6 + 72) * _ts;

  @override
  double get maxExtent => topPadding + 8 + 48 + 22 + _textH + 20 + _search + 14;

  @override
  double get minExtent => topPadding + 8 + _search + 8;

  @override
  bool shouldRebuild(_HeaderDelegate old) =>
      old.topPadding != topPadding ||
      old.textScale != textScale ||
      old.areaName != areaName ||
      old.hello != hello ||
      old.unread != unread;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final double range = maxExtent - minExtent;
    final double t = (shrinkOffset / range).clamp(0.0, 1.0);
    final double fade = (1 - t * 1.8).clamp(0.0, 1.0);
    final double dock = Curves.easeOut.transform(
      ((t - 0.55) / 0.45).clamp(0.0, 1.0),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Color(0x00000000),
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          // A light violet panel with big rounded bottom corners. It ends
          // halfway down the search, so the search sits on its edge. Two
          // faint rings in the corner give it some depth.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: _search / 2 + 14,
            child: Opacity(
              opacity: 1 - dock,
              child: const ClipRRect(
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(36),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color(0xFFEDE1FC), Color(0xFFF6F1FD)],
                    ),
                  ),
                  child: CustomPaint(painter: _RingsPainter()),
                ),
              ),
            ),
          ),
          // White glass strip once the search docks.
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
          // Location, bell and greeting fold up and fade.
          Positioned(
            left: 20,
            right: 20,
            top: topPadding + 8 - shrinkOffset * 0.6,
            child: IgnorePointer(
              ignoring: fade < 0.3,
              child: Opacity(
                opacity: fade,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        _LocationButton(areaName: areaName, onTap: onArea),
                        const Spacer(),
                        _BellButton(unread: unread, onTap: onBell),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      hello,
                      maxLines: 1,
                      style: AppTypography.bodyLarge.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          const TextSpan(text: 'What can we '),
                          TextSpan(
                            text: 'book',
                            style: AppTypography.screenTitle.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                          const TextSpan(text: '\nfor you today?'),
                        ],
                      ),
                      maxLines: 2,
                      style: AppTypography.screenTitle,
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Search: under the greeting, then docked at the top.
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
            border: Border.all(
              color: Color.lerp(
                const Color(0xFFE4E4E8),
                const Color(0x00E4E4E8),
                docked,
              )!,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(
                  0xFF1E0A3C,
                ).withValues(alpha: 0.06 * (1 - docked)),
                blurRadius: 18,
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

class _LocationButton extends StatelessWidget {
  const _LocationButton({required this.areaName, required this.onTap});

  final String areaName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Your location, $areaName. Change',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                BotaIcons.mapPinFill,
                size: 24,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Your location',
                    style: AppTypography.labelSmall.copyWith(height: 1.2),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Text(
                          areaName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleSmall.copyWith(
                            height: 1.25,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        BotaIcons.caretDown,
                        size: 14,
                        color: AppColors.textPrimary,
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

/// An offer on Home: the deal, the business and until when.
class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.onTap});

  final ProviderOffer offer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.textPrimary),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          width: 236,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    BotaIcons.sparkleFill,
                    size: 16,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      offer.businessName ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                offer.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyLarge.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                untilLabel(offer.endsAt),
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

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
          runSpacing: 4,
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
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            children: <Widget>[
              AnimatedScale(
                scale: _down && !reduce ? 0.9 : 1,
                duration: const Duration(milliseconds: 160),
                curve: AppMotion.std,
                child: BotaGlassIcon(widget.kind, size: 50),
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
                child: ShimmerSkeleton(width: 50, height: 44, radius: 14),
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
