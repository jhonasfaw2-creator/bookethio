import 'package:flutter/material.dart';

import '../screens/auth/welcome_screen.dart';
import '../widgets/app_page_route.dart';
import '../widgets/delete_account_dialog.dart';
import 'api_client.dart';
import 'auth_service.dart';

/// Asks for confirmation, deletes the account, and returns to the welcome
/// screen. If the server refuses, the person stays signed in and is told why.
Future<void> confirmAndDeleteAccount(
  BuildContext context, {
  required bool ownsBusiness,
}) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => DeleteAccountDialog(ownsBusiness: ownsBusiness),
  );
  if (confirmed != true) return;
  try {
    await AuthService.instance.deleteAccount();
  } on ApiException catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(error.message)));
    return;
  }
  navigator.pushAndRemoveUntil(
    AppPageRoute<void>(builder: (_) => const WelcomeScreen()),
    (Route<dynamic> route) => false,
  );
  messenger.showSnackBar(
    const SnackBar(content: Text('Your account has been deleted.')),
  );
}
