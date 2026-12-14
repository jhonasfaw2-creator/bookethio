import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../services/api_client.dart';
import '../models/availability_models.dart';
import '../models/auth_models.dart';
import '../models/booking_models.dart';
import '../models/customer_model.dart';
import '../models/review_model.dart';
import '../services/account_deletion.dart';
import '../services/auth_service.dart';
import '../services/photo_picker.dart';
import '../models/service_model.dart';
import '../models/service_provider_model.dart';
import '../widgets/settings_parts.dart';
import '../widgets/app_page_route.dart';
import '../services/customer_api.dart';
import '../services/notification_api.dart';
import 'booking_confirmation_screen.dart';
import 'home_screen.dart';
import 'provider_onboarding_screen.dart';
import 'provider_profile_screen.dart';
import '../widgets/edit_name_dialog.dart';
import 'notifications_screen.dart';
import 'tab_screens.dart';
import 'side_switch.dart';
import '../services/side_preference.dart';
import 'time_sheet.dart';
import 'share_link_screen.dart';
import '../services/sign_in.dart';
import '../widgets/sign_in_prompt.dart';
import '../widgets/push_aware.dart';
import '../widgets/load_then_show.dart';
import '../widgets/bota_tab_bar.dart';
import '../design_system/bota_icons.dart';

/// Hosts the four customer tabs (§13): Home · Search · Bookings · You.
///
/// IndexedStack keeps each tab's scroll position and state alive across
/// switches — cheap and predictable on low-end devices.
class RootShell extends StatefulWidget {
  const RootShell({super.key, this.onLocaleChanged});

