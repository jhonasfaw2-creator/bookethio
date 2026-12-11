import 'dart:async';

import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/category_model.dart';
import '../models/booking_models.dart';
import '../models/customer_model.dart';
import '../models/mock_data.dart'; // Used only by the debug booking fixture.
import '../widgets/rate_visit_sheet.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../services/area_preference.dart';
import '../services/links.dart';
import 'help_screen.dart';
import '../services/favorite_storage.dart';
import '../models/service_provider_model.dart';
import '../widgets/animated_swap.dart';
import '../widgets/app_content.dart';
import '../widgets/location_selector_bar.dart';
import '../widgets/provider_card_popular.dart';
import '../widgets/section_empty_widget.dart';
import '../widgets/section_error_widget.dart';
import '../widgets/app_page_route.dart';
import 'booking_screen.dart';
import 'pay_deposit_screen.dart';
import '../models/service_model.dart' show formatEtb;
import '../widgets/section_header.dart';
import '../widgets/sign_in_prompt.dart';

/// Search tab (§19.2): live field + filter chips + results list.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.onOpenProvider, this.initialCategoryId});
  final ValueChanged<ServiceProviderModel>? onOpenProvider;
  final String? initialCategoryId;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';
  String? _categoryId;
  String? _location;
  List<CategoryModel> _categories = const [];

  List<ServiceProviderModel> _results = const [];
  bool _loading = true;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.initialCategoryId;
    _loadCategories();
    _search('');
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await CustomerApi.instance.listCategories();
      if (mounted) setState(() => _categories = categories);
    } on ApiException {
      // Results still remain usable without filter choices.
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _search(value);
    });
  }

  Future<void> _search(String q) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await CustomerApi.instance.listProviders(
        query: q.isEmpty ? null : q,
        categoryId: _categoryId,
        location: _location,
        sort: q.isEmpty ? 'popular' : 'recent',
        limit: 30,
      );
      if (!mounted) return;
      setState(() {
        _results = result.providers;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';
    final List<ServiceProviderModel> results = _results;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(isAmharic ? 'ፍለጋ' : 'Search')),
      body: AppContent(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _controller,
                onChanged: _onQueryChanged,
                decoration: InputDecoration(
                  hintText: isAmharic
                      ? 'አገልግሎት ወይም ቢዝነስ ይፈልጉ'
                      : 'Search services or businesses',
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(
                            Icons.close,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _query = '');
                            _search('');
                          },
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: LocationSelectorBar(
                  areaName:
                      _location ?? (isAmharic ? 'ሁሉም አካባቢዎች' : 'All areas'),
                  cityName: '',
                  onAreaChanged: (area) {
                    setState(() => _location = area.name);
                    _search(_query);
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: <Widget>[
                    FilterChip(
                      label: const Text('All'),
                      selected: _categoryId == null,
                      onSelected: (_) {
                        setState(() => _categoryId = null);
                        _search(_query);
                      },
                    ),
                    for (final CategoryModel c in _categories.take(8))
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          selected: _categoryId == c.id,
                          label: Text(c.titleEn),
                          onSelected: (selected) {
                            setState(
                              () => _categoryId = selected ? c.id : null,
                            );
                            _search(_query);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              // Crossfades between loading, error, empty and results.
              child: AnimatedSwap(
                child: _loading
                    ? const Center(
                        key: ValueKey<String>('search-loading'),
                        child: CircularProgressIndicator(
                          color: AppColors.primary,
                        ),
                      )
                    : _error != null
                    ? SectionEmptyWidget(
                        key: const ValueKey<String>('search-error'),
                        icon: Icons.cloud_off_outlined,
                        title: isAmharic ? 'ስህተት' : 'Something went wrong',
                        message: _error!,
                      )
                    : results.isEmpty
                    ? SectionEmptyWidget(
                        key: const ValueKey<String>('search-empty'),
                        icon: Icons.search_off,
                        title: isAmharic ? 'ውጤት አልተገኘም' : 'No results',
                        message: isAmharic
                            ? 'የተለየ ቃል ይሞክሩ።'
                            : 'Try a different keyword or category.',
                      )
                    : _SearchResults(
                        results: results,
                        onOpenProvider: widget.onOpenProvider,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Result list that switches to two columns once there is room for them.
///
/// The rail card is 200px wide by design; stretching one full-width row per
/// result on a tablet makes each card absurdly tall, so wide viewports get a
/// two-up grid of the same card.
class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.results, this.onOpenProvider});

  final List<ServiceProviderModel> results;
  final ValueChanged<ServiceProviderModel>? onOpenProvider;

  /// Below this width a single column reads better than two cramped ones.
  static const double _twoColumnBreakpoint = 700;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = constraints.maxWidth >= _twoColumnBreakpoint
            ? 2
            : 1;
        final int rows = (results.length / columns).ceil();

        return ListView.separated(
          key: const ValueKey<String>('search-results'),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          itemCount: rows,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (BuildContext context, int row) {
            if (columns == 1) {
              return ProviderCardPopular(
                provider: results[row],
                width: double.infinity,
                onTap: () => onOpenProvider?.call(results[row]),
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (int column = 0; column < columns; column++) ...<Widget>[
                  if (column > 0) const SizedBox(width: 12),
                  Expanded(
                    child: row * columns + column < results.length
                        ? ProviderCardPopular(
                            provider: results[row * columns + column],
                            width: double.infinity,
                            onTap: () => onOpenProvider?.call(
                              results[row * columns + column],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

/// Bookings tab (§19.4): Upcoming / Completed / Cancelled tabs.
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key});

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  List<CustomerBookingModel> _bookings = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await CustomerApi.instance.listMyBookings();
      if (!mounted) return;
      setState(() {
        _bookings = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _cancel(CustomerBookingModel booking) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Cancel booking?'),
        content: Text(cancelConsequence(booking, DateTime.now())),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Cancel booking'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final updated = await CustomerApi.instance.cancelBooking(booking.id);
      if (!mounted) return;
      setState(() {
        _bookings = _bookings
            .map((b) => b.id == updated.id ? updated : b)
            .toList();
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Booking cancelled.')));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _dispute(CustomerBookingModel booking) async {
    final String? reason = await showDialog<String>(
      context: context,
      builder: (_) => DisputeDialog(booking: booking),
    );
    if (reason == null || !mounted) return;
    try {
      final updated = await CustomerApi.instance.disputeNoShow(
        booking.id,
        reason,
      );
      if (!mounted) return;
      setState(() {
        _bookings = _bookings
            .map((b) => b.id == updated.id ? updated : b)
            .toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Dispute sent. We'll let you know what we decide."),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _pay(CustomerBookingModel booking) async {
    final CustomerBookingModel? paid = await Navigator.of(context)
        .push<CustomerBookingModel>(
          AppPageRoute<CustomerBookingModel>(
            builder: (_) => PayDepositScreen(booking: booking),
          ),
        );
    if (!mounted) return;
    if (paid != null) {
      setState(() {
        _bookings = _bookings.map((b) => b.id == paid.id ? paid : b).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Deposit paid. Your booking is confirmed.'),
        ),
      );
    } else {
      await _load();
    }
  }

  Future<void> _reschedule(CustomerBookingModel booking) async {
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => BookingScreen(
          service: booking.service,
          provider: booking.provider,
          onContinue: (draft) async {
            try {
              final updated = await CustomerApi.instance.rescheduleBooking(
                booking.id,
                DateTime.parse(draft.slot.id),
              );
              if (!mounted) return;
              setState(() {
                _bookings = _bookings
                    .map((item) => item.id == updated.id ? updated : item)
                    .toList();
              });
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Booking rescheduled.')),
              );
            } on ApiException catch (error) {
              if (!mounted) return;
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(error.message)));
            }
          },
        ),
      ),
    );
  }

  Future<void> _rate(CustomerBookingModel booking) async {
    final VisitRating? rating = await showRateVisitSheet(
      context,
      businessName: booking.provider.name,
    );
    if (rating == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await CustomerApi.instance.reviewBooking(
        booking.id,
        rating: rating.stars,
        comment: rating.comment,
      );
      messenger.showSnackBar(
        const SnackBar(content: Text('Thanks! Your review is posted.')),
      );
      await _load();
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  void _showDetails(CustomerBookingModel booking) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) => _BookingDetailsSheet(booking: booking),
    );
  }

  List<CustomerBookingModel> _forStatus(BookingStatus status) => _bookings
      .where(
        (CustomerBookingModel item) => switch (status) {
          BookingStatus.upcoming => upcomingStatuses.contains(item.status),
          BookingStatus.cancelled => endedStatuses.contains(item.status),
          _ => item.status == status,
        },
      )
      .toList();

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    if (_loading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_outlined,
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
                FilledButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(isAmharic ? 'ቦታ ማስያዣዎች' : 'Bookings'),
          bottom: TabBar(
            tabs: <Tab>[
              Tab(text: isAmharic ? 'መጪ' : 'Upcoming'),
              Tab(text: isAmharic ? 'የተጠናቀቁ' : 'Completed'),
              Tab(text: isAmharic ? 'የተሰረዙ' : 'Cancelled'),
            ],
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            _BookingList(
              bookings: _forStatus(BookingStatus.upcoming),
              emptyTitle: isAmharic
                  ? 'ምንም መጪ ቦታ ማስያዣ የለም'
                  : 'No upcoming bookings',
              emptyMessage: 'Your next appointments will appear here.',
              onDetails: _showDetails,
              onCancel: _cancel,
              onReschedule: _reschedule,
              onPay: _pay,
            ),
            _BookingList(
              bookings: _forStatus(BookingStatus.completed),
              emptyTitle: isAmharic
                  ? 'የተጠናቀቁ ቦታ ማስያዣዎች የሉም'
                  : 'No completed bookings',
              emptyMessage: 'Completed appointments will appear here.',
              onDetails: _showDetails,
              onRate: _rate,
            ),
            _BookingList(
              bookings: _forStatus(BookingStatus.cancelled),
              emptyTitle: isAmharic
                  ? 'የተሰረዙ ቦታ ማስያዣዎች የሉም'
                  : 'No cancelled bookings',
              emptyMessage:
                  'Cancelled, declined and unanswered requests appear here.',
              onDetails: _showDetails,
              onDispute: _dispute,
            ),
          ],
        ),
      ),
    );
  }
}

class _BookingList extends StatelessWidget {
  const _BookingList({
    required this.bookings,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.onDetails,
    this.onCancel,
    this.onReschedule,
    this.onRate,
    this.onPay,
    this.onDispute,
  });

  final ValueChanged<CustomerBookingModel>? onPay;
  final ValueChanged<CustomerBookingModel>? onDispute;
  final List<CustomerBookingModel> bookings;
  final String emptyTitle;
  final String emptyMessage;
  final ValueChanged<CustomerBookingModel> onDetails;
  final ValueChanged<CustomerBookingModel>? onCancel;
  final ValueChanged<CustomerBookingModel>? onReschedule;
  final ValueChanged<CustomerBookingModel>? onRate;

  @override
  Widget build(BuildContext context) {
    if (bookings.isEmpty) {
      return AppContent(
        child: SectionEmptyWidget(
          icon: Icons.event_note_outlined,
          title: emptyTitle,
          message: emptyMessage,
        ),
      );
    }
    return AppContent(
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        itemCount: bookings.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (BuildContext context, int index) => _BookingCard(
          booking: bookings[index],
          onDetails: () => onDetails(bookings[index]),
          onCancel: bookings[index].canCancel && onCancel != null
              ? () => onCancel?.call(bookings[index])
              : null,
          onReschedule: bookings[index].canReschedule && onReschedule != null
              ? () => onReschedule?.call(bookings[index])
              : null,
          onRate: bookings[index].canReview && onRate != null
              ? () => onRate?.call(bookings[index])
              : null,
          onPay: bookings[index].needsPayment && onPay != null
              ? () => onPay?.call(bookings[index])
              : null,
          onDispute: bookings[index].canDispute && onDispute != null
              ? () => onDispute?.call(bookings[index])
              : null,
        ),
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({
    required this.booking,
    required this.onDetails,
    this.onCancel,
    this.onReschedule,
    this.onRate,
    this.onPay,
    this.onDispute,
  });

  final CustomerBookingModel booking;
  final VoidCallback onDetails;

  /// Set while a no-show can still be disputed.
  final VoidCallback? onDispute;

  /// Set while the deposit still has to be paid.
  final VoidCallback? onPay;
  final VoidCallback? onCancel;
  final VoidCallback? onReschedule;

  /// Set while the visit can still be rated (completed, last 30 days).
  final VoidCallback? onRate;

  @override
  Widget build(BuildContext context) {
    final bool upcoming = upcomingStatuses.contains(booking.status);
    final String? depositLine = depositSummary(booking, DateTime.now());
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _BusinessImage(provider: booking.provider),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              booking.provider.name,
                              style: AppTypography.titleSmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          _StatusPill(status: booking.status),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        booking.service.name,
                        style: AppTypography.bodyMedium,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        booking.provider.location,
                        style: AppTypography.bodySmall,
                      ),
                      if (booking.reference != null) ...<Widget>[
                        const SizedBox(height: 3),
                        Text(
                          'Ref ${booking.reference}',
                          style: AppTypography.labelSmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${booking.formattedDate} · ${booking.slot.formattedTime}',
                    ),
                  ),
                  Text(
                    booking.formattedPrice,
                    style: AppTypography.labelLarge.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                _BookingMeta(
                  icon: Icons.schedule_outlined,
                  label: booking.formattedDuration,
                ),
                const Spacer(),
                TextButton(
                  onPressed: onDetails,
                  child: const Text('View Details'),
                ),
              ],
            ),
            if (depositLine != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 17,
                      color:
                          booking.deposit?.refund?.state == RefundState.failed
                          ? AppColors.error
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(depositLine, style: AppTypography.bodySmall),
                    ),
                  ],
                ),
              ),
            if (onDispute != null) ...<Widget>[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onDispute,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                icon: const Icon(Icons.gavel_outlined, size: 18),
                label: const Text('I was there: dispute'),
              ),
            ],
            if (onPay != null) ...<Widget>[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onPay,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                icon: const Icon(Icons.lock_outline, size: 18),
                label: Text(
                  'Pay ${formatEtb(booking.deposit?.amountETB ?? 0)} to confirm',
                ),
              ),
            ],
            if (upcoming &&
                (onCancel != null || onReschedule != null)) ...<Widget>[
              const Divider(height: 20),
              Row(
                children: <Widget>[
                  if (onCancel != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onCancel,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: const Text('Cancel'),
                      ),
                    ),
                  if (onCancel != null && onReschedule != null)
                    const SizedBox(width: 8),
                  if (onReschedule != null)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onReschedule,
                        icon: const Icon(
                          Icons.edit_calendar_outlined,
                          size: 18,
                        ),
                        label: const Text('Reschedule'),
                      ),
                    ),
                ],
              ),
            ],
            if (booking.myRating != null) ...<Widget>[
              const Divider(height: 20),
              Row(
                children: <Widget>[
                  Text('You rated', style: AppTypography.bodySmall),
                  const SizedBox(width: 6),
                  for (int i = 1; i <= 5; i++)
                    Icon(
                      i <= booking.myRating!
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 16,
                      color: AppColors.star,
                    ),
                ],
              ),
            ] else if (onRate != null) ...<Widget>[
              const Divider(height: 20),
              FilledButton.tonalIcon(
                onPressed: onRate,
                icon: const Icon(Icons.star_outline_rounded, size: 18),
                label: const Text('Rate your visit'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BusinessImage extends StatelessWidget {
  const _BusinessImage({required this.provider});

  final ServiceProviderModel provider;

  @override
  Widget build(BuildContext context) {
    final String? imageUrl = provider.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 76,
        height: 76,
        child: imageUrl == null || imageUrl.isEmpty
            ? Container(
                color: AppColors.primarySoft,
                child: const Icon(
                  Icons.storefront_outlined,
                  color: AppColors.primary,
                  size: 30,
                ),
              )
            : Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: AppColors.primarySoft,
                  child: const Icon(
                    Icons.storefront_outlined,
                    color: AppColors.primary,
                    size: 30,
                  ),
                ),
              ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final Color color;
    final Color background;
    final String label;
    switch (status) {
      case BookingStatus.awaitingPayment:
        color = AppColors.onWarningSoft;
        background = AppColors.warningSoft;
        label = 'Pay to confirm';
      case BookingStatus.upcoming:
      case BookingStatus.pending:
      case BookingStatus.confirmed:
        color = AppColors.primary;
        background = AppColors.primarySoft;
        label = switch (status) {
          BookingStatus.pending => 'Pending',
          BookingStatus.confirmed => 'Confirmed',
          _ => 'Upcoming',
        };
      case BookingStatus.completed:
        color = AppColors.onSuccessSoft;
        background = AppColors.successSoft;
        label = 'Completed';
      case BookingStatus.cancelled:
      case BookingStatus.declined:
      case BookingStatus.expired:
        color = AppColors.textSecondary;
        background = AppColors.surfaceAlt;
        label = _bookingStatusLabel(status);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: AppTypography.labelSmall.copyWith(color: color),
      ),
    );
  }
}

class _BookingMeta extends StatelessWidget {
  const _BookingMeta({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Icon(icon, size: 17, color: AppColors.textSecondary),
      const SizedBox(width: 4),
      Text(label, style: AppTypography.bodySmall),
    ],
  );
}

class _BookingDetailsSheet extends StatelessWidget {
  const _BookingDetailsSheet({required this.booking});

  final CustomerBookingModel booking;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Booking details', style: AppTypography.titleMedium),
          const SizedBox(height: 16),
          Text(booking.provider.name, style: AppTypography.titleSmall),
          const SizedBox(height: 4),
          Text(booking.service.name, style: AppTypography.bodyMedium),
          const Divider(height: 24),
          _DetailLine(label: 'Date', value: booking.formattedDate),
          _DetailLine(label: 'Time', value: booking.slot.formattedTime),
          _DetailLine(label: 'Duration', value: booking.formattedDuration),
          _DetailLine(label: 'Price', value: booking.formattedPrice),
          _DetailLine(
            label: 'Status',
            value: _bookingStatusLabel(booking.status),
          ),
        ],
      ),
    ),
  );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: <Widget>[
        Expanded(child: Text(label, style: AppTypography.bodySmall)),
        Text(value, style: AppTypography.labelLarge),
      ],
    ),
  );
}

