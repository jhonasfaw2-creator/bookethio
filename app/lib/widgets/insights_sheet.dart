import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/provider_insights.dart';

/// This month's numbers for a provider, from their own appointments: the
/// two that matter most as big figures, the rest as quiet rows. Scrolls,
/// so large text or a short screen never cuts it off.
class InsightsSheet extends StatelessWidget {
  const InsightsSheet({super.key, required this.insights});

  final ProviderInsights insights;

  @override
  Widget build(BuildContext context) {
    final List<(String, String)> rows = <(String, String)>[
      ('Completed', '${insights.completedThisMonth}'),
      ('Cancelled or no-show', '${insights.cancelledOrNoShowThisMonth}'),
      ('Coming up', '${insights.upcoming}'),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                'This month',
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'From your own bookings.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: _Big(
                    value: '${insights.bookingsThisMonth}',
                    label: 'Bookings',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Big(
                    value: 'ETB ${insights.earnedThisMonthETB.round()}',
                    label: 'Earned from completed',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < rows.length; i++)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  border: i < rows.length - 1
                      ? const Border(
                          bottom: BorderSide(color: AppColors.border),
                        )
                      : null,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(rows[i].$1, style: AppTypography.bodyLarge),
                    ),
                    Text(
                      rows[i].$2,
                      style: AppTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppTypography.titleLarge.copyWith(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTypography.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    ),
  );
}
