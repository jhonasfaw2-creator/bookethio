import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../services/auth_service.dart';
import '../../widgets/admin_widgets.dart';

/// Settings have no persisted backend model yet. Show the authenticated
/// administrator identity without presenting non-persisted controls.
class AdminSettingsScreen extends StatelessWidget {
  const AdminSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AuthService.instance.session;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Platform Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const AdminSectionHeader(title: 'Administrator account'),
          const SizedBox(height: 10),
          AdminCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                child: Icon(Icons.admin_panel_settings_outlined),
              ),
              title: Text(session?.displayName ?? 'Administrator'),
              subtitle: Text(session?.phoneNumber ?? ''),
            ),
          ),
          const SizedBox(height: 20),
          const AdminEmptyState(
            message:
                'Platform-wide settings are not backed by the current API yet.',
            icon: Icons.settings_outlined,
          ),
        ],
      ),
    );
  }
}
