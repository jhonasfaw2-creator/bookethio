import 'package:flutter/material.dart';

import '../models/auth_models.dart';
import '../services/session_router.dart';
import 'admin/admin_root_shell.dart';
import 'auth/account_type_screen.dart';
import 'auth/welcome_screen.dart';
import 'provider_root_shell.dart';
import 'root_shell.dart';

/// The first screen for this session (see [destinationFor]).
Widget sessionHome(AuthSession? session) {
  switch (destinationFor(session)) {
    case SessionDestination.welcome:
      return const WelcomeScreen();
    case SessionDestination.chooseAccountType:
      return AccountTypeScreen(phoneE164: session!.phoneNumber);
    case SessionDestination.customerHome:
      return const RootShell();
    case SessionDestination.providerHome:
      return const ProviderRootShell();
    case SessionDestination.adminHome:
      return const AdminRootShell();
  }
}
