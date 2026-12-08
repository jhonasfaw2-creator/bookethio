import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/category_model.dart';
import '../models/provider_models.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/customer_api.dart';

/// Values collected by the business-details form.
@immutable
class BusinessEditDraft {
  const BusinessEditDraft({
    required this.businessName,
    required this.categoryId,
    required this.phone,
    required this.location,
    required this.description,
    required this.openTime,
    required this.closeTime,
  });

  final String businessName;
  final String categoryId;
  final String phone;
  final String location;
  final String description;
  final int openTime;
  final int closeTime;
}

/// Values collected by the availability form.
@immutable
class AvailabilityDraft {
  const AvailabilityDraft({
    required this.workingHours,
    required this.daysOff,
    required this.openTime,
    required this.closeTime,
  });

  /// Ready-to-send `workingHours` entries, one per selected weekday.
  final List<Map<String, dynamic>> workingHours;

  /// Ready-to-send `daysOff` entries (`YYYY-MM-DD` dates).
  final List<Map<String, dynamic>> daysOff;

  /// The single opening/closing pair applied to every selected day.
  final TimeOfDay openTime;
  final TimeOfDay closeTime;
}

// ── Business details sheet ─────────────────────────────────────────────────

/// Opens the \"Edit business\" sheet. [onSave] performs the PATCH and returns
/// the updated business; any [ApiException] is surfaced inside the sheet.
Future<ProviderBusinessModel?> showEditBusinessSheet(
  BuildContext context, {
  required ProviderBusinessModel business,
  required Future<ProviderBusinessModel> Function(BusinessEditDraft draft)
      onSave,
}) {
  return showModalBottomSheet<ProviderBusinessModel>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.backdrop,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (BuildContext context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _EditBusinessSheet(business: business, onSave: onSave),
    ),
  );
}

class _EditBusinessSheet extends StatefulWidget {
  const _EditBusinessSheet({required this.business, required this.onSave});

  final ProviderBusinessModel business;
  final Future<ProviderBusinessModel> Function(BusinessEditDraft draft) onSave;

  @override
  State<_EditBusinessSheet> createState() => _EditBusinessSheetState();
}

