import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/provider_models.dart';
import '../models/service_model.dart' show formatEtb;
import '../services/api_client.dart';
import '../services/account_deletion.dart';
import '../services/auth_service.dart';
import '../services/provider_api.dart';
import '../services/notification_api.dart';
import 'provider_onboarding_screen.dart';
import 'root_shell.dart';
import '../models/provider_insights.dart';
import '../services/location_service.dart';
import '../widgets/pin_spot_button.dart';
import '../widgets/service_sheet.dart';
import '../widgets/settings_parts.dart';
import 'provider_growth_screens.dart';
import '../widgets/walk_in_sheet.dart';
import '../widgets/insights_sheet.dart';
import 'provider_action_sheets.dart';
import 'provider_business_screen.dart';
import 'share_link_screen.dart';
import 'provider_business_sheets.dart';
import 'provider_calendar_screen.dart';
import 'provider_today_screen.dart';
import 'provider_earnings_screen.dart';
import 'side_switch.dart';
import '../services/side_preference.dart';
import '../design_system/bota_icons.dart';
import '../widgets/bota_tab_bar.dart';
import 'provider_bookings_screen.dart';
import 'notifications_screen.dart';
import 'provider_payments_screen.dart';
import 'provider_photos_screen.dart';
import 'provider_reviews_screen.dart';
import '../services/photo_picker.dart';
import '../services/customer_api.dart';
import '../widgets/app_page_route.dart';
import '../widgets/push_aware.dart';
import '../widgets/load_then_show.dart';
import '../models/service_model.dart' show ServiceModel;
import '../models/service_provider_model.dart';
import 'provider_profile_screen.dart';

/// Business side: **Today | Earnings | Business** under the glass tab bar,
/// as in the approved provider home prototype. The week view and the full
/// bookings list open from Today.
///
/// Loads the business, its services, and its bookings from the API on first
/// mount, then serves them to each tab. Every mutation (add service, toggle
/// service, change booking status, pause bookings) writes to the API and
/// updates local state on success so the UI reflects the change immediately.
class ProviderRootShell extends StatefulWidget {
  const ProviderRootShell({super.key, this.onExit});

  /// Returns to the customer experience.
  final VoidCallback? onExit;

  @override
  State<ProviderRootShell> createState() => _ProviderRootShellState();
}

