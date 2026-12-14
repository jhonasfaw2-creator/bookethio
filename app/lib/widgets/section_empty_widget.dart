import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';

/// Empty-state section widget per design system §17.
///
/// Structure: `surfaceAlt` circle with an outline icon → title (plain
/// statement) → one supporting line → exactly one primary next action.
/// Never error-styled (no red) — emptiness is not a failure.
class SectionEmptyWidget extends StatelessWidget {
  const SectionEmptyWidget({
    super.key,
    required this.title,
    this.message,
    required this.icon,
    this.actionLabel,
    this.onAction,
  });

  /// Plain statement, e.g. "No providers found".
  final String title;

  /// What will appear here, or what to do next, e.g.
  /// "Try a different area or clear your filters."
  final String? message;

  /// Contextual outline icon (e.g. [BotaIcons.storefrontFill]).
  final IconData icon;

  /// Label for the single next action, e.g. "Clear filters".
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: AppColors.surfaceAlt,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 32, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: AppTypography.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (message != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                message!,
                style: AppTypography.bodyLarge.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: 24),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
