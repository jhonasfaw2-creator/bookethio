import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';
import '../app_motion.dart';
import '../app_typography.dart';

/// One row inside [GroupedFields]: a small label above the value.
class GroupedField {
  const GroupedField({
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.focusNode,
    this.prefix,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final FocusNode? focusNode;

  /// Fixed text before the value, e.g. "+251".
  final String? prefix;
  final ValueChanged<String>? onSubmitted;
}

/// Fields stacked in one rounded outline, the way sign-in and the provider
/// sign-up group them (`.grp` in the prototypes, the Airbnb pattern).
///
/// The outline is 1 px grey with a 14 px radius; rows are at least 60 px with
/// a 12 px label over 16 px text. The focused row gets a 2 px ink ring.
class GroupedFields extends StatelessWidget {
  const GroupedFields({super.key, required this.fields, this.errorText});

  final List<GroupedField> fields;

  /// Shown under the group in red; also turns the outline red.
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final bool hasError = errorText != null;
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < fields.length; i++) {
      if (i > 0) {
        rows.add(
          Container(
            height: 1,
            color: hasError ? AppColors.error : AppColors.borderStrong,
          ),
        );
      }
      rows.add(_FieldRow(field: fields[i]));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: hasError ? AppColors.error : AppColors.borderStrong,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: rows),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 2),
            child: Text(
              errorText!,
              style: AppTypography.bodySmall.copyWith(color: AppColors.error),
            ),
          ),
      ],
    );
  }
}

class _FieldRow extends StatefulWidget {
  const _FieldRow({required this.field});

  final GroupedField field;

  @override
  State<_FieldRow> createState() => _FieldRowState();
}

class _FieldRowState extends State<_FieldRow> {
  FocusNode? _ownNode;
  FocusNode get _node => widget.field.focusNode ?? (_ownNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    _ownNode?.dispose();
    super.dispose();
  }

  void _onFocus() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final GroupedField f = widget.field;
    final bool focused = _node.hasFocus;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _node.requestFocus,
      child: AnimatedContainer(
        duration: AppMotion.durationOf(context, AppMotion.fast),
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: focused ? AppColors.textPrimary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              f.label,
              style: AppTypography.bodySmall.copyWith(
                fontSize: 12,
                height: 16 / 12,
              ),
            ),
            Row(
              children: <Widget>[
                if (f.prefix != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      f.prefix!,
                      style: AppTypography.bodyLarge.copyWith(height: 22 / 16),
                    ),
                  ),
                Expanded(
                  child: TextField(
                    controller: f.controller,
                    focusNode: _node,
                    keyboardType: f.keyboardType,
                    textInputAction: f.textInputAction,
                    autofillHints: f.autofillHints,
                    inputFormatters: f.inputFormatters,
                    onSubmitted: f.onSubmitted,
                    cursorColor: AppColors.textPrimary,
                    style: AppTypography.bodyLarge.copyWith(height: 22 / 16),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      contentPadding: EdgeInsets.zero,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: f.hint,
                      hintStyle: AppTypography.bodyLarge.copyWith(
                        height: 22 / 16,
                        color: AppColors.textPlaceholder,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
