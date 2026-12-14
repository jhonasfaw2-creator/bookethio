import 'package:flutter/material.dart';

import '../models/auth_models.dart';
import '../screens/auth/phone_entry_screen.dart';
import '../screens/auth/profile_setup_screen.dart';
import '../screens/provider_onboarding_screen.dart';
import '../screens/side_switch.dart';
import '../widgets/app_page_route.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'side_preference.dart';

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

/// From "I have a business" on the welcome screen: sign in (or sign up),
/// then open the business sign-up. Someone who already has a business goes
/// straight to it. Backing out of sign-in leaves them browsing as a guest.
Future<void> startListingBusiness(BuildContext context) async {
  final NavigatorState navigator = Navigator.of(context);
  if (!await requireSignIn(context, reason: 'Sign in to list your business')) {
    return;
  }
  if (AuthService.instance.session?.accountType == AccountType.provider) {
    if (context.mounted) await switchSide(context, AppSide.business);
    return;
  }
  try {
    await AuthService.instance.becomeProvider();
  } on ApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(e.message)));
    }
    return;
  }
  navigator.pushAndRemoveUntil(
    AppPageRoute<void>(builder: (_) => const ProviderOnboardingScreen()),
    (_) => false,
  );
}
