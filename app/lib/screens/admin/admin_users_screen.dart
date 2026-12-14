import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../models/admin_models.dart';
import '../../services/admin_api.dart';
import '../../services/api_client.dart';
import '../../widgets/admin_widgets.dart';
import '../../widgets/settings_parts.dart';
import '../../design_system/bota_icons.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});
  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  final _searchCtrl = TextEditingController();
  AdminUserRole? _roleFilter;
  late Future<List<AdminUser>> _users;

  @override
  void initState() {
    super.initState();
    _users = _load();
  }

  Future<List<AdminUser>> _load() =>
      AdminApi.instance.users(query: _searchCtrl.text, role: _roleFilter);
  void _reload() => setState(() {
    _users = _load();
  });

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _setActive(AdminUser user) async {
    final active = !user.isActive;
    if (!active) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Deactivate user?'),
          content: Text(
            '${user.name} will lose access to BOTA until reactivated.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Deactivate'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await AdminApi.instance.setUserActive(user.id, active);
      _reload();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: const BotaAppBar(title: 'Users'),
    body: Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            children: [
              AdminSearchBar(
                controller: _searchCtrl,
                hint: 'Search by name, phone, or email',
                onChanged: (_) => _reload(),
              ),
              const SizedBox(height: 10),
              AdminFilterChips<AdminUserRole?>(
                options: const [
                  null,
                  AdminUserRole.customer,
                  AdminUserRole.provider,
                ],
                selected: _roleFilter,
                labelBuilder: (role) => role == null
                    ? 'All'
                    : role == AdminUserRole.customer
                    ? 'Customers'
                    : 'Providers',
                onSelected: (role) {
                  _roleFilter = role;
                  _reload();
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
        Expanded(
          child: FutureBuilder<List<AdminUser>>(
            future: _users,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return AdminLoadError(
                  message: snapshot.error is ApiException
                      ? (snapshot.error as ApiException).message
                      : 'Could not load users.',
                  onRetry: _reload,
                );
              }
              final rows = snapshot.data!;
              if (rows.isEmpty) {
                return const AdminEmptyState(
                  message: 'No users match your search.',
                  icon: BotaIcons.magnifyingGlass,
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) => _UserRow(
                  user: rows[index],
                  onToggle: () => _setActive(rows[index]),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.user, required this.onToggle});
  final AdminUser user;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => AdminCard(
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        CircleAvatar(
          backgroundColor: user.isActive
              ? AppColors.primarySoft
              : AppColors.surfaceAlt,
          child: Text(
            user.name.isEmpty ? '?' : user.name[0].toUpperCase(),
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user.name.isEmpty ? 'Unnamed user' : user.name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                '${user.phone} · ${user.email}',
                style: const TextStyle(color: AppColors.textSecondary),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '${user.role.name} · joined ${user.joinedAt.day}/${user.joinedAt.month}/${user.joinedAt.year}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        if (user.role != AdminUserRole.admin)
          PopupMenuButton<String>(
            tooltip: 'User actions',
            onSelected: (_) => onToggle(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'toggle',
                child: Text(user.isActive ? 'Deactivate' : 'Reactivate'),
              ),
            ],
          )
        else
          const Icon(BotaIcons.lockSimpleFill, color: AppColors.textSecondary),
      ],
    ),
  );
}
