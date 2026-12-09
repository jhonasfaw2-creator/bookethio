import 'package:flutter/material.dart';

import '../design_system/app_typography.dart';
import '../models/provider_insights.dart';

/// This month's numbers for a provider, from their own appointments.
class InsightsSheet extends StatelessWidget {
  const InsightsSheet({super.key, required this.insights});

  final ProviderInsights insights;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      ('Bookings this month', '${insights.bookingsThisMonth}'),
      ('Completed', '${insights.completedThisMonth}'),
      ('Earned (completed)', 'ETB ${insights.earnedThisMonthETB.round()}'),
      ('Cancelled or no-show', '${insights.cancelledOrNoShowThisMonth}'),
      ('Upcoming', '${insights.upcoming}'),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Insights', style: AppTypography.titleLarge),
            const SizedBox(height: 4),
            Text(
              'From your appointments this month.',
              style: AppTypography.bodySmall,
            ),
            const SizedBox(height: 12),
            for (final (label, value) in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(label, style: AppTypography.bodyMedium),
                trailing: Text(value, style: AppTypography.titleMedium),
              ),
          ],
        ),
      ),
    );
  }
}
