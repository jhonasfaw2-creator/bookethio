import 'package:flutter/material.dart';

import '../models/auth_models.dart';
import '../screens/auth/phone_entry_screen.dart';
import '../screens/auth/profile_setup_screen.dart';
import '../widgets/app_page_route.dart';
import 'auth_service.dart';

/// Whether someone is signed in with a finished account (a name).
bool get isSignedIn {
  final AuthSession? session = AuthService.instance.session;
  return session != null && !session.isNewUser;
}

/// Asks for sign-in right where the person is, and comes back there.
///
/// Phone, code, and for a new account only the name: the most anyone is
/// asked, and only when an action needs an account (booking, bookings,
/// notifications). Resolves true once signed in, false if they backed out.
Future<bool> requireSignIn(BuildContext context, {String? reason}) async {
  if (isSignedIn) return true;
  final AuthSession? half = AuthService.instance.session;
  final NavigatorState navigator = Navigator.of(context);
  late final Route<bool> route;

  /// Closes every sign-in screen and answers true.
  void done() {
    navigator.popUntil((Route<dynamic> r) => r == route);
    navigator.pop(true);
  }

  route = AppPageRoute<bool>(
    builder: (_) => half != null
        // Code confirmed earlier but the name never given: ask only that.
        ? ProfileSetupScreen(
            phoneE164: half.phoneNumber,
            accountType: AccountType.customer,
            onDone: done,
          )
        : PhoneEntryScreen(reason: reason, onSignedIn: done),
  );
  return await navigator.push(route) ?? false;
}
