import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../services/auth_service.dart';
import '../../widgets/admin_widgets.dart';
import '../root_shell.dart';
import '../../widgets/settings_parts.dart';
import '../../design_system/bota_icons.dart';

/// The signed-in administrator and a way to sign out. Platform-wide settings
/// have no backend yet, so none are shown.
class AdminSettingsScreen extends StatelessWidget {
  const AdminSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AuthService.instance.session;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const BotaAppBar(title: 'Platform Settings'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const AdminSectionHeader(title: 'Administrator account'),
          const SizedBox(height: 10),
          AdminCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                child: Icon(BotaIcons.shieldCheckFill),
              ),
              title: Text(session?.displayName ?? 'Administrator'),
              subtitle: Text(session?.phoneNumber ?? ''),
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              final navigator = Navigator.of(context, rootNavigator: true);
              await AuthService.instance.logout();
              navigator.pushAndRemoveUntil(
                MaterialPageRoute<void>(builder: (_) => const RootShell()),
                (Route<dynamic> route) => false,
              );
            },
            icon: const Icon(BotaIcons.signOutFill),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}
