import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/availability_models.dart';
import '../models/booking_models.dart';
import '../models/service_model.dart';
import '../models/service_provider_model.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../widgets/app_content.dart';
import '../widgets/booking_picker_widgets.dart';

/// Customer booking screen (§19.3.4 → §20 entry).
///
/// Shows the chosen service (name, ETB price, duration), the provider,
/// then the shared date-strip + slot-chip picker language with clear
/// selected states. Only bookable slots tap; taken slots render disabled
/// with strikethrough. A sticky bottom Continue bar carries the pick into
/// the confirmation step once it lands (Prompt 5).
///
/// Availability and slot eligibility come from the customer API; the server
/// revalidates the selected time when the booking is submitted.
class BookingScreen extends StatefulWidget {
  const BookingScreen({
    super.key,
    required this.service,
    required this.provider,
    this.availability,
    this.initialSlotId,
    this.onContinue,
    this.onBack,
  });

  /// The service being booked.
  final ServiceModel service;

  /// The business providing [service].
  final ServiceProviderModel provider;

  /// Optional availability override for previews and widget tests.
  final ProviderAvailabilityModel? availability;

  /// Slot carried in from a previous screen's selection (e.g. the profile's
  /// Availability section). Pre-selects the day that contains it.
  final String? initialSlotId;

  /// Invoked with the complete draft — service, provider, date, slot —
  /// when Continue is pressed. The host pushes the confirmation step.
  final Future<void> Function(BookingDraftModel draft)? onContinue;

  /// Overrides the default back behavior (host shell supplies one when the
  /// screen isn't pushed on top of the profile route).
  final VoidCallback? onBack;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  /// Index into [ProviderAvailabilityModel.days].
  late int _dayIndex;

  /// The selected slot id, cleared whenever the selected day changes.
  String? _selectedSlotId;

  ProviderAvailabilityModel _availability = const ProviderAvailabilityModel(
    days: [],
  );
  bool _loadingAvailability = true;
  String? _availabilityError;

  bool get _isAmharic => Localizations.localeOf(context).languageCode == 'am';

  @override
  void initState() {
    super.initState();
    _dayIndex = 0;
    if (widget.availability != null) {
      _availability = widget.availability!;
      _initializeSelection();
      _loadingAvailability = false;
    } else {
      _loadAvailability();
    }
  }

  void _initializeSelection() {
    final initial = _resolveInitialSlot();
    _selectedSlotId = initial?.id;
    _dayIndex = initial != null
        ? _initialDayIndexFor(initial.id)
        : _initialDayIndex();
  }

  Future<void> _loadAvailability() async {
    setState(() {
      _loadingAvailability = true;
      _availabilityError = null;
    });
    try {
      final data = await CustomerApi.instance.getProviderAvailability(
        providerId: widget.provider.id,
        serviceId: widget.service.id,
      );
      if (!mounted) return;
      setState(() {
        _availability = data;
        _loadingAvailability = false;
        _initializeSelection();
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _availabilityError = error.message;
        _loadingAvailability = false;
      });
    }
  }

  /// Today when present, else day 0.
  int _initialDayIndex() {
    for (int i = 0; i < _availability.days.length; i++) {
      if (_availability.days[i].isToday) return i;
    }
    return 0;
  }

  /// Resolves [widget.initialSlotId] against the availability feed, if the
  /// slot still exists and is bookable.
  TimeSlotModel? _resolveInitialSlot() {
    final String? id = widget.initialSlotId;
    if (id == null) return null;
    for (final DayAvailabilityModel day in _availability.days) {
      for (final TimeSlotModel slot in day.slots) {
        if (slot.id == id && slot.isAvailable) return slot;
      }
    }
    return null;
  }

  /// If the initial slot lives on a non-default day, start on that day so
  /// the pick is visible immediately.
  int _initialDayIndexFor(String slotId) {
    for (int i = 0; i < _availability.days.length; i++) {
      if (_availability.days[i].slots.any(
        (TimeSlotModel s) => s.id == slotId,
      )) {
        return i;
      }
    }
    return _initialDayIndex();
  }

  @override
  void didUpdateWidget(covariant BookingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Availability data changed identity — drop a stale selection.
    if (!identical(oldWidget.availability, widget.availability) &&
        _selectedSlotId != null) {
      final bool stillExists = _availability.days.any(
        (DayAvailabilityModel day) =>
            day.slots.any((TimeSlotModel slot) => slot.id == _selectedSlotId),
      );
      if (!stillExists) {
        setState(() {
          _selectedSlotId = null;
          _dayIndex = _initialDayIndex();
        });
      }
    }
  }

  DayAvailabilityModel get _selectedDay => _availability.days[_dayIndex];

  TimeSlotModel? get _selectedSlot {
    final String? id = _selectedSlotId;
    if (id == null) return null;
    for (final TimeSlotModel slot in _selectedDay.slots) {
      if (slot.id == id) return slot;
    }
    return null;
  }