class _EditBusinessSheetState extends State<_EditBusinessSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _location;
  late final TextEditingController _description;
  late final Future<List<CategoryModel>> _categories;
  late String? _categoryId;
  late int _openHour;
  late int _closeHour;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ProviderBusinessModel business = widget.business;
    _name = TextEditingController(text: business.name);
    _phone = TextEditingController(text: business.phone ?? '');
    _location = TextEditingController(text: business.area);
    _description = TextEditingController(text: business.description ?? '');
    _categoryId = business.category.id;
    _openHour = business.openTime;
    _closeHour = business.closeTime;
    _categories = CustomerApi.instance.listCategories();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _location.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final String? phone =
        AuthService.normalizeEthiopianPhone(_phone.text.trim());
    if (phone == null) {
      setState(() => _error = 'Enter a valid Ethiopian phone number.');
      return;
    }

    final BusinessEditDraft draft = BusinessEditDraft(
      businessName: _name.text.trim(),
      categoryId: _categoryId ?? widget.business.category.id,
      phone: phone,
      location: _location.text.trim(),
      description: _description.text.trim(),
      openTime: _openHour,
      closeTime: _closeHour,
    );

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final ProviderBusinessModel updated = await widget.onSave(draft);
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
      _showError(e.message);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: (media.size.height - media.viewInsets.bottom) * 0.9,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const _SheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Edit business', style: AppTypography.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Update the details customers see when they find you.',
                  style: AppTypography.bodySmall,
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const _FieldLabel('Business name'),
                    TextFormField(
                      controller: _name,
                      textInputAction: TextInputAction.next,
                      decoration:
                          const InputDecoration(hintText: 'e.g. Master Cut'),
                      validator: (String? value) {
                        final String name = (value ?? '').trim();
                        if (name.isEmpty) return 'Enter a business name';
                        if (name.length < 2) return 'At least 2 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    const _FieldLabel('Category'),
                    FutureBuilder<List<CategoryModel>>(
                      future: _categories,
                      builder: (BuildContext context,
                          AsyncSnapshot<List<CategoryModel>> snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const _InlineLoader();
                        }
                        if (snapshot.hasError) {
                          return Text(
                            'Could not load categories. Close and try again.',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.error,
                            ),
                          );
                        }
                        final List<CategoryModel> categories =
                            snapshot.data ?? const <CategoryModel>[];
                        final Set<String> ids = <String>{
                          for (final CategoryModel category in categories)
                            category.id,
                        };
                        final String? selected = ids.contains(_categoryId)
                            ? _categoryId
                            : null;
                        return DropdownButtonFormField<String>(
                          initialValue: selected,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            hintText: 'Select category',
                          ),
                          items: <DropdownMenuItem<String>>[
                            for (final CategoryModel category in categories)
                              DropdownMenuItem<String>(
                                value: category.id,
                                child: Text(category.titleEn),
                              ),
                          ],
                          onChanged: (String? value) =>
                              setState(() => _categoryId = value),
                          validator: (String? value) =>
                              value == null ? 'Choose a category' : null,
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    const _FieldLabel('Phone'),
                    TextFormField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: '9XX XXX XXX or +2519XXXXXXXX',
                      ),
                      validator: (String? value) =>
                          AuthService.normalizeEthiopianPhone(value ?? '') ==
                                  null
                              ? 'Enter a valid Ethiopian phone'
                              : null,
                    ),
                    const SizedBox(height: 16),
                    const _FieldLabel('Location'),
                    TextFormField(
                      controller: _location,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'e.g. Bole, Addis Ababa',
                      ),
                      validator: (String? value) =>
                          (value ?? '').trim().length < 2
                              ? 'Enter a location'
                              : null,
                    ),
                    const SizedBox(height: 16),
                    const _FieldLabel('Description'),
                    TextFormField(
                      controller: _description,
                      maxLines: 4,
                      maxLength: 2000,
                      decoration: const InputDecoration(
                        hintText:
                            'Describe your services, experience, and facilities...',
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: _HourDropdown(
                            label: 'Opening hour',
                            value: _openHour,
                            onChanged: (int hour) =>
                                setState(() => _openHour = hour),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _HourDropdown(
                            label: 'Closing hour',
                            value: _closeHour,
                            onChanged: (int hour) =>
                                setState(() => _closeHour = hour),
                          ),
                        ),
                      ],
                    ),
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: 16),
                      _ErrorBanner(message: _error!),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const _ButtonLoader()
                    : const Text('Save changes'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Availability sheet ─────────────────────────────────────────────────────

/// Opens the \"Opening hours\" sheet. [availability] is the raw
/// `GET /providers/me/availability` payload; [onSave] performs the PUT.
Future<bool?> showEditAvailabilitySheet(
  BuildContext context, {
  required Map<String, dynamic> availability,
  required Future<void> Function(AvailabilityDraft draft) onSave,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.backdrop,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (BuildContext context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _EditAvailabilitySheet(
        availability: availability,
        onSave: onSave,
      ),
    ),
  );
}

class _EditAvailabilitySheet extends StatefulWidget {
  const _EditAvailabilitySheet({
    required this.availability,
    required this.onSave,
  });

  final Map<String, dynamic> availability;
  final Future<void> Function(AvailabilityDraft draft) onSave;

  @override
  State<_EditAvailabilitySheet> createState() => _EditAvailabilitySheetState();
}

class _EditAvailabilitySheetState extends State<_EditAvailabilitySheet> {
  late Set<int> _selectedDays;
  late TimeOfDay _openTime;
  late TimeOfDay _closeTime;
  late bool _breakEnabled;
  late TimeOfDay _breakStart;
  late TimeOfDay _breakEnd;
  late List<_DayOff> _daysOff;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();

    final Map<int, Map<String, dynamic>> byDay =
        <int, Map<String, dynamic>>{};
    final List<dynamic> rawHours =
        (widget.availability['workingHours'] as List<dynamic>?) ??
            const <dynamic>[];
    for (final dynamic raw in rawHours) {
      if (raw is Map) {
        final Map<String, dynamic> entry = Map<String, dynamic>.from(raw);
        final dynamic day = entry['dayOfWeek'];
        if (day is int) byDay[day] = entry;
      }
    }

    _selectedDays = byDay.keys.toSet();
    if (_selectedDays.isEmpty) {
      // New profiles have no rows yet — default to the onboarding week.
      _selectedDays = <int>{1, 2, 3, 4, 5, 6};
    }

    final Map<String, dynamic>? first =
        byDay.isEmpty ? null : byDay.values.first;
    _openTime = _parseHhMm(first?['openTime'], const TimeOfDay(hour: 8, minute: 30));
    _closeTime =
        _parseHhMm(first?['closeTime'], const TimeOfDay(hour: 19, minute: 0));

    Map<String, dynamic>? withBreak;
    for (final Map<String, dynamic> entry in byDay.values) {
      if (entry['breakStart'] != null && entry['breakEnd'] != null) {
        withBreak = entry;
        break;
      }
    }
    _breakEnabled = withBreak != null;
    _breakStart = _parseHhMm(
      withBreak?['breakStart'],
      const TimeOfDay(hour: 13, minute: 0),
    );
    _breakEnd = _parseHhMm(
      withBreak?['breakEnd'],
      const TimeOfDay(hour: 14, minute: 0),
    );

    _daysOff = <_DayOff>[];
    final List<dynamic> rawDaysOff =
        (widget.availability['daysOff'] as List<dynamic>?) ??
            const <dynamic>[];
    for (final dynamic raw in rawDaysOff) {
      if (raw is Map) {
        final Map<String, dynamic> entry = Map<String, dynamic>.from(raw);
        final DateTime? date = _parseDate(entry['date']);
        if (date != null) {
          _daysOff.add(
            _DayOff(date: date, reason: entry['reason'] as String?),
          );
        }
      }
    }
    _daysOff.sort((_DayOff a, _DayOff b) => a.date.compareTo(b.date));
  }

  Future<void> _addDayOff() async {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: today.add(const Duration(days: 1)),
      firstDate: today,
      lastDate: DateTime(today.year + 2),
    );
    if (picked == null || !mounted) return;

    final DateTime date = DateTime(picked.year, picked.month, picked.day);
    if (_daysOff.any((_DayOff entry) => _sameDay(entry.date, date))) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('That date is already a day off.')),
        );
      return;
    }

    setState(() {
      _daysOff = <_DayOff>[..._daysOff, _DayOff(date: date)]
        ..sort((_DayOff a, _DayOff b) => a.date.compareTo(b.date));
    });
  }

  Future<void> _submit() async {
    if (_saving) return;

    final List<int> days = <int>[
      for (final int day in _dayOrder)
        if (_selectedDays.contains(day)) day,
    ];

    final AvailabilityDraft draft = AvailabilityDraft(
      workingHours: <Map<String, dynamic>>[
        for (final int day in days)
          <String, dynamic>{
            'dayOfWeek': day,
            'openTime': _hhmm(_openTime),
            'closeTime': _hhmm(_closeTime),
            'breakStart': _breakEnabled ? _hhmm(_breakStart) : null,
            'breakEnd': _breakEnabled ? _hhmm(_breakEnd) : null,
          },
      ],
      daysOff: <Map<String, dynamic>>[
        for (final _DayOff dayOff in _daysOff)
          <String, dynamic>{
            'date': _dateOnly(dayOff.date),
            if (dayOff.reason != null && dayOff.reason!.isNotEmpty)
              'reason': dayOff.reason,
          },
      ],
      openTime: _openTime,
      closeTime: _closeTime,
    );

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.onSave(draft);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: (media.size.height - media.viewInsets.bottom) * 0.9,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const _SheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Opening hours', style: AppTypography.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'The same hours apply to every selected working day.',
                  style: AppTypography.bodySmall,
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const _FieldLabel('Working days'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final int day in _dayOrder)
                        FilterChip(
                          label: Text(_dayLabels[day]!),
                          selected: _selectedDays.contains(day),
                          selectedColor: AppColors.primary,
                          labelStyle: AppTypography.labelLarge.copyWith(
                            color: _selectedDays.contains(day)
                                ? AppColors.onPrimary
                                : AppColors.textPrimary,
                          ),
                          onSelected: (bool selected) {
                            setState(() {
                              if (selected) {
                                _selectedDays.add(day);
                              } else {
                                _selectedDays.remove(day);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: _TimeField(
                          label: 'Opening time',
                          time: _openTime,
                          onChanged: (TimeOfDay time) =>
                              setState(() => _openTime = time),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _TimeField(
                          label: 'Closing time',
                          time: _closeTime,
                          onChanged: (TimeOfDay time) =>
                              setState(() => _closeTime = time),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Break time', style: AppTypography.titleSmall),
                    subtitle: Text(
                      'Block bookings during a daily break.',
                      style: AppTypography.bodySmall,
                    ),
                    value: _breakEnabled,
                    activeThumbColor: AppColors.primary,
                    onChanged: (bool value) =>
                        setState(() => _breakEnabled = value),
                  ),
                  if (_breakEnabled)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: _TimeField(
                            label: 'Break start',
                            time: _breakStart,
                            onChanged: (TimeOfDay time) =>
                                setState(() => _breakStart = time),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _TimeField(
                            label: 'Break end',
                            time: _breakEnd,
                            onChanged: (TimeOfDay time) =>
                                setState(() => _breakEnd = time),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 20),
                  const _FieldLabel('Days off'),
                  if (_daysOff.isEmpty)
                    Text(
                      'No upcoming days off.',
                      style: AppTypography.bodySmall,
                    )
                  else
                    Column(
                      children: <Widget>[
                        for (final _DayOff dayOff in _daysOff)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.only(left: 12, right: 4),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceAlt,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: <Widget>[
                                const Icon(
                                  Icons.event_busy_outlined,
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _formatDate(dayOff.date),
                                    style: AppTypography.bodyMedium,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Remove day off',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.close,
                                    size: 18,
                                    color: AppColors.error,
                                  ),
                                  onPressed: () => setState(() {
                                    _daysOff = <_DayOff>[
                                      for (final _DayOff entry in _daysOff)
                                        if (entry != dayOff) entry,
                                    ];
                                  }),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _addDayOff,
                    icon: const Icon(Icons.event_available_outlined, size: 18),
                    label: const Text('Add date off'),
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: 16),
                    _ErrorBanner(message: _error!),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const _ButtonLoader()
                    : const Text('Save availability'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Shared widgets & helpers ───────────────────────────────────────────────

const List<int> _dayOrder = <int>[1, 2, 3, 4, 5, 6, 0];

const Map<int, String> _dayLabels = <int, String>{
  1: 'Mon',
  2: 'Tue',
  3: 'Wed',
  4: 'Thu',
  5: 'Fri',
  6: 'Sat',
  0: 'Sun',
};

class _DayOff {
  const _DayOff({required this.date, this.reason});

  final DateTime date;
  final String? reason;
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 4,
        margin: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.borderStrong,
          borderRadius: BorderRadius.circular(999),
        ),
      );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          label,
          style: AppTypography.labelMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      );
}

class _InlineLoader extends StatelessWidget {
  const _InlineLoader();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.primary,
          ),
        ),
      );
}

class _ButtonLoader extends StatelessWidget {
  const _ButtonLoader();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppColors.onPrimary,
        ),
      );
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.errorSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          message,
          style: AppTypography.bodySmall.copyWith(
            color: AppColors.onErrorSoft,
          ),
        ),
      );
}

class _HourDropdown extends StatelessWidget {
  const _HourDropdown({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _FieldLabel(label),
          DropdownButtonFormField<int>(
            initialValue: value,
            isExpanded: true,
            decoration: const InputDecoration(hintText: 'Hour'),
            items: <DropdownMenuItem<int>>[
              for (int hour = 0; hour < 24; hour++)
                DropdownMenuItem<int>(
                  value: hour,
                  child: Text(_hourLabel(hour)),
                ),
            ],
            onChanged: (int? hour) {
              if (hour != null) onChanged(hour);
            },
          ),
        ],
      );
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.time,
    required this.onChanged,
  });

  final String label;
  final TimeOfDay time;
  final ValueChanged<TimeOfDay> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _FieldLabel(label),
          InkWell(
            onTap: () async {
              final TimeOfDay? picked = await showTimePicker(
                context: context,
                initialTime: time,
              );
              if (picked != null) onChanged(picked);
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderStrong),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(_hhmm(time), style: AppTypography.bodyMedium),
                  ),
                  const Icon(
                    Icons.schedule_outlined,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
}

String _hhmm(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

String _hourLabel(int hour) => '${hour.toString().padLeft(2, '0')}:00';

TimeOfDay _parseHhMm(Object? value, TimeOfDay fallback) {
  if (value is! String) return fallback;
  final List<String> parts = value.split(':');
  if (parts.length < 2) return fallback;
  final int? hour = int.tryParse(parts[0]);
  final int? minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return fallback;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return fallback;
  return TimeOfDay(hour: hour, minute: minute);
}

DateTime? _parseDate(Object? value) {
  if (value is! String || value.length < 10) return null;
  final List<String> parts = value.substring(0, 10).split('-');
  if (parts.length != 3) return null;
  final int? year = int.tryParse(parts[0]);
  final int? month = int.tryParse(parts[1]);
  final int? day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return null;
  return DateTime(year, month, day);
}

String _dateOnly(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _formatDate(DateTime date) {
  const List<String> weekdays = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];
  const List<String> months = <String>[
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
  return '${weekdays[date.weekday - 1]}, ${date.day} '
      '${months[date.month - 1]} ${date.year}';
}
