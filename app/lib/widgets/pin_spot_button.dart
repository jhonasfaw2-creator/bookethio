import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../services/location_service.dart';

/// "Pin my business here": saves the spot from the owner's phone GPS, so
/// customers nearby find the business and see how far it is. Owners are
/// usually at the shop when they set it up, and phone GPS is good to a few
/// metres outdoors, so no map is needed to place it.
class PinSpotButton extends StatefulWidget {
  const PinSpotButton({
    super.key,
    required this.pinned,
    required this.onPinned,
  });

  final bool pinned;

  /// Called with the new spot; may save it to the server.
  final Future<void> Function(Spot spot) onPinned;

  @override
  State<PinSpotButton> createState() => _PinSpotButtonState();
}

class _PinSpotButtonState extends State<PinSpotButton> {
  bool _busy = false;

  Future<void> _pin() async {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final (Spot? spot, SpotProblem? problem) = await LocationService.instance
          .current(
            context,
            why:
                'Stand at your business and BOTA saves its spot, so '
                'customers nearby find you and see how far you are.',
          );
      if (!mounted) return;
      if (spot == null) {
        if (problem != null) {
          m.showSnackBar(SnackBar(content: Text(problem.message)));
        }
        return;
      }
      await widget.onPinned(spot);
      HapticFeedback.mediumImpact();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool on = widget.pinned;
    return Semantics(
      button: true,
      child: Material(
        color: on ? AppColors.primarySoft : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _busy ? null : _pin,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? AppColors.surface : AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          on ? BotaIcons.checkCircleFill : BotaIcons.mapPinFill,
                          size: 20,
                          color: AppColors.primary,
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        on ? 'Your spot is pinned' : 'Pin my business here',
                        style: AppTypography.bodyLarge.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        on
                            ? 'Customers nearby see how far you are. Tap to pin again.'
                            : 'Tap while you are at your business.',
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
        ),
      ),
    );
  }
}
