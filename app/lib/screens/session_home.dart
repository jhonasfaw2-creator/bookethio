import 'package:flutter/material.dart';

import '../models/auth_models.dart';
import '../services/session_router.dart';
import '../services/side_preference.dart';
import 'admin/admin_root_shell.dart';
import 'auth/profile_setup_screen.dart';
import 'provider_root_shell.dart';
import 'root_shell.dart';

/// The first screen for this session (see [destinationFor]).
Widget sessionHome(AuthSession? session) {
  switch (destinationFor(session, lastSide: SidePreference.instance.current)) {
    case SessionDestination.askName:
      return ProfileSetupScreen(
        phoneE164: session!.phoneNumber,
        accountType: AccountType.customer,
      );
    case SessionDestination.customerHome:
      return const RootShell();
    case SessionDestination.providerHome:
      return const ProviderRootShell();
    case SessionDestination.adminHome:
      return const AdminRootShell();
  }
}
