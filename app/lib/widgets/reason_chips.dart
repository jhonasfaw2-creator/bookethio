import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';

/// One-tap reasons for cancelling or declining, as ink pills (choices are
/// ink across the app). Tapping the chosen one again clears it, so giving a
/// reason stays optional.
class ReasonChips extends StatelessWidget {
  const ReasonChips({
    super.key,
    required this.reasons,
    required this.selected,
    required this.onSelected,
  });

  final List<String> reasons;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: <Widget>[
      for (final String r in reasons)
        Semantics(
          button: true,
          selected: selected == r,
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              onSelected(selected == r ? null : r);
            },
            child: AnimatedContainer(
              duration: AppMotion.durationOf(
                context,
                const Duration(milliseconds: 160),
              ),
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: selected == r
                    ? AppColors.textPrimary
                    : AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected == r
                      ? AppColors.textPrimary
                      : AppColors.borderStrong,
                ),
              ),
              child: Text(
                r,
                style: AppTypography.labelLarge.copyWith(
                  fontWeight: FontWeight.w500,
                  color: selected == r
                      ? AppColors.onPrimary
                      : AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Reasons a business can give when it declines or cancels.
const List<String> kBusinessCancelReasons = <String>[
  'Fully booked',
  'Closed that day',
  'Staff not available',
  'Service not offered now',
];

/// Asks a business to confirm declining or cancelling, with an optional
/// reason the customer will see. Pops with the reason ('' for none), or
/// null to keep the booking.
Future<String?> showBusinessCancelSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String act,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: AppColors.surface,
  barrierColor: AppColors.backdrop,
  builder: (_) => _BusinessCancelSheet(title: title, body: body, act: act),
);

class _BusinessCancelSheet extends StatefulWidget {
  const _BusinessCancelSheet({
    required this.title,
    required this.body,
    required this.act,
  });

  final String title;
  final String body;
  final String act;

  @override
  State<_BusinessCancelSheet> createState() => _BusinessCancelSheetState();
}

class _BusinessCancelSheetState extends State<_BusinessCancelSheet> {
  String? _reason;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.title,
            style: AppTypography.titleLarge.copyWith(
              fontSize: 22,
              height: 28 / 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.body,
            style: AppTypography.bodyMedium.copyWith(
              fontSize: 15,
              height: 22 / 15,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Tell them why (optional)',
            style: AppTypography.labelLarge.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          ReasonChips(
            reasons: kBusinessCancelReasons,
            selected: _reason,
            onSelected: (String? r) => setState(() => _reason = r),
          ),
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.textPrimary),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Keep it'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(_reason ?? ''),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: AppColors.onPrimary,
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(widget.act),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