class _ProviderRootShellState extends State<ProviderRootShell>
    with PushAware<ProviderRootShell> {
  int _index = 0;
  int _selectedDay = 0;

  ProviderBusinessModel? _business;
  List<ProviderServiceModel> _services = [];
  PayoutInfo? _payout;
  List<ProviderAppointmentModel> _appointments = [];
  bool _loading = true;
  String? _error;
  int _unreadNotifications = 0;

  /// Re-reads bookings once a minute while the provider is signed in, so new
  /// requests appear and time-based buttons (Start, Completed) show up on
  /// time without leaving the screen.
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _loadAll();
    _refreshNotificationCount();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void onPushReceived(PushNote note) => _refresh();

  @override
  void onPushOpened(PushNote note) => _openNotifications();

  /// Quiet reload of bookings and the notification badge: no spinner, and a
  /// failure keeps what is on screen.
  Future<void> _refresh() async {
    if (_business == null) return;
    try {
      final appointments = await ProviderApi.instance.listBookings();
      if (mounted) setState(() => _appointments = appointments);
    } on ApiException {
      // Offline or the server is busy: the next tick tries again.
    }
    await _refreshNotificationCount();
  }

  Future<void> _refreshNotificationCount() async {
    try {
      final notifications = await NotificationApi.instance.listMine();
      if (mounted) {
        setState(() => _unreadNotifications = notifications.unreadCount);
      }
    } on ApiException {
      // Booking operations don't depend on notification availability.
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.of(
      context,
    ).push(AppPageRoute<void>(builder: (_) => const NotificationsScreen()));
    await _refreshNotificationCount();
  }

  /// Deposit, free-cancellation window and payout account; reload on return.
  Future<void> _openPayments(ProviderBusinessModel business) async {
    final prices = _services.map((s) => s.priceETB).where((p) => p > 0);
    await Navigator.of(context).push<ProviderBusinessModel>(
      AppPageRoute<ProviderBusinessModel>(
        builder: (_) => ProviderPaymentsScreen(
          business: business,
          examplePriceETB: prices.isEmpty ? null : prices.first,
        ),
      ),
    );
    if (mounted) await _loadAll();
  }

  void _openShareLink(ProviderBusinessModel business) {
    final String? url = business.shareUrl;
    if (url == null) return;
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => ShareLinkScreen(businessName: business.name, url: url),
      ),
    );
  }

  /// Cover and gallery. Each change uploads right away; on return, reload.
  Future<void> _openPhotos(ProviderBusinessModel business) async {
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (pageContext) => ProviderPhotosScreen(
          coverUrl: business.coverImageUrl,
          gallery: business.gallery,
          onChangeCover: () async {
            final photo = await pickPhoto(pageContext);
            if (photo == null) return null;
            final updated = await ProviderApi.instance.setCover(
              photo.bytes,
              photo.filename,
            );
            return updated.coverImageUrl;
          },
          onAddPhoto: () async {
            final photo = await pickPhoto(pageContext);
            if (photo == null) return null;
            final updated = await ProviderApi.instance.addGalleryPhoto(
              photo.bytes,
              photo.filename,
            );
            return updated.gallery;
          },
          onRemovePhoto: (url) async =>
              (await ProviderApi.instance.removeGalleryPhoto(url)).gallery,
        ),
      ),
    );
    if (mounted) await _loadAll();
  }

  /// The business's reviews; on return, reload so the rating is current.
  Future<void> _openReviews(String businessId) async {
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => ProviderReviewsScreen(
          loadReviews: () =>
              CustomerApi.instance.listProviderReviews(businessId, limit: 50),
          onReply: ProviderApi.instance.replyToReview,
        ),
      ),
    );
    if (mounted) await _loadAll();
  }

  Future<void> _signOut() async {
    final navigator = Navigator.of(context);
    await AuthService.instance.logout();
    navigator.pushAndRemoveUntil(
      AppPageRoute<void>(builder: (_) => const RootShell()),
      (Route<dynamic> route) => false,
    );
  }

  /// Payout shows on the Business tab; it may fail without blocking it.
  Future<void> _loadPayout() async {
    try {
      final PayoutInfo p = await ProviderApi.instance.getPayout();
      if (mounted) setState(() => _payout = p);
    } catch (_) {
      // The row then says where Chapa sends the share, without a value.
    }
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ProviderApi.instance.getMyBusiness(),
        ProviderApi.instance.listServices(),
        ProviderApi.instance.listBookings(),
      ]);
      if (!mounted) return;
      setState(() {
        _business = results[0] as ProviderBusinessModel;
        _services = results[1] as List<ProviderServiceModel>;
        _appointments = results[2] as List<ProviderAppointmentModel>;
        _loading = false;
      });
      _loadPayout();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'BUSINESS_NOT_FOUND') {
        // Signed up as a provider but never created the business: finish it.
        Navigator.of(context).pushReplacement(
          AppPageRoute<void>(builder: (_) => const ProviderOnboardingScreen()),
        );
        return;
      }
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Unexpected error: $e';
        _loading = false;
      });
    }
  }

  // ── Derived ───────────────────────────────────────────────────────────────
  List<ProviderDayScheduleModel> get _days {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day);
    final Map<int, List<ProviderAppointmentModel>> byOffset = {};

    for (final a in _appointments) {
      final day = DateTime(a.start.year, a.start.month, a.start.day);
      final offset = day.difference(midnight).inDays;
      if (offset < -1 || offset > 30) continue;
      byOffset.putIfAbsent(offset, () => []).add(a);
    }

    // 14 days starting today
    return List.generate(14, (i) {
      final date = midnight.add(Duration(days: i));
      return ProviderDayScheduleModel(
        date: date,
        appointments: byOffset[i] ?? const [],
      );
    });
  }

  // ── Mutations ─────────────────────────────────────────────────────────────
  Future<ProviderAppointmentModel> _advanceStatus(
    ProviderAppointmentModel appointment,
    ProviderAppointmentStatus next, {
    String? reason,
  }) async {
    final updated = await ProviderApi.instance.updateBookingStatus(
      appointment.id,
      next,
      reason: reason,
    );
    if (!mounted) return updated;
    setState(() {
      _appointments = _appointments
          .map((a) => a.id == updated.id ? updated : a)
          .toList();
    });
    _snack('${appointment.customerName} · ${next.label}');
    return updated;
  }

  Future<void> _openAddService({bool premium = false}) async {
    final ServiceDraft? draft = await showServiceSheet(
      context,
      premium: premium,
    );
    if (draft == null) return;

    try {
      final created = await ProviderApi.instance.createService(
        name: draft.name,
        durationMins: draft.minutes,
        priceETB: draft.priceETB,
        isActive: true,
        isPremium: draft.premium,
        included: draft.included,
        atHome: draft.atHome,
      );
      if (!mounted) return;
      setState(() => _services = [..._services, created]);
      _snack('${created.name} added to your services');
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  /// Someone at the counter: blocks their seat and puts them on Today.
  Future<void> _openWalkIn() async {
    final WalkInDraft? d = await showWalkInSheet(context, services: _services);
    if (d == null || !mounted) return;
    try {
      final ProviderAppointmentModel added = await ProviderApi.instance
          .addWalkIn(
            serviceId: d.serviceId,
            startsAt: d.startsAt,
            name: d.name,
            phone: d.phone,
          );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _appointments = [..._appointments, added]);
      _snack(
        d.startsAt == null
            ? '${added.customerName} is with you now'
            : '${added.customerName} added at ${added.formattedStart}',
      );
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _setLoyalty() async {
    final ProviderBusinessModel? b = _business;
    if (b == null) return;
    final LoyaltyDraft? d = await showLoyaltySheet(
      context,
      every: b.loyaltyEvery,
      reward: b.loyaltyReward,
    );
    if (d == null || !mounted) return;
    try {
      final ProviderBusinessModel updated = await ProviderApi.instance
          .setLoyalty(d.every, d.reward);
      if (!mounted) return;
      setState(() => _business = updated);
      _snack(d.off ? 'Loyalty card turned off.' : 'Loyalty card saved.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _setHomeFee() async {
    final ProviderBusinessModel? b = _business;
    if (b == null) return;
    final int? fee = await showChoiceSheet<int>(
      context,
      title: 'Home visit fee',
      current: b.homeFeeETB.round(),
      choices: <Choice<int>>[
        for (final int f in const <int>[0, 50, 100, 150, 200, 300, 500])
          Choice<int>(f, f == 0 ? 'No travel fee' : formatEtb(f.toDouble())),
      ],
    );
    if (fee == null || !mounted) return;
    try {
      final ProviderBusinessModel updated = await ProviderApi.instance
          .setHomeFee(fee);
      if (!mounted) return;
      setState(() => _business = updated);
      _snack('Home visit fee saved.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _setComeBack() async {
    final ProviderBusinessModel? b = _business;
    if (b == null) return;
    // -1 stands for "off" in the choice list.
    final int? picked = await showChoiceSheet<int>(
      context,
      title: 'Come-back reminders',
      current: b.comeBackWeeks ?? -1,
      choices: <Choice<int>>[
        for (final int? w in kComeBackWeeks)
          Choice<int>(w ?? -1, comeBackLine(w)),
      ],
    );
    if (picked == null || !mounted) return;
    try {
      final ProviderBusinessModel updated = await ProviderApi.instance
          .setComeBack(picked == -1 ? null : picked);
      if (!mounted) return;
      setState(() => _business = updated);
      _snack('Come-back reminders: ${comeBackLine(updated.comeBackWeeks)}.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  /// Saves where the business is from the owner's phone GPS.
  Future<void> _pinSpot() async {
    final Spot? spot = await chooseSpot(context);
    if (!mounted || spot == null) return;
    try {
      final ProviderBusinessModel updated = await ProviderApi.instance
          .updateBusiness(coords: spot.toApi());
      if (!mounted) return;
      setState(() => _business = updated);
      _snack('Your spot is pinned.');
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _openEditBusiness() async {
    final ProviderBusinessModel? business = _business;
    if (business == null) return;

    final ProviderBusinessModel? updated = await showEditBusinessSheet(
      context,
      business: business,
      onSave: _saveBusinessEdits,
    );
    if (!mounted || updated == null) return;
    setState(() => _business = updated);
    _snack('Business updated');
  }

  /// PATCHes only the fields the user changed.
  Future<ProviderBusinessModel> _saveBusinessEdits(
    BusinessEditDraft draft,
  ) async {
    final ProviderBusinessModel business = _business!;
    final String currentDescription = business.description ?? '';

    final bool nameChanged = draft.businessName != business.name;
    final bool categoryChanged = draft.categoryId != business.category.id;
    final bool phoneChanged = draft.phone != (business.phone ?? '');
    final bool descriptionChanged = draft.description != currentDescription;
    final bool locationChanged = draft.location != business.area;
    final bool policyChanged =
        draft.cancellationPolicy != (business.cancellationPolicy ?? '');
    final bool capacityChanged = draft.capacity != business.capacity;

    if (!nameChanged &&
        !categoryChanged &&
        !phoneChanged &&
        !descriptionChanged &&
        !locationChanged &&
        !policyChanged &&
        !capacityChanged) {
      return business;
    }

    return ProviderApi.instance.updateBusiness(
      businessName: nameChanged ? draft.businessName : null,
      categoryId: categoryChanged ? draft.categoryId : null,
      phone: phoneChanged ? draft.phone : null,
      description: descriptionChanged ? draft.description : null,
      location: locationChanged ? draft.location : null,
      cancellationPolicy: policyChanged ? draft.cancellationPolicy : null,
      capacity: capacityChanged ? draft.capacity : null,
    );
  }

  Future<void> _openEditAvailability() async {
    final ProviderBusinessModel? business = _business;
    if (business == null) return;

    Map<String, dynamic> availability;
    try {
      availability = await ProviderApi.instance.getAvailability();
    } on ApiException catch (e) {
      if (!mounted) return;
      _snack(e.message);
      return;
    }
    if (!mounted) return;

    final bool? saved = await showEditAvailabilitySheet(
      context,
      availability: availability,
      onSave: (AvailabilityDraft draft) async {
        await ProviderApi.instance.updateAvailability(
          workingHours: draft.workingHours,
          daysOff: draft.daysOff,
        );

        // The hours shown on the business come from these weekly hours.
        final ProviderBusinessModel updated = await ProviderApi.instance
            .getMyBusiness();
        if (!mounted) return;
        setState(() => _business = updated);
      },
    );

    if (!mounted || saved != true) return;
    _snack('Availability updated');
  }

  Future<void> _toggleService(ProviderServiceModel service) async {
    try {
      final updated = await ProviderApi.instance.updateService(
        service.id,
        isActive: !service.isActive,
      );
      if (!mounted) return;
      setState(() {
        _services = _services
            .map((s) => s.id == updated.id ? updated : s)
            .toList();
      });
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _openEditService(ProviderServiceModel service) async {
    final ServiceDraft? updated = await showServiceSheet(
      context,
      canDelete: true,
      initial: ServiceDraft(
        name: service.name,
        minutes: service.durationMinutes,
        priceETB: service.priceETB,
        premium: service.isPremium,
        included: service.included,
        atHome: service.atHome,
      ),
    );

    if (updated == null || !mounted) return;

    // Delete branch
    if (updated.delete) {
      try {
        await ProviderApi.instance.deleteService(service.id);
        if (!mounted) return;
        setState(() {
          _services = _services.where((s) => s.id != service.id).toList();
        });
        _snack('Service deleted');
      } on ApiException catch (e) {
        // Backend returns SERVICE_IN_USE (409) if there are active bookings
        _snack(e.message);
      }
      return;
    }

    // Edit branch
    try {
      final result = await ProviderApi.instance.updateService(
        service.id,
        name: updated.name,
        durationMins: updated.minutes,
        priceETB: updated.priceETB,
        isPremium: updated.premium,
        included: updated.included,
        atHome: updated.atHome,
      );
      if (!mounted) return;
      setState(() {
        _services = _services
            .map((s) => s.id == result.id ? result : s)
            .toList();
      });
      _snack('Service updated');
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _toggleAccepting() async {
    final b = _business;
    if (b == null) return;
    try {
      final next = await ProviderApi.instance.updateBusiness(
        acceptingBookings: !b.isAcceptingBookings,
      );
      if (!mounted) return;
      setState(() => _business = next);
      _snack(
        next.isAcceptingBookings
            ? 'You are accepting bookings'
            : 'Bookings paused',
      );
    } on ApiException catch (error) {
      _snack(error.message);
    }
  }

  Future<void> _toggleInstantBooking() async {
    final b = _business;
    if (b == null) return;
    try {
      final next = await ProviderApi.instance.updateBusiness(
        instantBooking: !b.instantBooking,
      );
      if (!mounted) return;
      setState(() => _business = next);
      _snack(
        next.instantBooking
            ? 'Instant booking enabled'
            : 'Booking requests enabled',
      );
    } on ApiException catch (error) {
      _snack(error.message);
    }
  }

  void _openAppointment(ProviderAppointmentModel appointment) {
    showAppointmentDetailsSheet(context, appointment);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_error != null) {
      final bool isNoProfile = _error!.contains('No business profile');
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isNoProfile
                      ? BotaIcons.storefrontFill
                      : BotaIcons.cloudSlashFill,
                  size: 48,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium,
                ),
                const SizedBox(height: 20),
                if (isNoProfile)
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pushAndRemoveUntil(
                        AppPageRoute<void>(
                          builder: (_) => const ProviderOnboardingScreen(),
                        ),
                        (Route<dynamic> route) => false,
                      );
                    },
                    icon: const Icon(BotaIcons.arrowRightFill),
                    label: const Text('Complete onboarding'),
                  )
                else
                  FilledButton.icon(
                    onPressed: _loadAll,
                    icon: const Icon(BotaIcons.arrowsClockwiseFill),
                    label: const Text('Retry'),
                  ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () async {
                    // Capture before the await so we don't touch `context`
                    // across an async gap.
                    final navigator = Navigator.of(context);
                    await AuthService.instance.logout();
                    navigator.pushAndRemoveUntil(
                      AppPageRoute<void>(builder: (_) => const RootShell()),
                      (Route<dynamic> route) => false,
                    );
                  },
                  icon: const Icon(BotaIcons.signOutFill, size: 18),
                  label: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final business = _business!;
    final MediaQueryData mq = MediaQuery.of(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: <Widget>[
          // Lists clear the floating bar on their own (kBotaTabBarClearance).
          IndexedStack(
            index: _index,
            children: <Widget>[
              ProviderTodayScreen(
                business: business,
                appointments: _appointments,
                onAdvance: _advanceStatus,
                onSetAccepting: _setAccepting,
                onRefresh: _refresh,
                onOpenAppointment: _openAppointment,
                onOpenWeek: _openWeek,
                onOpenAllBookings: _openAllBookings,
                onWalkIn: _openWalkIn,
                notificationCount: _unreadNotifications,
                onNotifications: _openNotifications,
              ),
              ProviderEarningsScreen(
                load: ProviderApi.instance.getEarnings,
                loadPayout: ProviderApi.instance.getPayout,
                onOpenPayout: () => _openPayments(business),
              ),
              MediaQuery(
                data: mq.copyWith(
                  padding: mq.padding.copyWith(
                    bottom: mq.padding.bottom + kBotaTabBarClearance,
                  ),
                ),
                child: ProviderBusinessScreen(
                  business: business,
                  services: _services,
                  readServices: () => _services,
                  payout: _payout,
                  onViewPage: () => _viewPage(business),
                  onOpenReviews: () => _openReviews(business.id),
                  onOpenPhotos: () => _openPhotos(business),
                  onOpenPayments: () => _openPayments(business),
                  onOpenShareLink: () => _openShareLink(business),
                  onAddService: _openAddService,
                  onToggleService: _toggleService,
                  onToggleAccepting: _toggleAccepting,
                  onToggleInstantBooking: _toggleInstantBooking,
                  onEditDetails: _openEditBusiness,
                  onPinSpot: _pinSpot,
                  onLoyalty: _setLoyalty,
                  onComeBack: _setComeBack,
                  onHomeFee: _setHomeFee,
                  onEditAvailability: _openEditAvailability,
                  onEditService: _openEditService,
                  onSwitchToBooking: () => switchSide(context, AppSide.booking),
                  onSignOut: _signOut,
                  onDeleteAccount: () =>
                      confirmAndDeleteAccount(context, ownsBusiness: true),
                  onOpenInsights: () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: AppColors.surface,
                    builder: (_) => InsightsSheet(
                      insights: ProviderInsights.from(_appointments),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: mq.padding.bottom + 10,
            child: BotaTabBar(
              tabs: const <BotaTab>[
                BotaTab(label: 'Today', icon: BotaIcons.sunFill),
                BotaTab(label: 'Earnings', icon: BotaIcons.coinsFill),
                BotaTab(label: 'Business', icon: BotaIcons.storefrontFill),
              ],
              selected: _index,
              onSelect: (int i) => setState(() => _index = i),
            ),
          ),
        ],
      ),
    );
  }

  /// The next 14 days, from Today's "This week".
  void _openWeek() {
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => StatefulBuilder(
          builder: (context, setPage) => ProviderCalendarScreen(
            days: _days,
            selectedIndex: _selectedDay,
            onSelectDay: (int day) {
              setState(() => _selectedDay = day);
              setPage(() {});
            },
            onOpenAppointment: _openAppointment,
            onManageHours: _openEditAvailability,
          ),
        ),
      ),
    );
  }

  /// Every booking by group, from Today's "All bookings".
  void _openAllBookings() {
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => StatefulBuilder(
          builder: (context, setPage) => ProviderBookingsScreen(
            appointments: _appointments,
            onOpenAppointment: _openAppointment,
            onAdvanceStatus: (a, next, {String? reason}) async {
              final updated = await _advanceStatus(a, next, reason: reason);
              setPage(() {});
              return updated;
            },
          ),
        ),
      ),
    );
  }

  /// The page as customers see it, without booking.
  void _viewPage(ProviderBusinessModel business) {
    Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => LoadThenShow(
          load: () => CustomerApi.instance.getProviderCatalog(business.id),
          failure: 'Could not load your page.',
          builder:
              (
                BuildContext context,
                (ServiceProviderModel, List<ServiceModel>) data,
              ) => ProviderProfileScreen(provider: data.$1, services: data.$2),
        ),
      ),
    );
  }

  Future<void> _setAccepting(bool accepting) async {
    if (_business?.isAcceptingBookings == accepting) return;
    await _toggleAccepting();
  }
}
