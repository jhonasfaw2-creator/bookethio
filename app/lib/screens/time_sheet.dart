import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/glass_surface.dart';
import '../models/availability_models.dart';
import '../models/booking_models.dart';
import '../models/service_model.dart';
import '../models/service_provider_model.dart';
import '../services/api_client.dart';
import '../services/customer_api.dart';
import '../services/location_service.dart';
import '../widgets/settings_parts.dart';
import '../widgets/shimmer_skeleton.dart';

/// Loads the free times for one service. Tests replace it.
typedef AvailabilityLoader =
    Future<ProviderAvailabilityModel> Function(String serviceId, int party);

/// Opens "Choose a time" over the business page and returns the chosen
/// service, day and time, or null if the person closed it.
///
/// The sheet follows the approved prototype: service chips, a 14-day strip
/// and times grouped Morning, Afternoon and Evening. Choices are ink, as on
/// Airbnb; violet is kept for Continue.
Future<BookingDraftModel?> showTimeSheet(
  BuildContext context, {
  required ServiceProviderModel provider,
  required List<ServiceModel> services,
  required ServiceModel service,
  String? initialSlotId,
  AvailabilityLoader? load,
}) {
  return showModalBottomSheet<BookingDraftModel>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.backdrop,
    builder: (BuildContext context) => FractionallySizedBox(
      heightFactor: 0.94,
      child: TimeSheet(
        provider: provider,
        services: services,
        service: service,
        initialSlotId: initialSlotId,
        load:
            load ??
            (String serviceId, int party) =>
                CustomerApi.instance.getProviderAvailability(
                  providerId: provider.id,
                  serviceId: serviceId,
                  party: party,
                ),
      ),
    ),
  );
}

class TimeSheet extends StatefulWidget {
  const TimeSheet({
    super.key,
    required this.provider,
    required this.services,
    required this.service,
    required this.load,
    this.initialSlotId,
  });

  final ServiceProviderModel provider;
  final List<ServiceModel> services;
  final ServiceModel service;
  final AvailabilityLoader load;
  final String? initialSlotId;