  /// "Tuesday, Sep 24" copy for the summary chip.
  String get _selectedDateLabel {
    final DateTime date = _selectedDay.date;
    final List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final List<String> weekdays = <String>[
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
  }

  void _handleDaySelected(int index) {
    setState(() {
      // Selection never survives a day change — a slot id belongs to one day.
      _selectedSlotId = null;
      _dayIndex = index;
    });
  }

  void _handleSlotSelected(TimeSlotModel slot) {
    setState(() => _selectedSlotId = slot.id);
  }

  Future<void> _handleContinue() async {
    final TimeSlotModel? slot = _selectedSlot;
    if (slot == null) return;
    final BookingDraftModel draft = BookingDraftModel(
      service: widget.service,
      provider: widget.provider,
      date: _selectedDay.date,
      slot: slot,
    );
    final Future<void> Function(BookingDraftModel)? handler = widget.onContinue;
    if (handler != null) {
      await handler(draft);
      if (mounted) await _loadAvailability();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Booked ${widget.service.name} · '
            '$_selectedDateLabel at ${slot.formattedTime}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingAvailability ||
        _availabilityError != null ||
        _availability.days.isEmpty) {
      final bool failed = _availabilityError != null;
      final bool noSchedule = !_loadingAvailability && !failed;
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(_isAmharic ? 'ቦታ ማስያዝ' : 'Book appointment'),
          leading: IconButton(
            tooltip: 'Back',
            onPressed: widget.onBack ?? () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: failed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 40),
                      const SizedBox(height: 12),
                      Text(_availabilityError!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _loadAvailability,
                        child: const Text('Retry'),
                      ),
                    ],
                  )
                : noSchedule
                ? const AvailabilityNotice(
                    icon: Icons.event_busy_outlined,
                    message:
                        'No booking times are available for this business.',
                  )
                : const CircularProgressIndicator(color: AppColors.primary),
          ),
        ),
      );
    }
    final DayAvailabilityModel day = _selectedDay;
    final bool hasPicked = _selectedSlot != null;
    final bool dayBookable = day.availableCount > 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_isAmharic ? 'ቦታ ማስያዝ' : 'Book appointment'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: widget.onBack ?? () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            // Capped + centred on tablets; the sticky CTA below stays full
            // bleed so its edge-to-edge surface still reads as a bar.
            child: AppContent(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: <Widget>[
                  _ServiceSummaryCard(
                    service: widget.service,
                    provider: widget.provider,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _isAmharic ? 'ቀን ይምረጡ' : 'Select date',
                    style: AppTypography.titleSmall,
                  ),
                  const SizedBox(height: 12),
                  BookingDayStrip(
                    days: _availability.days,
                    selectedIndex: _dayIndex,
                    onSelected: _handleDaySelected,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _isAmharic ? 'ክፍት ሰዓቶች' : 'Available times',
                    style: AppTypography.titleSmall,
                  ),
                  const SizedBox(height: 12),
                  if (day.isClosed)
                    AvailabilityNotice(
                      icon: Icons.event_busy_outlined,
                      message: _isAmharic
                          ? 'በዚህ ቀን አይከፍትም።'
                          : 'Closed on this day — try another date.',
                    )
                  else if (day.availableCount == 0)
                    AvailabilityNotice(
                      icon: Icons.check_circle_outline,
                      message: _isAmharic
                          ? 'ሁሉም ሰዓቶች ተይዘዋል።'
                          : 'Fully booked — every slot is taken.',
                    )
                  else
                    BookingSlotGrid(
                      slots: day.sortedSlots,
                      selectedSlotId: _selectedSlotId,
                      onSlotSelected: _handleSlotSelected,
                    ),
                ],
              ),
            ),
          ),
          // Sticky bottom CTA (§19.3.7) — hidden while the day has nothing
          // to book; enabled only once both date and time are picked.
          if (dayBookable)
            _ContinueBar(
              enabled: hasPicked,
              label: _isAmharic
                  ? (hasPicked ? 'ቀጥል' : 'ሰዓት ይምረጡ')
                  : (hasPicked ? 'Continue' : 'Select a time'),
              onPressed: _handleContinue,
            ),
        ],
      ),
    );
  }
}

/// White summary card: service name, ETB price, duration chip, and the
/// provider line. Mirrors the profile's card language (§10.1).
class _ServiceSummaryCard extends StatelessWidget {
  const _ServiceSummaryCard({required this.service, required this.provider});

  final ServiceModel service;
  final ServiceProviderModel provider;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Container(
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  service.name,
                  style: AppTypography.titleLarge,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                service.formattedPrice,
                style: AppTypography.titleLarge.copyWith(
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              // Duration chip — same language as the profile's service cards.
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
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isAmharic ? 'በ${provider.name}' : 'at ${provider.name}',
                  style: AppTypography.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Sticky bottom bar with the single dominant action (§19.3.7).
class _ContinueBar extends StatelessWidget {
  const _ContinueBar({
    required this.enabled,
    required this.label,
    required this.onPressed,
  });

  final bool enabled;
  final String label;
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
            minimumSize: const Size.fromHeight(48),
            textStyle: AppTypography.labelLarge.copyWith(fontSize: 16),
          ),
          child: Text(label),
        ),
      ),
    );
  }
}