  /// Forwards the profile screen's language choice up to [EthioBookingApp].
  final ValueChanged<Locale>? onLocaleChanged;

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with PushAware<RootShell> {
  int _index = 0;

  /// Slot id picked on a profile's Availability section, carried into the
  /// booking screen on Book.
  String? _pendingSlotId;
  String? _searchCategoryId;
  int _favoritesRevision = 0;
  int _bookingsRevision = 0;
  int _unreadNotifications = 0;
  int _upcomingBookings = 0;
  StreamSubscription<Uri>? _links;

  @override
  void initState() {
    super.initState();
    _refreshAccountBadges();
    _listenForShareLinks();
  }

  @override
  void dispose() {
    _links?.cancel();
    super.dispose();
  }

  /// A business's share link (decision 29) opens its page here, whether the
  /// app was closed (the first link) or already open (later links).
  void _listenForShareLinks() {
    try {
      _links = AppLinks().uriLinkStream.listen(
        _openShareLink,
        onError: (Object _) {},
      );
    } on Object {
      // No link support on this platform: nothing to listen to.
    }
  }

  Future<void> _openShareLink(Uri uri) async {
    final String? slug = slugFromLink(uri);
    // Each link arrives once (app_links), so the same link opens again when tapped again.
    if (slug == null) return;
    try {
      final provider = await CustomerApi.instance.getProviderBySlug(slug);
      if (!mounted) return;
      _pushProviderProfile(context, provider);
    } on ApiException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("We couldn't find that business.")),
      );
    }
  }

  @override
  void onPushReceived(PushNote note) {
    setState(() => _bookingsRevision++);
    _refreshAccountBadges();
  }

  @override
  void onPushOpened(PushNote note) => _openNotifications();

  /// Badges that need an account; a guest has none to load.
  void _refreshAccountBadges() {
    _refreshUnreadNotifications();
    _refreshUpcomingBookings();
  }

  /// Signs a guest in where they are, then shows their account everywhere.
  Future<bool> _signIn({String? reason}) async {
    final bool ok = await requireSignIn(context, reason: reason);
    if (ok && mounted) {
      setState(() => _bookingsRevision++);
      _refreshAccountBadges();
    }
    return ok;
  }

  /// Feeds the "Booking history" badge. A failed load just hides the badge.
  Future<void> _refreshUpcomingBookings() async {
    if (!isSignedIn) return;
    try {
      final list = await CustomerApi.instance.listMyBookings();
      if (mounted) setState(() => _upcomingBookings = upcomingCount(list));
    } on ApiException {
      // The Bookings tab shows its own error; the badge stays as it was.
    }
  }

  Future<void> _refreshUnreadNotifications() async {
    if (!isSignedIn) return;
    try {
      final result = await NotificationApi.instance.listMine();
      if (mounted) setState(() => _unreadNotifications = result.unreadCount);
    } on ApiException {
      // The home screen remains usable if notifications are temporarily down.
    }
  }

  Future<void> _openNotifications() async {
    if (!await _signIn(reason: 'Sign in to see your notifications')) return;
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push(AppPageRoute<void>(builder: (_) => const NotificationsScreen()));
    await _refreshUnreadNotifications();
  }

  Future<void> _openNotificationSettings() async {
    await Navigator.of(context).push(
      AppPageRoute<void>(builder: (_) => const NotificationSettingsScreen()),
    );
    await _refreshUnreadNotifications();
  }

  /// The business, its services, the open times of its first service, and
  /// its reviews. Open times and reviews are a bonus: if they fail to load
  /// the page still shows.
  Future<
    (
      ServiceProviderModel,
      List<ServiceModel>,
      ProviderAvailabilityModel?,
      List<ReviewModel>,
    )
  >
  _loadProfile(String providerId) async {
    final (detail, services) = await CustomerApi.instance.getProviderCatalog(
      providerId,
    );
    ProviderAvailabilityModel? availability;
    if (services.isNotEmpty) {
      try {
        availability = await CustomerApi.instance.getProviderAvailability(
          providerId: providerId,
          serviceId: services.first.id,
        );
      } on ApiException {
        availability = null;
      }
    }
    List<ReviewModel> reviews = const <ReviewModel>[];
    try {
      reviews = await CustomerApi.instance.listProviderReviews(providerId);
    } on ApiException {
      // The page still shows without them.
    }
    return (detail, services, availability, reviews);
  }

  void _pushProviderProfile(
    BuildContext context,
    ServiceProviderModel provider,
  ) {
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (BuildContext context) => LoadThenShow(
          load: () => _loadProfile(provider.id),
          failure: 'Could not load this business.',
          builder:
              (
                BuildContext context,
                (
                  ServiceProviderModel,
                  List<ServiceModel>,
                  ProviderAvailabilityModel?,
                  List<ReviewModel>,
                )
                data,
              ) {
                final (detail, services, availability, reviews) = data;
                return ProviderProfileScreen(
                  provider: detail,
                  services: services,
                  availability: availability,
                  reviews: reviews,
                  state: services.isEmpty
                      ? ProfileLoadState.empty
                      : ProfileLoadState.loaded,
                  onFavoriteChanged: (_) =>
                      setState(() => _favoritesRevision++),
                  onSlotSelected: (TimeSlotModel slot) =>
                      setState(() => _pendingSlotId = slot.id),
                  onBook: (ServiceModel service) {
                    _openTimeSheet(context, detail, services, service);
                  },
                );
              },
        ),
      ),
    );
  }

  /// "Choose a time" rises over the business page. The account is asked
  /// for only after a time is chosen: the one moment it's needed (Baymard:
  /// forced sign-up loses people).
  Future<void> _openTimeSheet(
    BuildContext context,
    ServiceProviderModel provider,
    List<ServiceModel> services,
    ServiceModel service,
  ) async {
    final String? slotId = _pendingSlotId;
    _pendingSlotId = null;
    final BookingDraftModel? draft = await showTimeSheet(
      context,
      provider: provider,
      services: services,
      service: service,
      initialSlotId: slotId,
    );
    if (draft == null || !context.mounted) return;
    if (!await _signIn(reason: 'Sign in to book')) return;
    if (!context.mounted) return;
    await _pushConfirmation(context, draft);
  }

  Future<void> _pushConfirmation(
    BuildContext context,
    BookingDraftModel draft,
  ) async {
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (BuildContext context) => BookingConfirmationScreen(
          draft: draft,
          customerName: AuthService.instance.session?.displayName?.trim() ?? '',
          customerPhone: AuthService.instance.session?.phoneNumber ?? '',
          onConfirm: (draft) async {
            final booking = await CustomerApi.instance.createBooking(
              providerId: draft.provider.id,
              serviceId: draft.service.id,
              scheduledAt: DateTime.parse(draft.slot.id),
              partySize: draft.partySize,
              homeAddress: draft.homeAddress,
              homeLat: draft.homeLat,
              homeLng: draft.homeLng,
            );
            setState(() => _bookingsRevision++);
            _refreshUpcomingBookings();
            return booking;
          },
          onViewBooking: () {
            Navigator.of(
              context,
            ).popUntil((Route<dynamic> route) => route.isFirst);
            setState(() => _index = 2);
          },
          onBackToHome: () {
            Navigator.of(
              context,
            ).popUntil((Route<dynamic> route) => route.isFirst);
            setState(() => _index = 0);
          },
        ),
      ),
    );
  }

  Future<void> _handleLogout() async {
    final navigator = Navigator.of(context);
    await AuthService.instance.logout();
    navigator.pushAndRemoveUntil(
      AppPageRoute<void>(builder: (_) => const RootShell()),
      (_) => false,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _changePhoto() async {
    final photo = await pickPhoto(context);
    if (photo == null || !mounted) return;
    try {
      await AuthService.instance.setPhoto(photo.bytes, photo.filename);
      if (mounted) setState(() {});
      _showMessage('Profile photo updated.');
    } on ApiException catch (error) {
      _showMessage(error.message);
    }
  }

  Future<void> _editProfile() async {
    final session = AuthService.instance.session;
    if (session == null) return;
    final String? name = await showEditNameSheet(
      context,
      initialName: session.displayName ?? '',
    );
    if (name == null || !mounted) return;
    try {
      await AuthService.instance.updateName(name);
      if (!mounted) return;
      setState(() {});
      _showMessage('Profile updated.');
    } on ApiException catch (e) {
      if (mounted) _showMessage(e.message);
    }
  }

  /// Same account, now also a business (Airbnb's "Switch to hosting").
  Future<void> _listBusiness() async {
    final bool? go = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('List your business?'),
        content: const Text(
          'Your account will also become a business account. You can still '
          'book with it, and switch back any time from the Business tab.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await AuthService.instance.becomeProvider();
      navigator.pushAndRemoveUntil(
        AppPageRoute<void>(builder: (_) => const ProviderOnboardingScreen()),
        (_) => false,
      );
    } on ApiException catch (e) {
      if (mounted) _showMessage(e.message);
    }
  }

  /// A provider goes to their business; a customer is offered to list one.
  Future<void> _openBusiness() async {
    if (!await _signIn(reason: 'Sign in to list your business')) return;
    if (!mounted) return;
    if (AuthService.instance.session?.accountType == AccountType.provider) {
      await switchSide(context, AppSide.business);
    } else {
      _listBusiness();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';
    final session = AuthService.instance.session;

    final MediaQueryData mq = MediaQuery.of(context);
    final String name = session?.displayName?.trim() ?? '';
    final List<String> parts = name
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final String initials = parts.isEmpty
        ? ''
        : (parts.first.characters.first +
                  (parts.length > 1 ? parts.last.characters.first : ''))
              .toUpperCase();
    // Tab bar slots: Home, Bookings, You. Search is the round button.
    const List<int> slotToIndex = <int>[0, 2, 3];

    return Scaffold(
      backgroundColor: AppColors.background,
      extendBody: true,
      body: Stack(
        children: <Widget>[
          // Lists clear the floating bar: scroll views add this bottom padding.
          MediaQuery(
            data: mq.copyWith(
              padding: mq.padding.copyWith(
                bottom: mq.padding.bottom + kBotaTabBarClearance,
              ),
            ),
            child: IndexedStack(
              index: _index,
              children: <Widget>[
                HomeScreen(
                  onOpenSearch: () => setState(() {
                    _searchCategoryId = null;
                    _index = 1;
                  }),
                  userName: session?.displayName?.trim() ?? '',
                  unreadNotifications: _unreadNotifications,
                  bookingsRevision: _bookingsRevision,
                  onOpenProfile: () => setState(() => _index = 3),
                  onOpenBookings: () => setState(() => _index = 2),
                  onListBusiness: session?.accountType == AccountType.provider
                      ? null
                      : _openBusiness,
                  onOpenNotifications: _openNotifications,
                  onBook: (provider) => _pushProviderProfile(context, provider),
                  onOpenProvider: (provider) =>
                      _pushProviderProfile(context, provider),
                  onCategorySelected: (category) => setState(() {
                    _searchCategoryId = category.id;
                    _index = 1;
                  }),
                ),
                SearchScreen(
                  key: ValueKey(_searchCategoryId),
                  initialCategoryId: _searchCategoryId,
                  onClose: () => setState(() => _index = 0),
                  onOpenProvider: (provider) =>
                      _pushProviderProfile(context, provider),
                ),
                if (session == null || session.isNewUser)
                  Scaffold(
                    backgroundColor: AppColors.surface,
                    body: SafeArea(
                      bottom: false,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
                        children: <Widget>[
                          SettingsTitle(isAmharic ? 'ቦታ ማስያዣ' : 'Bookings'),
                          const SizedBox(height: 20),
                          SignInPrompt(
                            compact: true,
                            title: 'Your bookings live here',
                            message:
                                'Sign in to see, move or cancel your '
                                'bookings. Just your phone number, no '
                                'password.',
                            onSignIn: _signIn,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  BookingsScreen(
                    key: ValueKey(_bookingsRevision),
                    onFindPlace: () => setState(() {
                      _searchCategoryId = null;
                      _index = 1;
                    }),
                  ),
                ProfileScreen(
                  key: ValueKey(_favoritesRevision),
                  customer: session == null || session.isNewUser
                      ? null
                      : CustomerModel.fromSession(session),
                  isProvider: session?.accountType == AccountType.provider,
                  onEditProfile: _editProfile,
                  onChangePhoto: _changePhoto,
                  upcomingBookingCount: _upcomingBookings,
                  onOpenProvider: (provider) =>
                      _pushProviderProfile(context, provider),
                  onOpenBookingHistory: () => setState(() => _index = 2),
                  onOpenNotificationSettings: _openNotificationSettings,
                  onOpenBusinessDashboard: _openBusiness,
                  onLocaleChanged: widget.onLocaleChanged,
                  onLogout: _handleLogout,
                  onSignIn: _signIn,
                  onDeleteAccount: () => confirmAndDeleteAccount(
                    context,
                    ownsBusiness: session?.accountType == AccountType.provider,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: mq.padding.bottom + 10,
            child: BotaTabBar(
              tabs: <BotaTab>[
                BotaTab(
                  label: isAmharic ? 'ዋና' : 'Home',
                  icon: BotaIcons.house,
                ),
                BotaTab(
                  label: isAmharic ? 'ቦታ ማስያዣ' : 'Bookings',
                  icon: BotaIcons.calendarCheck,
                ),
                BotaTab(label: isAmharic ? 'እርስዎ' : 'You', initials: initials),
              ],
              selected: slotToIndex.contains(_index)
                  ? slotToIndex.indexOf(_index)
                  : 0,
              searchSelected: _index == 1,
              onSelect: (int slot) {
                final int i = slotToIndex[slot];
                setState(() => _index = i);
                // Cancelling on the Bookings tab changes the badge on You.
                if (i == 3) _refreshUpcomingBookings();
              },
              onSearch: () => setState(() {
                _searchCategoryId = null;
                _index = 1;
              }),
            ),
          ),
        ],
      ),
    );
  }
}
