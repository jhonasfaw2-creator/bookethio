import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';

/// Recoverable, screen/section-level error state (§18.2/§18.3).
///
/// Two visual densities:
/// - [SectionErrorVariant.banner] — soft error container at the top of a
///   section; content stays visible.
/// - [SectionErrorVariant.full] — centered column for dead-end failures.
enum SectionErrorVariant { banner, full }

/// Error state with a mandatory, concrete recovery action ("Retry").
class SectionErrorWidget extends StatelessWidget {
  const SectionErrorWidget({
    super.key,
    this.title,
    this.message = 'Something went wrong. Check your connection and try again.',
    this.variant = SectionErrorVariant.banner,
    this.onRetry,
    this.retryLabel = 'Retry',
  });

  /// Defaults describe a network failure; callers may pass a domain message
  /// (e.g. "We couldn't load providers in Bole.").
  final String? title;

  /// Fix-oriented message — never a bare "Error" (§18.4 rules).
  final String message;
  final SectionErrorVariant variant;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    switch (variant) {
      case SectionErrorVariant.banner:
        return _BannerError(
          message: message,
          onRetry: onRetry,
          retryLabel: retryLabel,
        );
      case SectionErrorVariant.full:
        return _FullError(
          title: title,
          message: message,
          onRetry: onRetry,
          retryLabel: retryLabel,
        );
    }
  }
}

class _BannerError extends StatelessWidget {
  const _BannerError({
    required this.message,
    required this.onRetry,
    required this.retryLabel,
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.errorSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(BotaIcons.warningCircle, size: 20, color: AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.onErrorSoft,
              ),
            ),
          ),
          if (onRetry != null) ...<Widget>[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: Text(retryLabel),
            ),
          ],
        ],
      ),
    );
  }
}

class _FullError extends StatelessWidget {
  const _FullError({
    required this.title,
    required this.message,
    required this.onRetry,
    required this.retryLabel,
  });

  final String? title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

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
                color: AppColors.errorSoft,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                BotaIcons.wifiSlashFill,
                size: 32,
                color: AppColors.error,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title ?? 'Something went wrong',
              style: AppTypography.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: AppTypography.bodyLarge.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...<Widget>[
              const SizedBox(height: 24),
              FilledButton(
                onPressed: onRetry,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: Text(retryLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