  @override
  State<TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<TimeSheet> {
  late ServiceModel _service = widget.service;
  ProviderAvailabilityModel? _availability;
  String? _error;
  int _day = 0;

  /// Which way the times slide when the day changes: 1 from the right.
  int _direction = 1;
  String? _slotId;

  /// People coming together; times reload for that many chairs.
  int _party = 1;

  /// A home visit: where the business comes.
  bool _atHome = false;
  final TextEditingController _address = TextEditingController();
  Spot? _spot;

  @override
  void initState() {
    super.initState();
    _slotId = widget.initialSlotId;
    _address.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _setParty(int n) {
    if (n < 1 || n > 10 || n == _party) return;
    HapticFeedback.selectionClick();
    setState(() {
      _party = n;
      _slotId = null;
    });
    _load();
  }

  Future<void> _useMyLocation() async {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    final (Spot? spot, SpotProblem? problem) = await LocationService.instance
        .current(
          context,
          why:
              '${widget.provider.name} uses it to find you for the home '
              'visit. Add the gate or floor below.',
        );
    if (!mounted) return;
    if (spot == null) {
      if (problem != null)
        m.showSnackBar(SnackBar(content: Text(problem.message)));
      return;
    }
    setState(() => _spot = spot);
    if (_address.text.trim().isEmpty) _address.text = 'My location (pinned)';
  }

  bool get _whereReady => !_atHome || _address.text.trim().length >= 5;

  Future<void> _load() async {
    setState(() {
      _availability = null;
      _error = null;
    });
    try {
      final ProviderAvailabilityModel a = await widget.load(
        _service.id,
        _party,
      );
      if (!mounted) return;
      setState(() {
        _availability = a;
        _day = _startDay(a);
        if (_findSlot(a, _slotId) == null) _slotId = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  /// The day holding the carried-in time, else the first day with a free
  /// time, else today.
  int _startDay(ProviderAvailabilityModel a) {
    for (int i = 0; i < a.days.length; i++) {
      if (a.days[i].slots.any((TimeSlotModel s) => s.id == _slotId)) return i;
    }
    for (int i = 0; i < a.days.length; i++) {
      if (a.days[i].availableCount > 0) return i;
    }
    return 0;
  }

  TimeSlotModel? _findSlot(ProviderAvailabilityModel? a, String? id) {
    if (a == null || id == null) return null;
    for (final DayAvailabilityModel d in a.days) {
      for (final TimeSlotModel s in d.slots) {
        if (s.id == id && s.isAvailable) return s;
      }
    }
    return null;
  }

  void _pickService(ServiceModel s) {
    if (s.id == _service.id) return;
    HapticFeedback.selectionClick();
    setState(() {
      _service = s;
      _slotId = null;
      if (!s.atHome) _atHome = false;
    });
    _load();
  }

  void _pickDay(int i) {
    if (i == _day) return;
    HapticFeedback.selectionClick();
    setState(() {
      _direction = i > _day ? 1 : -1;
      _day = i;
      _slotId = null;
    });
  }

  void _pickSlot(TimeSlotModel s) {
    HapticFeedback.selectionClick();
    setState(() => _slotId = s.id);
  }

  /// The next free time after a closed or fully booked day.
  (int, TimeSlotModel)? get _nextFree {
    final ProviderAvailabilityModel? a = _availability;
    if (a == null) return null;
    for (int i = _day + 1; i < a.days.length; i++) {
      for (final TimeSlotModel s in a.days[i].sortedSlots) {
        if (s.isAvailable) return (i, s);
      }
    }
    return null;
  }

  void _continue() {
    final ProviderAvailabilityModel? a = _availability;
    final TimeSlotModel? slot = _findSlot(a, _slotId);
    if (a == null || slot == null) return;
    Navigator.of(context).pop(
      BookingDraftModel(
        service: _service,
        provider: widget.provider,
        date: a.days[_day].date,
        slot: slot,
        partySize: _party,
        homeAddress: _atHome ? _address.text.trim() : null,
        homeLat: _atHome ? _spot?.lat : null,
        homeLng: _atHome ? _spot?.lng : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ProviderAvailabilityModel? a = _availability;
    final TimeSlotModel? picked = _findSlot(a, _slotId);
    final double bottom = MediaQuery.paddingOf(context).bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: ColoredBox(
        color: AppColors.surface,
        child: Stack(
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    width: 36,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDADADA),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 16, 4),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Choose a time',
                            style: AppTypography.titleMedium.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Close',
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: () => Navigator.of(context).pop(),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(
                              color: Color(0xFFF2F2F2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(BotaIcons.x, size: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(0, 8, 0, bottom + 110),
                    children: <Widget>[
                      const _Label('Service'),
                      _ServiceChips(
                        services: widget.services,
                        selected: _service,
                        onPick: _pickService,
                      ),
                      const _Label('People'),
                      _PartyStepper(party: _party, onChanged: _setParty),
                      if (_service.atHome) ...<Widget>[
                        const _Label('Where'),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              InkPill(
                                label: 'At ${widget.provider.name}',
                                selected: !_atHome,
                                onTap: () => setState(() => _atHome = false),
                              ),
                              InkPill(
                                label: widget.provider.homeFeeETB > 0
                                    ? 'At my place (+${formatEtb(widget.provider.homeFeeETB)})'
                                    : 'At my place',
                                selected: _atHome,
                                onTap: () => setState(() => _atHome = true),
                              ),
                            ],
                          ),
                        ),
                        if (_atHome)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                TextField(
                                  controller: _address,
                                  textInputAction: TextInputAction.done,
                                  decoration: botaInput(
                                    label: 'Address',
                                    hint: 'Bole, behind Edna Mall, blue gate',
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: _useMyLocation,
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.textPrimary,
                                    ),
                                    icon: Icon(
                                      _spot == null
                                          ? BotaIcons.navigationArrowFill
                                          : BotaIcons.checkCircleFill,
                                      size: 16,
                                    ),
                                    label: Text(
                                      _spot == null
                                          ? 'Use my location'
                                          : 'Location pinned',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      if (_error != null)
                        _Problem(message: _error!, onRetry: _load)
                      else if (a == null)
                        const _Loading()
                      else if (a.days.isEmpty)
                        const _Note(
                          'This business has no times open yet. '
                          'Try again later or call them.',
                        )
                      else ...<Widget>[
                        _Label(
                          _monthYear(a.days[_day].date),
                          trailing: _dayLong(a.days[_day].date),
                        ),
                        _DayStrip(
                          days: a.days,
                          selected: _day,
                          onPick: _pickDay,
                        ),
                        AnimatedSwitcher(
                          duration: Duration(
                            milliseconds: AppMotion.reduceMotionOf(context)
                                ? 0
                                : 260,
                          ),
                          switchInCurve: AppMotion.emDec,
                          transitionBuilder:
                              (Widget child, Animation<double> anim) {
                                final bool incoming =
                                    child.key == ValueKey<String>('d$_day');
                                final double from = incoming
                                    ? 0.25 * _direction
                                    : -0.25 * _direction;
                                return FadeTransition(
                                  opacity: anim,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: Offset(from, 0),
                                      end: Offset.zero,
                                    ).animate(anim),
                                    child: child,
                                  ),
                                );
                              },
                          layoutBuilder: (Widget? current, List<Widget> old) =>
                              Stack(
                                alignment: Alignment.topCenter,
                                children: <Widget>[...old, ?current],
                              ),
                          child: KeyedSubtree(
                            key: ValueKey<String>('d$_day'),
                            child: _DayTimes(
                              day: a.days[_day],
                              selectedId: _slotId,
                              onPick: _pickSlot,
                              nextFree: _nextFree,
                              onJump: (int i, TimeSlotModel s) {
                                _pickDay(i);
                                setState(() => _slotId = s.id);
                              },
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: bottom + 14,
              child: _SummaryBar(
                title: picked == null
                    ? 'Pick a time'
                    : '${_dayShort(a!.days[_day].date)}, ${picked.formattedTime}',
                subtitle:
                    '${_service.name}${_party > 1 ? ' × $_party' : ''} · '
                    '${_service.formattedDuration} · '
                    '${formatEtb(_service.priceETB * _party + (_atHome ? widget.provider.homeFeeETB : 0))}',
                onContinue: picked == null || !_whereReady ? null : _continue,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Labels and small states ──────────────────────────────────────────────────

/// "People: − 3 +", for a bride and her party or a family.
class _PartyStepper extends StatelessWidget {
  const _PartyStepper({required this.party, required this.onChanged});

  final int party;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(
            party == 1 ? 'Just me' : '$party people, at the same time',
            style: AppTypography.bodyLarge,
          ),
        ),
        _Round(
          icon: BotaIcons.minusFill,
          label: 'Fewer people',
          onTap: party > 1 ? () => onChanged(party - 1) : null,
        ),
        SizedBox(
          width: 40,
          child: Text(
            '$party',
            textAlign: TextAlign.center,
            style: AppTypography.titleMedium.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _Round(
          icon: BotaIcons.plus,
          label: 'More people',
          onTap: party < 10 ? () => onChanged(party + 1) : null,
        ),
      ],
    ),
  );
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: onTap == null ? AppColors.border : AppColors.borderStrong,
          ),
        ),
        child: Icon(
          icon,
          size: 16,
          color: onTap == null
              ? AppColors.textPlaceholder
              : AppColors.textPrimary,
        ),
      ),
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              text,
              style: AppTypography.titleSmall.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (trailing != null)
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                trailing!,
                key: ValueKey<String>(trailing!),
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
    child: Text(
      text,
      style: AppTypography.bodyMedium.copyWith(color: AppColors.textSecondary),
    ),
  );
}

class _Problem extends StatelessWidget {
  const _Problem({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(message, style: AppTypography.bodyMedium),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ShimmerSkeleton.line(width: 140, height: 16),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            for (int i = 0; i < 5; i++) ...<Widget>[
              ShimmerSkeleton.block(width: 56, height: 66),
              const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: 20),
        for (int r = 0; r < 3; r++) ...<Widget>[
          Row(
            children: <Widget>[
              for (int i = 0; i < 4; i++) ...<Widget>[
                Expanded(child: ShimmerSkeleton.block(height: 44)),
                if (i < 3) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 8),
        ],
      ],
    ),
  );
}

// ── Service chips ────────────────────────────────────────────────────────────

class _ServiceChips extends StatelessWidget {
  const _ServiceChips({
    required this.services,
    required this.selected,
    required this.onPick,
  });

  final List<ServiceModel> services;
  final ServiceModel selected;
  final ValueChanged<ServiceModel> onPick;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: services.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int i) {
          final ServiceModel s = services[i];
          final bool on = s.id == selected.id;
          return Semantics(
            button: true,
            selected: on,
            label: '${s.name}, ${s.formattedDuration}, ${s.formattedPrice}',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => onPick(s),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  color: on ? const Color(0xFFF7F7F7) : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: on ? AppColors.textPrimary : const Color(0xFFDDDDDD),
                    width: on ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      s.name,
                      style: AppTypography.labelLarge.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${s.formattedDuration} · ${s.formattedPrice}',
                      style: AppTypography.labelMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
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

// ── Day strip ────────────────────────────────────────────────────────────────

class _DayStrip extends StatelessWidget {
  const _DayStrip({
    required this.days,
    required this.selected,
    required this.onPick,
  });

  final List<DayAvailabilityModel> days;
  final int selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 66,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int i) {
          final DayAvailabilityModel d = days[i];
          final bool on = i == selected;
          final bool closed = d.isClosed;
          final String top = d.isToday
              ? 'Today'
              : (closed ? 'Closed' : _wd(d.date));
          final Color ink = on
              ? Colors.white
              : (closed ? AppColors.textPlaceholder : AppColors.textPrimary);
          return Semantics(
            button: true,
            selected: on,
            label:
                '${_dayLong(d.date)}${closed ? ', closed' : (d.availableCount == 0 ? ', fully booked' : '')}',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => onPick(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: AppMotion.std,
                width: 58,
                decoration: BoxDecoration(
                  color: on ? AppColors.textPrimary : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: on
                        ? AppColors.textPrimary
                        : (closed
                              ? const Color(0xFFEFEFEF)
                              : const Color(0xFFE2E2E2)),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      top,
                      style: AppTypography.labelMedium.copyWith(
                        fontSize: 11,
                        color: on ? Colors.white70 : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${d.date.day}',
                      style: AppTypography.titleMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: ink,
                        decoration: closed && !on
                            ? TextDecoration.lineThrough
                            : null,
                        decorationColor: AppColors.textPlaceholder,
                      ),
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

// ── Times of one day ─────────────────────────────────────────────────────────

class _DayTimes extends StatelessWidget {
  const _DayTimes({
    required this.day,
    required this.selectedId,
    required this.onPick,
    required this.nextFree,
    required this.onJump,
  });

  final DayAvailabilityModel day;
  final String? selectedId;
  final ValueChanged<TimeSlotModel> onPick;
  final (int, TimeSlotModel)? nextFree;
  final void Function(int day, TimeSlotModel slot) onJump;

  @override
  Widget build(BuildContext context) {
    final List<TimeSlotModel> free = day.sortedSlots
        .where((TimeSlotModel s) => s.isAvailable)
        .toList();
    if (free.isEmpty) {
      final (int, TimeSlotModel)? next = nextFree;
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              day.isClosed
                  ? 'Closed on this day.'
                  : 'Fully booked on this day.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (next != null) ...<Widget>[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => onJump(next.$1, next.$2),
                child: Text(
                  'Next free: ${_dayShort(_dateOf(next.$2, day))}, '
                  '${next.$2.formattedTime}',
                ),
              ),
            ],
          ],
        ),
      );
    }
    final List<(String, List<TimeSlotModel>)> groups =
        <(String, List<TimeSlotModel>)>[
          ('Morning', free.where((TimeSlotModel s) => s.hour < 12).toList()),
          (
            'Afternoon',
            free
                .where((TimeSlotModel s) => s.hour >= 12 && s.hour < 17)
                .toList(),
          ),
          ('Evening', free.where((TimeSlotModel s) => s.hour >= 17).toList()),
        ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (String name, List<TimeSlotModel> slots) in groups)
            if (slots.isNotEmpty) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 8),
                child: Text(
                  name,
                  style: AppTypography.labelMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints box) {
                  final double w = (box.maxWidth - 3 * 8) / 4;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final TimeSlotModel s in slots)
                        SizedBox(
                          width: w,
                          child: _TimeChip(
                            slot: s,
                            on: s.id == selectedId,
                            onTap: () => onPick(s),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}

/// The date of [slot] when it belongs to another day: slot ids are ISO
/// times from the server, so the id itself carries the date.
DateTime _dateOf(TimeSlotModel slot, DayAvailabilityModel fallback) =>
    DateTime.tryParse(slot.id)?.toLocal() ?? fallback.date;

class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.slot, required this.on, required this.onTap});

  final TimeSlotModel slot;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      label: slot.formattedTime,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppColors.textPrimary : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: on ? AppColors.textPrimary : const Color(0xFFDDDDDD),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              slot.formattedTime,
              style: AppTypography.labelLarge.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: on ? Colors.white : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Summary bar ──────────────────────────────────────────────────────────────

/// Glass bar with the choice so far and Continue. The summary rolls up to
/// the new text each time it changes.
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({
    required this.title,
    required this.subtitle,
    required this.onContinue,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final bool reduce = AppMotion.reduceMotionOf(context);
    return SizedBox(
      height: 76,
      child: GlassSurface(
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: reduce ? 0 : 240),
                    switchInCurve: AppMotion.emDec,
                    transitionBuilder: (Widget c, Animation<double> a) =>
                        FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.5),
                              end: Offset.zero,
                            ).animate(a),
                            child: c,
                          ),
                        ),
                    child: Column(
                      key: ValueKey<String>(title + subtitle),
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleSmall.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.labelMedium.copyWith(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              BotaButton(
                label: 'Continue',
                onPressed: onContinue,
                expand: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Dates in words ───────────────────────────────────────────────────────────

const List<String> _months = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const List<String> _weekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

String _wd(DateTime d) => _weekdays[d.weekday - 1];
String _monthYear(DateTime d) => '${_months[d.month - 1]} ${d.year}';
String _dayShort(DateTime d) =>
    '${_wd(d)} ${d.day} ${_months[d.month - 1].substring(0, 3)}';
String _dayLong(DateTime d) => _dayShort(d);
