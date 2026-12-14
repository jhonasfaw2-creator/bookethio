import 'package:flutter/material.dart';

import '../../models/admin_text.dart';

import '../../design_system/app_colors.dart';
import '../../models/admin_models.dart';
import '../../services/admin_api.dart';
import '../../services/api_client.dart';
import '../../widgets/admin_widgets.dart';
import '../../widgets/settings_parts.dart';
import '../../design_system/bota_icons.dart';

class AdminVerificationScreen extends StatefulWidget {
  const AdminVerificationScreen({super.key});
  @override
  State<AdminVerificationScreen> createState() =>
      _AdminVerificationScreenState();
}

class _AdminVerificationScreenState extends State<AdminVerificationScreen> {
  late Future<List<AdminBusiness>> _pending;

  @override
  void initState() {
    super.initState();
    _pending = _load();
  }

  Future<List<AdminBusiness>> _load() =>
      AdminApi.instance.businesses(status: VerificationStatus.pending);
  void _reload() => setState(() {
    _pending = _load();
  });

  Future<void> _review(
    AdminBusiness business,
    VerificationStatus status,
  ) async {
    final isReject = status == VerificationStatus.rejected;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isReject ? 'Reject application?' : 'Approve business?'),
        content: Text(
          isReject
              ? 'Reject ${business.name} verification? This business will stay hidden from customers.'
              : 'Approve ${business.name}? It will become visible in public discovery.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(isReject ? 'Reject' : 'Approve'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AdminApi.instance.setBusinessStatus(business.id, status);
      _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${business.name} ${isReject ? 'rejected' : 'approved'}.',
            ),
          ),
        );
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
                  const Text('No services listed.'),
                for (final service in business.services)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(service['name']?.toString() ?? 'Service'),
                    subtitle: Text('${service['durationMins'] ?? '—'} minutes'),
                    trailing: Text('${service['priceETB'] ?? '—'} ETB'),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Working hours',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (business.workingHours.isEmpty)
                  const Text('No working hours provided.'),
                for (final hours in business.workingHours)
                  Text(
                    '${weekdayName((hours['dayOfWeek'] as num?)?.toInt() ?? -1)} ${hours['openTime']}–${hours['closeTime']}',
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
    appBar: const BotaAppBar(title: 'Business Verification'),
    body: FutureBuilder<List<AdminBusiness>>(
      future: _pending,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return AdminLoadError(
            message: snapshot.error is ApiException
                ? (snapshot.error as ApiException).message
                : 'Could not load applications.',
            onRetry: _reload,
          );
        }
        final rows = snapshot.data!;
        if (rows.isEmpty) {
          return const AdminEmptyState(
            message: 'All caught up! No pending verifications.',
            icon: BotaIcons.sealCheckFill,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) => _VerificationCard(
            business: rows[index],
            onApprove: () => _review(rows[index], VerificationStatus.approved),
            onReject: () => _review(rows[index], VerificationStatus.rejected),
            onDetails: () => _showDetails(rows[index]),
          ),
        );
      },
    ),
  );
}

class _VerificationCard extends StatelessWidget {
  const _VerificationCard({
    required this.business,
    required this.onApprove,
    required this.onReject,
    required this.onDetails,
  });
  final AdminBusiness business;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) => AdminCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const CircleAvatar(
              backgroundColor: AppColors.warningSoft,
              child: Icon(
                BotaIcons.storefrontFill,
                color: AppColors.onWarningSoft,
              ),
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
                  ),
                ],
              ),
            ),
            AdminStatusBadge.verification(business.status),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Owner: ${business.ownerName} · ${business.ownerPhone ?? business.phone}',
        ),
        Text('Contact: ${business.phone}'),
        Text(
          'Registered: ${business.registeredAt.day}/${business.registeredAt.month}/${business.registeredAt.year}',
        ),
        if (business.description?.isNotEmpty == true) ...[
          const SizedBox(height: 8),
          Text(business.description!),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onDetails,
            icon: const Icon(BotaIcons.eyeFill),
            label: const Text('Review full application'),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onReject,
                icon: const Icon(BotaIcons.x, color: AppColors.error),
                label: const Text('Reject'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: onApprove,
                icon: const Icon(BotaIcons.check),
                label: const Text('Approve'),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
