import 'package:flutter/material.dart';

import '../../design_system/app_colors.dart';
import '../../models/admin_models.dart';
import '../../services/admin_api.dart';
import '../../services/api_client.dart';
import '../../widgets/admin_widgets.dart';

class AdminBusinessesScreen extends StatefulWidget {
  const AdminBusinessesScreen({super.key});
  @override
  State<AdminBusinessesScreen> createState() => _AdminBusinessesScreenState();
}

class _AdminBusinessesScreenState extends State<AdminBusinessesScreen> {
  final _searchCtrl = TextEditingController();
  VerificationStatus? _statusFilter;
  late Future<List<AdminBusiness>> _businesses;

  @override
  void initState() {
    super.initState();
    _businesses = _load();
  }

  Future<List<AdminBusiness>> _load() => AdminApi.instance.businesses(
    query: _searchCtrl.text,
    status: _statusFilter,
  );

  void _reload() => setState(() {
    _businesses = _load();
  });

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _changeStatus(
    AdminBusiness business,
    VerificationStatus status,
  ) async {
    final label = switch (status) {
      VerificationStatus.approved => 'approve',
      VerificationStatus.suspended => 'suspend',
      VerificationStatus.rejected => 'reject',
      VerificationStatus.pending => 'reopen',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${label[0].toUpperCase()}${label.substring(1)} business?'),
        content: Text(
          'This will update ${business.name} and its customer visibility.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label[0].toUpperCase() + label.substring(1)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AdminApi.instance.setBusinessStatus(business.id, status);
      _reload();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('${business.name} updated.')));
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  void _showDetails(AdminBusiness business) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  business.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text('${business.category} · ${business.location}'),
                Text(
                  'Owner: ${business.ownerName} · ${business.ownerPhone ?? business.phone}',
                ),
                if (business.ownerEmail != null)
                  Text('Email: ${business.ownerEmail}'),
                const SizedBox(height: 12),
                Text(
                  business.description?.isNotEmpty == true
                      ? business.description!
                      : 'No business description provided.',
                ),
                const SizedBox(height: 16),
                Text(
                  'Services',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (business.services.isEmpty)
                  const Text('No services listed.')
                else
                  ...business.services.map(
                    (service) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(service['name']?.toString() ?? 'Service'),
                      subtitle: Text(
                        '${service['durationMins'] ?? '—'} minutes',
                      ),
                      trailing: Text('${service['priceETB'] ?? '—'} ETB'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      backgroundColor: AppColors.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      title: const Text('Businesses'),
    ),
    body: Column(
      children: [
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            children: [
              AdminSearchBar(
                controller: _searchCtrl,
                hint: 'Search by name, owner, or category',
                onChanged: (_) => _reload(),
              ),
              const SizedBox(height: 10),
              AdminFilterChips<VerificationStatus?>(
                options: const [
                  null,
                  VerificationStatus.approved,
                  VerificationStatus.pending,
                  VerificationStatus.rejected,
                  VerificationStatus.suspended,
                ],
                selected: _statusFilter,
                labelBuilder: (status) => status?.label ?? 'All',
                onSelected: (status) {
                  _statusFilter = status;
                  _reload();
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
        Expanded(
          child: FutureBuilder<List<AdminBusiness>>(
            future: _businesses,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return AdminLoadError(
                  message: snapshot.error is ApiException
                      ? (snapshot.error as ApiException).message
                      : 'Could not load businesses.',
                  onRetry: _reload,
                );
              }
              final rows = snapshot.data!;
              if (rows.isEmpty) {
                return const AdminEmptyState(
                  message: 'No businesses match your filters.',
                  icon: Icons.storefront_outlined,
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, index) => _BusinessCard(
                  business: rows[index],
                  onView: () => _showDetails(rows[index]),
                  onApprove: () =>
                      _changeStatus(rows[index], VerificationStatus.approved),
                  onSuspend: () =>
                      _changeStatus(rows[index], VerificationStatus.suspended),
                  onRestore: () =>
                      _changeStatus(rows[index], VerificationStatus.approved),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _BusinessCard extends StatelessWidget {
  const _BusinessCard({
    required this.business,
    required this.onView,
    required this.onApprove,
    required this.onSuspend,
    required this.onRestore,
  });
  final AdminBusiness business;
  final VoidCallback onView;
  final VoidCallback onApprove;
  final VoidCallback onSuspend;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) => AdminCard(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const CircleAvatar(
              backgroundColor: AppColors.primarySoft,
              child: Icon(Icons.storefront_outlined, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    business.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    '${business.category} · ${business.location}',
                    style: const TextStyle(color: AppColors.textSecondary),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            AdminStatusBadge.verification(business.status),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Owner: ${business.ownerName} · ${business.phone}',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onView,
                child: const Text('Review details'),
              ),
            ),
            if (business.status == VerificationStatus.pending) ...[
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: onApprove,
                  child: const Text('Approve'),
                ),
              ),
            ],
            if (business.status == VerificationStatus.approved) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: onSuspend,
                  child: const Text('Suspend'),
                ),
              ),
            ],
            if (business.status == VerificationStatus.suspended) ...[
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: onRestore,
                  child: const Text('Restore'),
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}
