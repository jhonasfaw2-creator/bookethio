import 'package:flutter/material.dart';

import '../../models/admin_text.dart';

import '../../design_system/app_colors.dart';
import '../../services/admin_api.dart';
import '../../services/api_client.dart';
import '../../widgets/admin_widgets.dart';
import '../../models/admin_models.dart';

class AdminOverviewScreen extends StatefulWidget {
  const AdminOverviewScreen({super.key});

  @override
  State<AdminOverviewScreen> createState() => _AdminOverviewScreenState();
}

class _AdminOverviewScreenState extends State<AdminOverviewScreen> {
  late Future<AdminOverviewData> _data;

  @override
  void initState() {
    super.initState();
    _data = AdminApi.instance.overview();
  }

  void _reload() => setState(() {
    _data = AdminApi.instance.overview();
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AdminOverviewData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          final message = snapshot.error is ApiException
              ? (snapshot.error as ApiException).message
              : 'Could not load dashboard data.';
          return Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(title: const Text('Overview')),
            body: _AdminError(message: message, onRetry: _reload),
          );
        }
        final data = snapshot.data!;
        final stats = data.stats;
        final recentBookings = data.recentBookings;
        final recentProviders = data.pendingBusinesses;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: const Text(
              'Overview',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Refresh dashboard',
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: AppColors.textPrimary,
                ),
                onPressed: _reload,
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Stat grid ─────────────────────────────────────────────
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 700
                        ? 4
                        : constraints.maxWidth >= 500
                        ? 3
                        : 2;
                    final spacing = 12.0;
                    final itemWidth =
                        (constraints.maxWidth - (cols - 1) * spacing) / cols;

                    return Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: [
                        SizedBox(
                          width: itemWidth,
                          child: AdminStatCard(
                            label: 'Total Users',
                            value: _fmt(stats.totalUsers),
                            icon: Icons.people_outline_rounded,
                            delta: '+${stats.newUsersThisWeek}',
                          ),
                        ),
                        SizedBox(
                          width: itemWidth,
                          child: AdminStatCard(
                            label: 'Active Businesses',
                            value: _fmt(stats.activeBusinesses),
                            icon: Icons.storefront_outlined,
                            iconColor: AppColors.success,
                            delta: '+${stats.newBusinessesThisWeek}',
                          ),
                        ),
                        SizedBox(
                          width: itemWidth,
                          child: AdminStatCard(
                            label: 'Total Bookings',
                            value: _fmt(stats.totalBookings),
                            icon: Icons.event_note_outlined,
                            iconColor: AppColors.info,
                          ),
                        ),
                        SizedBox(
                          width: itemWidth,
                          child: AdminStatCard(
                            label: 'Pending Verifications',
                            value: '${stats.pendingVerifications}',
                            icon: Icons.verified_outlined,
                            iconColor: AppColors.warning,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),

                // ── Recent bookings ───────────────────────────────────────
                AdminSectionHeader(
                  title: 'Recent Bookings',
                  subtitle: 'Latest 4 across the platform',
                ),
                const SizedBox(height: 12),
                AdminCard(
                  padding: EdgeInsets.zero,
                  child: recentBookings.isEmpty
                      ? const AdminEmptyState(
                          message: 'No bookings have been recorded yet.',
                          icon: Icons.event_note_outlined,
                        )
                      : Column(
                          children: [
                            for (int i = 0; i < recentBookings.length; i++) ...[
                              Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: AppColors.primarySoft,
                                      child: Text(
                                        recentBookings[i].customerName[0],
                                        style: const TextStyle(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            recentBookings[i].customerName,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${recentBookings[i].serviceName} · ${recentBookings[i].businessName}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: AppColors.textSecondary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '${recentBookings[i].amountETB.toStringAsFixed(0)} ETB',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        AdminStatusBadge.booking(
                                          recentBookings[i].status,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (i < recentBookings.length - 1)
                                const Divider(
                                  height: 1,
                                  color: AppColors.border,
                                ),
                            ],
                          ],
                        ),
                ),
                const SizedBox(height: 24),

                // ── Pending provider registrations ────────────────────────
                AdminSectionHeader(
                  title: 'Pending Provider Registrations',
                  subtitle: 'Awaiting verification',
                ),
                const SizedBox(height: 12),
                AdminCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      if (recentProviders.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(18),
                          child: AdminEmptyState(
                            message: 'No businesses are waiting for review.',
                            icon: Icons.verified_rounded,
                          ),
                        ),
                      for (int i = 0; i < recentProviders.length; i++) ...[
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: AppColors.warningSoft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.storefront_outlined,
                                  color: AppColors.onWarningSoft,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      recentProviders[i].name,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${recentProviders[i].category} · ${recentProviders[i].location}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(
                                    color: AppColors.border,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  minimumSize: const Size(0, 32),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                onPressed: () =>
                                    _showPendingDetails(recentProviders[i]),
                                child: const Text(
                                  'Review',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (i < recentProviders.length - 1)
                          const Divider(height: 1, color: AppColors.border),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // ── Revenue summary ───────────────────────────────────────
                AdminSectionHeader(
                  title: 'Completed Booking Value',
                  subtitle: 'Value recorded for completed bookings',
                ),
                const SizedBox(height: 12),
                AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Completed booking value (ETB)',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${_fmt(stats.totalRevenueETB)} ETB',
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                AdminSectionHeader(title: 'Recent Admin Activity'),
                const SizedBox(height: 12),
                AdminCard(
                  child: data.recentActivity.isEmpty
                      ? const Text('Administrative actions will appear here.')
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final action in data.recentActivity.take(8))
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Text(
                                  describeActivity(action),
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _fmt(num n) {
    if (n >= 1_000_000) return '${(n / 1_000_000).toStringAsFixed(1)}M';
    if (n >= 1_000) return '${(n / 1_000).toStringAsFixed(1)}K';
    return n.toString();
  }

  void _showPendingDetails(AdminBusiness business) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(business.name),
        content: Text(
          '${business.category} · ${business.location}\nOwner: ${business.ownerName}\nPhone: ${business.ownerPhone ?? business.phone}\n\n${business.description ?? 'No description provided.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _AdminError extends StatelessWidget {
  const _AdminError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 40),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
