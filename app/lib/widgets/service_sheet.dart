import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/grouped_fields.dart';
import 'settings_parts.dart';

/// What the service sheet hands back: a new or changed service, or
/// [delete] when the business removes it.
@immutable
class ServiceDraft {
  const ServiceDraft({
    required this.name,
    required this.minutes,
    required this.priceETB,
    this.premium = false,
    this.included = const <String>[],
    this.delete = false,
    this.atHome = false,
  });

  /// Also done at the customer's place.
  final bool atHome;

  final String name;
  final int minutes;
  final double priceETB;
  final bool premium;
  final List<String> included;
  final bool delete;
}

/// The one sheet for adding or editing a service, used at sign-up and on
/// the Business tab: name and price in the grouped outline, how long it
/// takes as pills, and a Premium switch that opens "What's included".
///
/// The body scrolls inside the space the keyboard leaves and Save stays
/// pinned above the keyboard, so nothing being typed is ever hidden
/// (Material: "bottom sheets ... should not be obscured by the keyboard").
Future<ServiceDraft?> showServiceSheet(
  BuildContext context, {
  ServiceDraft? initial,
  bool canDelete = false,
}) => showModalBottomSheet<ServiceDraft>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.surface,
  barrierColor: AppColors.backdrop,
  builder: (_) => ServiceSheet(initial: initial, canDelete: canDelete),
);

/// Durations offered as pills; an existing service's own length is added.
const List<int> kServiceMinutes = <int>[15, 30, 45, 60, 90, 120, 180];

/// Up to this many "included" items, as the server allows.
const int kMaxIncluded = 10;

String minutesLabel(int m) {
  if (m < 60) return '$m min';
  final int h = m ~/ 60;
  final int r = m % 60;
  return r == 0 ? '$h h' : '$h h $r';
}

class ServiceSheet extends StatefulWidget {
  const ServiceSheet({super.key, this.initial, this.canDelete = false});

  final ServiceDraft? initial;
  final bool canDelete;

