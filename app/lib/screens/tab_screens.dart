import 'dart:async';

import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../models/category_model.dart';
import '../models/booking_models.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../models/service_provider_model.dart';
import '../widgets/animated_swap.dart';
import '../widgets/app_content.dart';
import '../widgets/location_selector_bar.dart';
import '../widgets/provider_card_popular.dart';
import '../widgets/section_empty_widget.dart';
import 'pay_deposit_screen.dart';
import '../models/service_model.dart' show formatEtb;

export 'bookings_screen.dart' show BookingsScreen;
export 'you_screen.dart' show ProfileScreen;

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
    return "Your $amount deposit comes back through Chapa, less Chapa's "
        'small fee.';
  }
  return 'It is too late for a free cancellation, so the $amount deposit '
      "goes to $place. You won't pay the rest.";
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
      title: const Text('Were you there?'),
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
