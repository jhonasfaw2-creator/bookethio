import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/bota_button.dart';

/// Shown to a guest where an account is needed: what they get, and one
/// violet button. [compact] is the soft violet card on the You tab;
/// otherwise it fills a tab.
class SignInPrompt extends StatelessWidget {
  const SignInPrompt({
    super.key,
    required this.title,
    required this.message,
    required this.onSignIn,
    this.icon = BotaIcons.userFill,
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
            child: Icon(icon, color: AppColors.primary, size: 28),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          title,
          textAlign: compact ? TextAlign.start : TextAlign.center,
          style: AppTypography.titleLarge.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: compact ? TextAlign.start : TextAlign.center,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 18),
        BotaButton(
          label: 'Sign in or sign up',
          onPressed: onSignIn,
          expand: compact,
        ),
      ],
    );
    if (!compact) {
      return Center(
        child: Padding(padding: const EdgeInsets.all(32), child: body),
      );
    }
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: body,
    );
  }
}
