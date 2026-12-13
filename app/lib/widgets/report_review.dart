import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/customer_api.dart';
import 'settings_parts.dart';

/// The reasons the server accepts (reviews/schemas.ts REPORT_REASONS).
const List<String> kReviewReportReasons = <String>[
  'Rude or offensive',
  'Spam or fake',
  'Shares personal details',
  'Something else',
];

/// "Report" under a review (App Store Review Guideline 1.2: people can
/// report content others posted, and the team acts on it). Asks why, sends
/// it, and says what happens next.
class ReportReviewButton extends StatelessWidget {
  const ReportReviewButton({super.key, required this.reviewId, this.send});

  final String reviewId;

  /// For tests; the real API otherwise.
  final Future<void> Function(String reviewId, String reason)? send;

  Future<void> _report(BuildContext context) async {
    final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
    if (send == null && AuthService.instance.session == null) {
      m.showSnackBar(
        const SnackBar(content: Text('Sign in to report a review.')),
      );
      return;
    }
    final String? reason = await showChoiceSheet<String>(
      context,
      title: "What's wrong with this review?",
      current: '',
      choices: <Choice<String>>[
        for (final String r in kReviewReportReasons) Choice<String>(r, r),
      ],
    );
    if (reason == null) return;
    try {
      await (send ?? CustomerApi.instance.reportReview)(reviewId, reason);
      m.showSnackBar(
        const SnackBar(content: Text("Thanks. We'll look at it within a day.")),
      );
    } on ApiException catch (e) {
      m.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: () => _report(context),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textSecondary,
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, 36),
        textStyle: AppTypography.labelMedium.copyWith(
          decoration: TextDecoration.underline,
        ),
      ),
      child: const Text('Report'),
    ),
  );
}
