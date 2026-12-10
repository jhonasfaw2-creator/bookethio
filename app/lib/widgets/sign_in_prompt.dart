import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';

/// Shown to a guest where an account is needed: what they get, and one
/// button. [compact] is the card on the You tab; otherwise it fills a tab.
class SignInPrompt extends StatelessWidget {
  const SignInPrompt({
    super.key,
    required this.title,
    required this.message,
    required this.onSignIn,
    this.icon = Icons.person_outline,
    this.compact = false,
  });

  final String title;
  final String message;
  final VoidCallback onSignIn;
  final IconData icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Widget body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: compact
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: <Widget>[
        if (!compact) ...<Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primary, size: 30),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          title,
          textAlign: compact ? TextAlign.start : TextAlign.center,
          style: AppTypography.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: compact ? TextAlign.start : TextAlign.center,
          style: AppTypography.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: compact ? double.infinity : null,
          child: FilledButton(
            onPressed: onSignIn,
            style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
            child: const Text('Sign in or sign up'),
          ),
        ),
      ],
    );
    if (!compact) {
      return Center(
        child: Padding(padding: const EdgeInsets.all(32), child: body),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: body,
    );
  }
}
