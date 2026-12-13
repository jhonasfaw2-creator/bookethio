import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/grouped_fields.dart';
import '../models/provider_models.dart';
import '../models/service_model.dart' show formatEtb;

/// What the walk-in sheet hands back.
@immutable
class WalkInDraft {
  const WalkInDraft({
    required this.serviceId,
    this.startsAt,
    this.name,
    this.phone,
  });

  final String serviceId;

  /// Null means now.
  final DateTime? startsAt;
  final String? name;
  final String? phone;
}

/// Someone at the counter: which service, now or later today, and a name
/// or number if they want reminders. Pops with a [WalkInDraft], or null.
Future<WalkInDraft?> showWalkInSheet(
  BuildContext context, {
  required List<ProviderServiceModel> services,
  DateTime Function()? clock,
}) => showModalBottomSheet<WalkInDraft>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.surface,
  barrierColor: AppColors.backdrop,
  builder: (_) => WalkInSheet(services: services, clock: clock),
);

class WalkInSheet extends StatefulWidget {
  const WalkInSheet({super.key, required this.services, this.clock});

  final List<ProviderServiceModel> services;
  final DateTime Function()? clock;

  @override
  State<WalkInSheet> createState() => _WalkInSheetState();
}

class _WalkInSheetState extends State<WalkInSheet> {
  late final List<ProviderServiceModel> _offered = widget.services
      .where((s) => s.isActive)
      .toList();
  late String? _serviceId = _offered.length == 1 ? _offered.first.id : null;

  /// Minutes from now; 0 is now.
  int _inMinutes = 0;
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();

  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  /// Now, then the next whole half-hours still today.
  List<int> get _starts {
    final DateTime now = _now;
    final DateTime base = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute < 30 ? 30 : 60,
    );
    final List<int> out = <int>[0];
    for (int i = 0; i < 6; i++) {
      final DateTime t = base.add(Duration(minutes: 30 * i));
      if (t.day != now.day) break;
      out.add(t.difference(now).inMinutes);
    }
    return out;
  }

  String _label(int minutes) {
    if (minutes == 0) return 'Now';
    final DateTime t = _now.add(Duration(minutes: minutes));
    final int h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final String m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  void _add() {
    final String name = _name.text.trim();
    final String phone = _phone.text.trim();
    Navigator.of(context).pop(
      WalkInDraft(
        serviceId: _serviceId!,
        startsAt: _inMinutes == 0
            ? null
            : _now.add(Duration(minutes: _inMinutes)),
        name: name.isEmpty ? null : name,
        phone: phone.isEmpty ? null : phone,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<int> starts = _starts;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 2),
              child: Text(
                'Walk-in',
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Their seat is kept so nobody books it online.',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _Label('Service'),
                    if (_offered.isEmpty)
                      Text(
                        'Add a service first in Business › Services.',
                        style: AppTypography.bodyMedium,
                      ),
                    for (final ProviderServiceModel s in _offered)
                      _ServiceRow(
                        service: s,
                        selected: _serviceId == s.id,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _serviceId = s.id);
                        },
                      ),
                    const SizedBox(height: 14),
                    _Label('When'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final int m in starts)
                          _Pill(
                            label: _label(m),
                            selected: _inMinutes == m,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _inMinutes = m);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _Label('Name and number (optional)'),
                    GroupedFields(
                      fields: <GroupedField>[
                        GroupedField(
                          label: 'Name',
                          controller: _name,
                          hint: 'Walk-in',
                          textInputAction: TextInputAction.next,
                        ),
                        GroupedField(
                          label: 'Phone, for a reminder',
                          controller: _phone,
                          hint: '09…',
                          keyboardType: TextInputType.phone,
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9+ ]'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: BotaButton(
                label: _inMinutes == 0 ? 'Start now' : 'Add walk-in',
                onPressed: _serviceId == null ? null : _add,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: AppTypography.labelLarge.copyWith(color: AppColors.textSecondary),
    ),
  );
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.service,
    required this.selected,
    required this.onTap,
  });

  final ProviderServiceModel service;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? AppColors.textPrimary : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    service.name,
                    style: AppTypography.bodyLarge.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${service.durationMinutes} min · ${formatEtb(service.priceETB)}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.textPrimary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.textPrimary : AppColors.borderStrong,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.labelLarge.copyWith(
            color: selected ? AppColors.onPrimary : AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}
