import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../services/api_client.dart';
import '../models/availability_models.dart';
import '../models/booking_models.dart';
import '../models/service_model.dart';
import '../models/service_provider_model.dart';
import '../widgets/app_page_route.dart';
import '../services/customer_api.dart';
import '../services/notification_api.dart';
import 'booking_confirmation_screen.dart';
import 'booking_screen.dart';
import 'home_screen.dart';
import 'launch_screen.dart';
import 'provider_profile_screen.dart';
import 'provider_root_shell.dart';
import 'notifications_screen.dart';
import 'tab_screens.dart';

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

class _RootShellState extends State<RootShell> {
  int _index = 0;

  /// Slot id picked on a profile's Availability section, carried into the
  /// booking screen on Book.
  String? _pendingSlotId;
  String? _searchCategoryId;
  int _favoritesRevision = 0;
  int _bookingsRevision = 0;
  int _unreadNotifications = 0;

  @override
  void initState() {
    super.initState();
    _refreshUnreadNotifications();
  }

  Future<void> _refreshUnreadNotifications() async {
    try {
      final result = await NotificationApi.instance.listMine();
      if (mounted) setState(() => _unreadNotifications = result.unreadCount);
    } on ApiException {
      // The home screen remains usable if notifications are temporarily down.
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context)
        .push(AppPageRoute<void>(builder: (_) => const NotificationsScreen()));
    await _refreshUnreadNotifications();
  }

  Future<void> _openNotificationSettings() async {
    await Navigator.of(context).push(
      AppPageRoute<void>(builder: (_) => const NotificationSettingsScreen()),
    );
    await _refreshUnreadNotifications();
  }

  void _pushProviderProfile(
    BuildContext context,
    ServiceProviderModel provider,
  ) {
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (BuildContext context) =>
            FutureBuilder<(ServiceProviderModel, List<ServiceModel>)>(
              future: CustomerApi.instance.getProviderCatalog(provider.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError || !snapshot.hasData) {
                  return Scaffold(
                    body: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Could not load this business.'),
                          TextButton(
                            onPressed: () => setState(() {}),
                            child: const Text('Retry'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Go back'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final (detail, services) = snapshot.data!;
                return ProviderProfileScreen(
                  provider: detail,
                  services: services,
                  state: services.isEmpty
                      ? ProfileLoadState.empty
                      : ProfileLoadState.loaded,
                  onFavoriteChanged: (_) =>
                      setState(() => _favoritesRevision++),
                  onSlotSelected: (TimeSlotModel slot) =>
                      setState(() => _pendingSlotId = slot.id),
                  onBook: (ServiceModel service) {
                    _pushBooking(context, provider, service);
                  },
                );
              },
            ),
      ),
    );
  }

  void _pushBooking(
    BuildContext context,
    ServiceProviderModel provider,
    ServiceModel service,
  ) {
    final String? slotId = _pendingSlotId;
    _pendingSlotId = null;
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (BuildContext context) => BookingScreen(
          service: service,
          provider: provider,
          initialSlotId: slotId,
          onContinue: (BookingDraftModel draft) =>
              _pushConfirmation(context, draft),
        ),
      ),
    );
  }

  Future<void> _pushConfirmation(
    BuildContext context,
    BookingDraftModel draft,
  ) async {
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (BuildContext context) => BookingConfirmationScreen(
          draft: draft,
          onConfirm: (draft) async {
            final booking = await CustomerApi.instance.createBooking(
              providerId: draft.provider.id,
              serviceId: draft.service.id,
              scheduledAt: DateTime.parse(draft.slot.id),
            );
            setState(() => _bookingsRevision++);
            return booking;
          },
          onViewBooking: () {
            Navigator.of(context)
                .popUntil((Route<dynamic> route) => route.isFirst);
            setState(() => _index = 2);
          },
          onBackToHome: () {
            Navigator.of(context)
                .popUntil((Route<dynamic> route) => route.isFirst);
            setState(() => _index = 0);
          },
        ),
      ),
    );
  }

  void _handleLogout() {
    Navigator.of(context).pushAndRemoveUntil(
      AppPageRoute<void>(builder: (_) => const LaunchScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: _index,
        children: <Widget>[
          HomeScreen(
            onOpenSearch: () => setState(() {
              _searchCategoryId = null;
              _index = 1;
            }),
            unreadNotifications: _unreadNotifications,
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
            onOpenProvider: (provider) =>
                _pushProviderProfile(context, provider),
          ),
          BookingsScreen(key: ValueKey(_bookingsRevision)),
          ProfileScreen(
            key: ValueKey(_favoritesRevision),
            upcomingBookingCount: 2,
            onOpenProvider: (provider) =>
                _pushProviderProfile(context, provider),
            onOpenBookingHistory: () => setState(() => _index = 2),
            onOpenNotificationSettings: _openNotificationSettings,
            onOpenBusinessDashboard: () => Navigator.of(context).push(
              AppPageRoute<void>(
                builder: (BuildContext context) => const ProviderRootShell(),
              ),
            ),
            onLocaleChanged: widget.onLocaleChanged,
            onLogout: _handleLogout,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int i) => setState(() => _index = i),
        destinations: <Widget>[
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: isAmharic ? 'ዋና' : 'Home',
          ),
          NavigationDestination(
            icon: const Icon(Icons.search),
            selectedIcon: const Icon(Icons.search),
            label: isAmharic ? 'ፍለጋ' : 'Search',
          ),
          NavigationDestination(
            icon: const Icon(Icons.event_note_outlined),
            selectedIcon: const Icon(Icons.event_note),
            label: isAmharic ? 'ቦታ ማስያዣ' : 'Bookings',
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: isAmharic ? 'እርስዎ' : 'You',
          ),
        ],
      ),
    );
  }
}