/// Profile tab (§19.5): account, favorites, booking history shortcut,
/// settings, support, legal, and logout — grouped cards over the slate
/// canvas. All data arrives via constructor parameters with [MockData]
/// defaults, so real user data and auth can be connected later without
/// touching this widget (§24).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.customer,
    this.savedProviders,
    this.upcomingBookingCount = 0,
    this.onEditProfile,
    this.onOpenProvider,
    this.onOpenNotificationSettings,
    this.onOpenBookingHistory,
    this.onOpenBusinessDashboard,
    this.isProvider = false,
    this.onLocaleChanged,
    this.onLogout,
    this.onDeleteAccount,
    this.onChangePhoto,
    this.onSignIn,
  });

  /// Signed-in customer identity; defaults to the demo [CustomerModel].
  final CustomerModel? customer;

  /// Saved/favorite businesses; defaults to [MockData.savedProviders].
  final List<ServiceProviderModel>? savedProviders;

  /// Upcoming bookings count for the history shortcut badge.
  final int upcomingBookingCount;

  /// Backend-ready hooks — demo snackbars when unwired (§24).
  final VoidCallback? onEditProfile;
  final ValueChanged<ServiceProviderModel>? onOpenProvider;
  final VoidCallback? onOpenNotificationSettings;
  final VoidCallback? onOpenBookingHistory;

  /// Demo entry into the provider-side shell (§26); debug builds only.
  final VoidCallback? onOpenBusinessDashboard;

  /// Whether this account already runs a business (labels the business row).
  final bool isProvider;
  final ValueChanged<Locale>? onLocaleChanged;
  final VoidCallback? onLogout;

  /// Starts account deletion (Apple App Review 5.1.1(v)).
  final VoidCallback? onDeleteAccount;

  /// Picks and uploads a new profile photo.
  final VoidCallback? onChangePhoto;

  /// Shown to a guest (no [customer]) in place of the identity card.
  final VoidCallback? onSignIn;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<ServiceProviderModel> _saved = const [];
  bool _favoritesLoading = true;
  String? _favoritesError;
  DeliveryArea _area = DeliveryArea.all;

  @override
  void initState() {
    super.initState();
    _loadFavorites();
    AreaPreference.instance.load().then((DeliveryArea area) {
      if (mounted) setState(() => _area = area);
    });
  }

  Future<void> _loadFavorites() async {
    setState(() {
      _favoritesLoading = true;
      _favoritesError = null;
    });
    try {
      final ids = await FavoriteStorage.instance.load();
      if (ids.isEmpty) {
        if (mounted) {
          setState(() {
            _saved = const [];
            _favoritesLoading = false;
          });
        }
        return;
      }
      final providers = await CustomerApi.instance.listProviders(limit: 50);
      if (mounted) {
        setState(() {
          _saved = providers.providers
              .where((provider) => ids.contains(provider.id))
              .toList();
          _favoritesLoading = false;
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _favoritesError = error.message;
          _favoritesLoading = false;
        });
      }
    }
  }

  Future<void> _pickLanguage(BuildContext context) async {
    final String currentCode = Localizations.localeOf(context).languageCode;
    final bool isAmharic = currentCode == 'am';
    final Locale? selected = await showModalBottomSheet<Locale>(
      context: context,
      useSafeArea: true,
      barrierColor: AppColors.backdrop,
      builder: (BuildContext sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      isAmharic ? 'ቋንቋ ይምረጡ' : 'Choose language',
                      style: AppTypography.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    icon: const Icon(Icons.close, size: 24),
                  ),
                ],
              ),
            ),
            for (final (Locale locale, String name, String native)
                in <(Locale, String, String)>[
                  (const Locale('en'), 'English', 'English'),
                  (const Locale('am'), 'Amharic', 'አማርኛ'),
                ])
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                title: Text(native, style: AppTypography.bodyLarge),
                subtitle: Text(name, style: AppTypography.bodySmall),
                trailing: locale.languageCode == currentCode
                    ? const Icon(
                        Icons.check,
                        size: 20,
                        color: AppColors.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(sheetContext, locale),
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
    if (selected != null &&
        context.mounted &&
        selected.languageCode != currentCode) {
      widget.onLocaleChanged?.call(selected);
    }
  }

  Future<void> _pickLocation(BuildContext context) async {
    final DeliveryArea? selected = await showModalBottomSheet<DeliveryArea>(
      context: context,
      useSafeArea: true,
      barrierColor: AppColors.backdrop,
      builder: (BuildContext sheetContext) {
        const List<DeliveryArea> areas = DeliveryArea.known;
        final String current = _area.id;
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Choose area',
                        style: AppTypography.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close, size: 24),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 16),
                  children: <Widget>[
                    for (final DeliveryArea area in areas)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        leading: const Icon(
                          Icons.location_on_outlined,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        title: Text(area.name, style: AppTypography.bodyLarge),
                        trailing: area.id == current
                            ? const Icon(
                                Icons.check,
                                size: 20,
                                color: AppColors.primary,
                              )
                            : null,
                        onTap: () => Navigator.pop(sheetContext, area),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (selected != null && context.mounted) {
      await AreaPreference.instance.save(selected);
      if (!context.mounted) return;
      setState(() => _area = selected);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Home will start in ${selected.name}.')),
      );
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(isAmharic ? 'ውጣ?' : 'Log out?'),
        content: Text(
          isAmharic
              ? 'በስልክ ቁጥርዎ በማንኛውም ጊዜ መልሰው መግባት ይችላሉ።'
              : 'You can log back in anytime with your phone number.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(isAmharic ? 'ቀሪ' : 'Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: Text(isAmharic ? 'ውጣ' : 'Log out'),
          ),
        ],
      ),
    );
    if ((confirmed ?? false) && context.mounted) {
      widget.onLogout?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';
    final CustomerModel? user = widget.customer;
    final bool guest = user == null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(isAmharic ? 'መገለጫ' : 'You')),
      body: AppContent(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // ── Identity card, or sign-in for a guest ─────────────────────
              if (user == null)
                SignInPrompt(
                  compact: true,
                  title: 'Sign in to book',
                  message:
                      'Book in seconds and keep every booking in one place. '
                      'Just your phone number: no password.',
                  onSignIn: widget.onSignIn ?? () {},
                )
              else
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      _Avatar(customer: user, onTap: widget.onChangePhoto),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              user.name,
                              style: AppTypography.titleMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              user.phone,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        onPressed: widget.onEditProfile,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: Text(isAmharic ? 'አርትዕ' : 'Edit Profile'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),

              // ── Saved / favorite businesses ─────────────────────────────
              SectionHeader(
                title: isAmharic ? 'የተቀመጡ ቢዝነሶች' : 'Saved businesses',
              ),
              const SizedBox(height: 8),
              if (_favoritesLoading)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_favoritesError != null)
                SectionErrorWidget(
                  message: _favoritesError!,
                  onRetry: _loadFavorites,
                )
              else if (_saved.isEmpty)
                SectionEmptyWidget(
                  icon: Icons.favorite_border,
                  title: isAmharic
                      ? 'የተቀመጡ ቢዝነሶች የሉም'
                      : 'No saved businesses yet',
                  message: isAmharic
                      ? 'ቢዝነሶችን በልብ ምልክት በመንካት ያስቀምጡ።'
                      : 'Tap the heart on a business to save it here.',
                )
              else
                SizedBox(
                  height: AppContent.scaledHeight(context, 280),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _saved.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (BuildContext context, int index) =>
                        ProviderCardPopular(
                          provider: _saved[index],
                          onTap: widget.onOpenProvider == null
                              ? () {}
                              : () => widget.onOpenProvider!(_saved[index]),
                        ),
                  ),
                ),
              const SizedBox(height: 24),

              // ── Shortcuts ────────────────────────────────────────────────
              SectionHeader(title: isAmharic ? 'ፈጣን አገናኞች' : 'Quick links'),
              const SizedBox(height: 8),
              _ProfileGroup(
                children: <Widget>[
                  if (!guest)
                    ListTile(
                      leading: const Icon(
                        Icons.event_note_outlined,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      title: Text(
                        isAmharic ? 'የቦታ ማስያዣ ታሪክ' : 'Booking history',
                      ),
                      trailing: _TrailingBadge(
                        count: widget.upcomingBookingCount,
                      ),
                      onTap: widget.onOpenBookingHistory,
                    ),
                  if (!guest)
                    ListTile(
                      leading: const Icon(
                        Icons.notifications_outlined,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      title: Text(
                        isAmharic ? 'ማሳወቂያ ቅንብሮች' : 'Notification settings',
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      onTap: widget.onOpenNotificationSettings,
                    ),
                  ListTile(
                    leading: const Icon(
                      Icons.storefront_outlined,
                      size: 20,
                      color: AppColors.primary,
                    ),
                    title: Text(
                      widget.isProvider
                          ? (isAmharic ? 'የቢዝነስ ዳሽቦርድ' : 'Business dashboard')
                          : (isAmharic
                                ? 'ቢዝነስዎን ያስመዝግቡ'
                                : 'List your business'),
                    ),
                    subtitle: Text(
                      widget.isProvider
                          ? (isAmharic
                                ? 'ወደ ቢዝነስዎ ይቀይሩ'
                                : 'Switch to managing your business')
                          : (isAmharic
                                ? 'በዚሁ መለያ ቀጠሮዎችን ይቀበሉ'
                                : 'Take bookings with this same account'),
                      style: AppTypography.bodySmall,
                    ),
                    trailing: const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.primary,
                    ),
                    onTap: widget.onOpenBusinessDashboard,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── Preferences ──────────────────────────────────────────────
              SectionHeader(title: isAmharic ? 'ቅንብሮች' : 'Preferences'),
              const SizedBox(height: 8),
              _ProfileGroup(
                children: <Widget>[
                  ListTile(
                    leading: const Icon(
                      Icons.translate,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    title: Text(isAmharic ? 'ቋንቋ' : 'Language'),
                    trailing: Text(
                      isAmharic ? 'አማርኛ' : 'English',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    onTap: () => _pickLanguage(context),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.location_on_outlined,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    title: Text(
                      isAmharic ? 'የመረጡት አካባቢ' : 'Location preference',
                    ),
                    trailing: Text(
                      '${_area.name}, ${user?.city ?? 'Addis Ababa'}',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    onTap: () => _pickLocation(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── Support & legal ──────────────────────────────────────────
              SectionHeader(
                title: isAmharic ? 'ድጋፍ እና መብቶች' : 'Support & legal',
              ),
              const SizedBox(height: 8),
              _ProfileGroup(
                children: <Widget>[
                  ListTile(
                    leading: const Icon(
                      Icons.help_outline,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    title: Text(isAmharic ? 'እገዛ እና ድጋፍ' : 'Help & Support'),
                    trailing: const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const HelpScreen(),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.privacy_tip_outlined,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    title: Text(isAmharic ? 'የግላዊነት መመሪያ' : 'Privacy Policy'),
                    trailing: const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    onTap: () => openLink(context, legalUri('privacy')),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.description_outlined,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    title: Text(isAmharic ? 'የአገልግሎት ውሎች' : 'Terms of Service'),
                    trailing: const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    onTap: () => openLink(context, legalUri('terms')),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ── Logout ───────────────────────────────────────────────────
              if (!guest)
                OutlinedButton.icon(
                  onPressed: () => _confirmLogout(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.errorSoft),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.logout, size: 20),
                  label: Text(isAmharic ? 'ውጣ' : 'Log out'),
                ),
              if (!guest && widget.onDeleteAccount != null)
                Center(
                  child: TextButton(
                    onPressed: widget.onDeleteAccount,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                    ),
                    child: Text(isAmharic ? 'መለያ ሰርዝ' : 'Delete account'),
                  ),
                ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  isAmharic ? 'BookEthio ስሪት 0.1.0' : 'BookEthio v0.1.0',
                  style: AppTypography.labelSmall.copyWith(
                    color: AppColors.textPlaceholder,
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

/// 64px avatar: photo when available, else the initial on a primarySoft
/// circle (§10.1 placeholder language).
class _Avatar extends StatelessWidget {
  const _Avatar({required this.customer, this.onTap});

  final CustomerModel customer;

  /// Changes the photo; shows a small camera badge when set.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget avatar = _circle();
    if (onTap == null) return avatar;
    return Semantics(
      button: true,
      label: 'Change profile photo',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Stack(
          children: <Widget>[
            avatar,
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  size: 12,
                  color: AppColors.onPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _circle() {
    final String? photoUrl = customer.photoUrl;
    return CircleAvatar(
      radius: 32,
      backgroundColor: AppColors.primarySoft,
      backgroundImage: photoUrl == null || photoUrl.isEmpty
          ? null
          : NetworkImage(photoUrl),
      child: photoUrl == null || photoUrl.isEmpty
          ? Text(
              customer.initial,
              style: AppTypography.titleMedium.copyWith(
                color: AppColors.primary,
              ),
            )
          : null,
    );
  }
}

/// List-tile trailing: "3 upcoming" pill when count > 0, chevron otherwise.
class _TrailingBadge extends StatelessWidget {
  const _TrailingBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';
    if (count > 0) {
      return SizedBox(
        width: 92,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            isAmharic ? '$count መጪ' : '$count upcoming',
            style: AppTypography.labelSmall.copyWith(color: AppColors.primary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    return const Icon(
      Icons.chevron_right,
      size: 20,
      color: AppColors.textSecondary,
    );
  }
}

/// Bordered white group card holding profile list tiles.
class _ProfileGroup extends StatelessWidget {
  const _ProfileGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // Material (not a DecoratedBox) so ListTile ink splashes stay visible.
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: <Widget>[
          for (int i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0) const Divider(height: 1, thickness: 1, indent: 56),
            children[i],
          ],
        ],
      ),
    );
  }
}

String _bookingStatusLabel(BookingStatus status) => switch (status) {
  BookingStatus.awaitingPayment => 'Pay to confirm',
  BookingStatus.upcoming => 'Upcoming',
  BookingStatus.pending => 'Pending',
  BookingStatus.confirmed => 'Confirmed',
  BookingStatus.completed => 'Completed',
  BookingStatus.cancelled => 'Cancelled',
  BookingStatus.declined => 'Declined',
  BookingStatus.expired => 'Not answered',
};

/// One line about the deposit on a booking card, or null when there is none.
String? depositSummary(CustomerBookingModel booking, DateTime now) {
  final DepositInfo? d = booking.deposit;
  if (d == null) return null;
  final DepositRefund? refund = d.refund;
  if (refund != null) {
    final String amount = formatEtb(refund.amountETB);
    return switch (refund.state) {
      RefundState.pending => '$amount refund on its way',
      RefundState.done => '$amount refunded',
      RefundState.failed =>
        "Your $amount refund didn't go through. We're looking into it.",
    };
  }
  final NoShowInfo? noShow = d.noShow;
  if (noShow != null) {
    final String amount = formatEtb(d.amountETB);
    return switch (noShow.dispute) {
      DisputeState.open =>
        'Marked as a no-show. We are looking at your dispute.',
      DisputeState.rejected =>
        'Marked as a no-show. The no-show stands; the business keeps the '
            '$amount deposit.',
      DisputeState.refunded => 'Your dispute was accepted.',
      null when noShow.canDispute && now.isBefore(noShow.disputeBy) =>
        'Marked as a no-show, so the business keeps the $amount deposit. '
            'Were you there? Dispute it by ${formatDayTime(noShow.disputeBy)}.',
      null => 'Marked as a no-show. The business kept the $amount deposit.',
    };
  }
  if (!d.paid) {
    final DateTime? payBy = d.payBy;
    if (booking.needsPayment && payBy != null && now.isBefore(payBy)) {
      return 'Held until ${formatDayTime(payBy)}. '
          '${formatEtb(d.payAtBusinessETB)} at the business.';
    }
    return null;
  }
  final String rest = d.payAtBusinessETB > 0
      ? ' · ${formatEtb(d.payAtBusinessETB)} at the business'
      : '';
  return 'Deposit ${formatEtb(d.amountETB)} paid$rest';
}

/// What cancelling does to the money, said before the customer decides.
String cancelConsequence(CustomerBookingModel booking, DateTime now) {
  final String place = booking.provider.name;
  final DepositInfo? d = booking.deposit;
  if (d == null || !d.paid) {
    return 'Cancel your appointment at $place?';
  }
  final String amount = formatEtb(d.amountETB);
  if (d.freeCancelAt(now)) {
    return 'Cancel your appointment at $place? Your $amount deposit comes '
        'back to you (a payment company fee is not refunded).';
  }
  return 'Cancel your appointment at $place? It is too late for a free '
      'cancellation, so the business keeps your $amount deposit.';
}

/// Asks why the customer disputes a no-show. Pops with the reason, or null.
class DisputeDialog extends StatefulWidget {
  const DisputeDialog({super.key, required this.booking});

  final CustomerBookingModel booking;

  @override
  State<DisputeDialog> createState() => _DisputeDialogState();
}

class _DisputeDialogState extends State<DisputeDialog> {
  final TextEditingController _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String reason = _reason.text.trim();
    return AlertDialog(
      title: const Text('Dispute the no-show'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${widget.booking.provider.name} says you didn\'t come. Tell us '
            'what happened. BOTA decides, and refunds the deposit if you '
            'were there. You can dispute once.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            maxLength: 500,
            maxLines: 4,
            minLines: 2,
            autofocus: true,
            decoration: const InputDecoration(
              hintText:
                  'For example: I arrived at 10:05 and the shop was closed.',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: reason.isEmpty
              ? null
              : () => Navigator.pop(context, reason),
          child: const Text('Send dispute'),
        ),
      ],
    );
  }
}
