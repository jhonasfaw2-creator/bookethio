import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';

/// Confirms deleting the account (Apple App Review 5.1.1(v)). Closes with
/// `true` only after the person types DELETE — the same guard GitHub uses
/// before deleting a repository — so a stray tap can't erase an account.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key, this.ownsBusiness = false});

  /// Adds the line about the business being taken off BookEthio.
  final bool ownsBusiness;

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final TextEditingController _controller = TextEditingController();

  bool get _confirmed => _controller.text.trim().toUpperCase() == 'DELETE';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete your account?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Your name, phone number and photo will be erased and you will '
              'be signed out. Your upcoming bookings will be cancelled. '
              'This cannot be undone.',
            ),
            if (widget.ownsBusiness) ...<Widget>[
              const SizedBox(height: 8),
              const Text(
                'Your business will be removed from BookEthio, and customers '
                'with upcoming visits will be told.',
              ),
            ],
            const SizedBox(height: 16),
            const Text('Type DELETE to confirm.'),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(hintText: 'DELETE'),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          onPressed: _confirmed ? () => Navigator.of(context).pop(true) : null,
          child: const Text('Delete account'),
        ),
      ],
    );
  }
}
