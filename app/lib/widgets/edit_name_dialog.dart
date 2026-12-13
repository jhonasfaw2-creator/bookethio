import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/widgets/bota_button.dart';
import '../design_system/widgets/grouped_fields.dart';

/// Opens [EditNameDialog] as a sheet over the You tab. Pops with the
/// trimmed name, or null.
Future<String?> showEditNameSheet(
  BuildContext context, {
  required String initialName,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.surface,
  barrierColor: AppColors.backdrop,
  builder: (_) => EditNameDialog(initialName: initialName),
);

/// Asks for a new display name, in the same grouped field as the sign-in
/// name screen. Closes with the trimmed name. Enforces the server's rule
/// (2–60 characters) before sending.
class EditNameDialog extends StatefulWidget {
  const EditNameDialog({super.key, required this.initialName});

  final String initialName;

  @override
  State<EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<EditNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  final FocusNode _focus = FocusNode();
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      if (_error != null) setState(() => _error = null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _save() {
    final String name = _controller.text.trim();
    if (name.length < 2 || name.length > 60) {
      setState(() => _error = 'Use 2 to 60 characters.');
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            'Edit name',
            style: AppTypography.titleLarge.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Businesses see this name when you book.',
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 18),
        GroupedFields(
          errorText: _error,
          fields: <GroupedField>[
            GroupedField(
              label: 'Your name',
              controller: _controller,
              focusNode: _focus,
              textInputAction: TextInputAction.done,
              autofillHints: const <String>[AutofillHints.name],
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
        const SizedBox(height: 20),
        BotaButton(label: 'Save', onPressed: _save),
      ],
    ),
  );
}
