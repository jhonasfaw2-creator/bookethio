import 'package:flutter/material.dart';

import '../../models/admin_text.dart';

import '../../design_system/app_colors.dart';
import '../../services/admin_api.dart';
import '../../services/api_client.dart';
import '../../widgets/admin_widgets.dart';
import '../../design_system/bota_icons.dart';
import '../../widgets/settings_parts.dart';
import 'admin_reviews_screen.dart';

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});
  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  late Future<Map<String, dynamic>> _report;
  @override
  void initState() {
    super.initState();
    _report = AdminApi.instance.reports();
  }

  void _reload() => setState(() {
    _report = AdminApi.instance.reports();
  });

  String _fmt(num value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
    return value.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: const BotaAppBar(title: 'Reports'),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _report,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return AdminLoadError(
            message: snapshot.error is ApiException
                ? (snapshot.error as ApiException).message
                : 'Could not load reports.',
            onRetry: _reload,
          );
        }
        final data = snapshot.data!;
        final stats = data['stats'] as Map<String, dynamic>;
        final statuses = data['bookingStatuses'] as Map<String, dynamic>;
        final activity = (data['recentActivity'] as List)
            .cast<Map<String, dynamic>>();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SettingsRow(
              icon: BotaIcons.warningCircle,
              title: 'Reported reviews',
              value: 'Hide or keep reviews people reported',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AdminReviewsScreen(),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const AdminSectionHeader(
              title: 'Platform Metrics',
              subtitle: 'Current database totals',
            ),
            const SizedBox(height: 12),
            AdminCard(
              child: Column(
                children: [
                  _MetricRow(
                    label: 'Total users',
                    value: _fmt((stats['totalUsers'] as num).toDouble()),
                  ),
                  const Divider(height: 20, color: AppColors.border),
                  _MetricRow(
                    label: 'Active businesses',
                    value: _fmt((stats['activeBusinesses'] as num).toDouble()),
                  ),
                  const Divider(height: 20, color: AppColors.border),
                  _MetricRow(
                    label: 'Total bookings',
                    value: _fmt((stats['totalBookings'] as num).toDouble()),
                  ),
                  const Divider(height: 20, color: AppColors.border),
                  _MetricRow(
                    label: 'Completed booking value',
                    value:
                        '${_fmt((stats['totalRevenueETB'] as num).toDouble())} ETB',
                  ),
                  const Divider(height: 20, color: AppColors.border),
                  _MetricRow(
                    label: 'New users · 7 days',
                    value: _fmt((stats['newUsersThisWeek'] as num).toDouble()),
                  ),
                  const Divider(height: 20, color: AppColors.border),
                  _MetricRow(
                    label: 'New businesses · 7 days',
                    value: _fmt(
                      (stats['newBusinessesThisWeek'] as num).toDouble(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const AdminSectionHeader(title: 'Booking Status'),
            const SizedBox(height: 12),
            AdminCard(
              child: Column(
                children: [
                  _MetricRow(label: 'Pending', value: '${statuses['pending']}'),
                  const Divider(height: 20, color: AppColors.border),
                  _MetricRow(
                    label: 'Confirmed',
                    value: '${statuses['confirmed']}',
                  ),
                  const Divider(height: 20, color: AppColors.border),
                  _MetricRow(
                    label: 'Completed',
                    value: '${statuses['completed']}',
                  ),
                  const Divider(height: 20, color: AppColors.border),
                  _MetricRow(
                    label: 'Cancelled',
                    value: '${statuses['cancelled']}',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const AdminSectionHeader(title: 'Recent Admin Activity'),
            const SizedBox(height: 12),
            AdminCard(
              child: activity.isEmpty
                  ? const Text(
                      'No administrative actions have been recorded yet.',
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final row in activity.take(20))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(describeActivity(row)),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    ),
  );
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      ),
      Text(
        value,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          color: AppColors.textPrimary,
        ),
      ),
    ],
  );
}
