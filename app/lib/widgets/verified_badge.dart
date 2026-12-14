import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/bota_icons.dart';

/// Subtle verified checkmark badge for [ServiceProviderModel.isVerified].
///
/// Renders a small indigo circle with a white check inside a `primarySoft`
/// halo. A [Tooltip] plus [Semantics] label ensure meaning isn't lost for
/// screen readers or on long-press ("Verified business").
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({
    super.key,
    this.size = 20,
    this.tooltipMessage = 'Verified business',
  }) : assert(size >= 16, 'Badge stays legible at 16px minimum');

  /// Diameter of the badge circle.
  final double size;

  /// Tooltip / semantics text — localize via the app's `.arb` hooks.
  final String tooltipMessage;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltipMessage,
      triggerMode: TooltipTriggerMode.longPress,
      child: Semantics(
        label: tooltipMessage,
        excludeSemantics: true,
        button: false,
        child: Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
          padding: const EdgeInsets.all(2),
          child: const Icon(
            BotaIcons.check,
            size: 12,
            color: AppColors.onPrimary,
          ),
        ),
      ),
    );
  }
}
