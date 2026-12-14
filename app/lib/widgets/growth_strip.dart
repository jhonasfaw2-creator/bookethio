import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../models/service_provider_model.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Until 21 Dec".
String untilLabel(DateTime d) => 'Until ${d.day} ${_months[d.month - 1]}';

/// On a business page: its offers, then its loyalty card with my progress
/// (dots, one per visit) when I'm signed in. Shows nothing when it has
/// neither.
class GrowthStrip extends StatefulWidget {
  const GrowthStrip({
    super.key,
    required this.provider,
    this.loadProgress,
    this.signedIn,
  });

  final ServiceProviderModel provider;

  /// For tests: my completed visits toward the card.
  final Future<int?> Function(String businessId)? loadProgress;
  final bool? signedIn;

  @override
  State<GrowthStrip> createState() => _GrowthStripState();
}

class _GrowthStripState extends State<GrowthStrip> {
  int? _progress;

  @override
  void initState() {
    super.initState();
    if (widget.provider.loyaltyEvery != null &&
        (widget.signedIn ?? AuthService.instance.session != null)) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final int? p = await (widget.loadProgress ?? _fromServer)(
        widget.provider.id,
      );
      if (mounted) setState(() => _progress = p);
    } on ApiException {
      // Progress is a bonus; the card still shows.
    }
  }

  static Future<int?> _fromServer(String businessId) async {
    final json = await ApiClient().get('/me/loyalty/$businessId');
    final Object? card = json['loyalty'];
    return card is Map<String, dynamic>
        ? (card['progress'] as num).toInt()
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final ServiceProviderModel p = widget.provider;
    final int? every = p.loyaltyEvery;
    if (p.offers.isEmpty && every == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final ProviderOffer o in p.offers)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.textPrimary),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    BotaIcons.sparkleFill,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          o.title,
                          style: AppTypography.bodyLarge.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          <String>[
                            if (o.details != null) o.details!,
                            untilLabel(o.endsAt),
                          ].join(' · '),
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (every != null)
            Semantics(
              label:
                  'Loyalty card: every $every visits, ${p.loyaltyReward}.'
                  '${_progress != null ? ' You have ${_progress!.clamp(0, every)} of $every.' : ''}',
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Loyalty card',
                      style: AppTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Every $every visits: ${p.loyaltyReward}',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (_progress != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: <Widget>[
                          for (int i = 0; i < every; i++)
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i < _progress!
                                    ? AppColors.primary
                                    : AppColors.surface,
                                border: Border.all(color: AppColors.primary),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _progress! >= every
                            ? 'Your card is full. Ask for ${p.loyaltyReward}.'
                            : '${_progress!} of $every visits',
                        style: AppTypography.labelLarge.copyWith(
                          color: AppColors.primaryHover,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
