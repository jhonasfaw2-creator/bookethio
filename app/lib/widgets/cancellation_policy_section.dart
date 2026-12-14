import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import 'section_header.dart';
import '../design_system/bota_icons.dart';

/// The platform's rule, the same for every business. The server enforces it:
/// a customer can cancel or move a booking until it starts.
const String freeCancellationRule =
    'Free to cancel or move any time before your appointment.';

/// "Cancellation policy" on a business page: the platform rule, then the
/// business's own words when it has written any.
class CancellationPolicySection extends StatelessWidget {
  const CancellationPolicySection({super.key, this.businessPolicy});

  /// What the business wrote; null or blank shows the platform rule alone.
  final String? businessPolicy;

  @override
  Widget build(BuildContext context) {
    final String? own = businessPolicy?.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionHeader(title: 'Cancellation policy'),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Icon(
                      BotaIcons.calendarCheck,
                      size: 20,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        freeCancellationRule,
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (own != null && own.isNotEmpty) ...<Widget>[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1, color: AppColors.border),
                  ),
                  Text('From the business', style: AppTypography.bodySmall),
                  const SizedBox(height: 4),
                  Text(own, style: AppTypography.bodyMedium),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