  @override
  State<ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends State<ServiceSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name,
  );
  late final TextEditingController _price = TextEditingController(
    text: widget.initial?.priceETB.toStringAsFixed(0),
  );
  final TextEditingController _item = TextEditingController();
  final FocusNode _itemFocus = FocusNode();
  late int _minutes = widget.initial?.minutes ?? 30;
  late bool _premium = widget.initial?.premium ?? false;
  late bool _atHome = widget.initial?.atHome ?? false;
  late final List<String> _included = List<String>.of(
    widget.initial?.included ?? const <String>[],
  );

  @override
  void initState() {
    super.initState();
    _item.addListener(_splitOnComma);
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _item.dispose();
    _itemFocus.dispose();
    super.dispose();
  }

  /// Typing a comma adds what came before it, so a pasted list works too.
  void _splitOnComma() {
    final String text = _item.text;
    if (!text.contains(',')) return;
    final List<String> parts = text.split(',');
    for (final String p in parts.take(parts.length - 1)) {
      _add(p);
    }
    _item.value = TextEditingValue(
      text: parts.last,
      selection: TextSelection.collapsed(offset: parts.last.length),
    );
  }

  void _add(String raw) {
    String s = raw.trim();
    if (s.isEmpty || _included.length >= kMaxIncluded) return;
    if (s.length > 60) s = s.substring(0, 60);
    s = s[0].toUpperCase() + s.substring(1);
    if (_included.contains(s)) return;
    HapticFeedback.selectionClick();
    setState(() => _included.add(s));
  }

  void _submitItem() {
    _add(_item.text);
    _item.clear();
    _itemFocus.requestFocus();
  }

  ServiceDraft? get _draft {
    final double? price = double.tryParse(_price.text);
    final String name = _name.text.trim();
    // Whatever is still typed in the box counts as an item.
    final List<String> items = <String>[
      ..._included,
      if (_item.text.trim().isNotEmpty) _item.text.trim(),
    ];
    if (name.isEmpty || price == null) return null;
    if (_premium && items.isEmpty) return null;
    return ServiceDraft(
      name: name,
      minutes: _minutes,
      priceETB: price,
      premium: _premium,
      included: _premium ? items : const <String>[],
      atHome: _atHome,
    );
  }

  Future<void> _confirmDelete() async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Delete ${widget.initial!.name}?'),
        content: const Text(
          'Customers can no longer book it. Bookings already made stay.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if ((yes ?? false) && mounted) {
      final ServiceDraft i = widget.initial!;
      Navigator.of(context).pop(
        ServiceDraft(
          name: i.name,
          minutes: i.minutes,
          priceETB: i.priceETB,
          delete: true,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Duration d = AppMotion.durationOf(
      context,
      const Duration(milliseconds: 240),
    );
    final List<int> durations = <int>{...kServiceMinutes, _minutes}.toList()
      ..sort();
    final bool editing = widget.initial != null;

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
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Semantics(
                header: true,
                child: Text(
                  editing ? 'Edit service' : 'New service',
                  style: AppTypography.titleLarge.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    GroupedFields(
                      fields: <GroupedField>[
                        GroupedField(
                          label: 'Name',
                          controller: _name,
                          hint: 'Haircut',
                          textInputAction: TextInputAction.next,
                        ),
                        GroupedField(
                          label: 'Price',
                          controller: _price,
                          prefix: 'ETB',
                          hint: '300',
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'Takes',
                      style: AppTypography.labelLarge.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final int m in durations)
                          _Pill(
                            label: minutesLabel(m),
                            selected: _minutes == m,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _minutes = m);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Divider(height: 1, color: AppColors.border),
                    SettingsRow(
                      icon: BotaIcons.mapPinFill,
                      title: "Also at the customer's place",
                      value: 'A home visit, with your travel fee',
                      onTap: () => setState(() => _atHome = !_atHome),
                      trailing: Switch(
                        value: _atHome,
                        onChanged: (bool v) => setState(() => _atHome = v),
                      ),
                    ),
                    _PremiumSwitch(
                      value: _premium,
                      onChanged: (bool v) {
                        HapticFeedback.selectionClick();
                        setState(() => _premium = v);
                        if (v && _included.isEmpty) _itemFocus.requestFocus();
                      },
                    ),
                    AnimatedSize(
                      duration: d,
                      curve: AppMotion.std,
                      alignment: Alignment.topCenter,
                      child: _premium
                          ? _IncludedEditor(
                              items: _included,
                              controller: _item,
                              focusNode: _itemFocus,
                              onSubmit: _submitItem,
                              onRemove: (String s) =>
                                  setState(() => _included.remove(s)),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                    if (editing && widget.canDelete) ...<Widget>[
                      const SizedBox(height: 18),
                      Center(
                        child: TextButton.icon(
                          onPressed: _confirmDelete,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.error,
                          ),
                          icon: const Icon(BotaIcons.trashFill, size: 18),
                          label: const Text('Delete service'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: ListenableBuilder(
                listenable: Listenable.merge(<Listenable>[
                  _name,
                  _price,
                  _item,
                ]),
                builder: (_, _) {
                  final ServiceDraft? draft = _draft;
                  return BotaButton(
                    label: editing ? 'Save' : 'Add service',
                    onPressed: draft == null
                        ? null
                        : () => Navigator.of(context).pop(draft),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A choice pill: ink when chosen (choices are ink; violet is the button).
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
      child: AnimatedContainer(
        duration: AppMotion.durationOf(
          context,
          const Duration(milliseconds: 180),
        ),
        curve: AppMotion.std,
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

class _PremiumSwitch extends StatelessWidget {
  const _PremiumSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => onChanged(!value),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.textPrimary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              BotaIcons.sparkleFill,
              size: 20,
              color: AppColors.onPrimary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Premium',
                  style: AppTypography.bodyLarge.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  "Shown on its own dark card, with what's included",
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    ),
  );
}

/// "What's included": one box, each item becomes a chip on Done or a
/// comma; chips are removed with their ×.
class _IncludedEditor extends StatelessWidget {
  const _IncludedEditor({
    required this.items,
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    required this.onRemove,
  });

  final List<String> items;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      if (items.isNotEmpty) ...<Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final String s in items)
              Semantics(
                label: s,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          s,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.labelLarge.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      InkResponse(
                        onTap: () => onRemove(s),
                        radius: 16,
                        child: Semantics(
                          button: true,
                          label: 'Remove $s',
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              BotaIcons.x,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
      if (items.length < kMaxIncluded)
        GroupedFields(
          fields: <GroupedField>[
            GroupedField(
              label: "What's included",
              controller: controller,
              focusNode: focusNode,
              hint: items.isEmpty ? 'Hot towel' : 'Add another',
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmit(),
            ),
          ],
        ),
      const SizedBox(height: 6),
      Text(
        'Press done after each one.',
        style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
      ),
    ],
  );
}
