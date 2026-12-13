import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../widgets/report_review.dart';
import '../design_system/app_typography.dart';
import '../models/review_model.dart';
import '../services/api_client.dart';
import '../widgets/section_empty_widget.dart';
import '../widgets/section_error_widget.dart';
import '../widgets/settings_parts.dart';

/// The business's reviews, each with a Reply button until it has replied.
/// Data comes in through [loadReviews] and [onReply] so the screen can be
/// tested without a server.
class ProviderReviewsScreen extends StatefulWidget {
  const ProviderReviewsScreen({
    super.key,
    required this.loadReviews,
    required this.onReply,
  });

  final Future<List<ReviewModel>> Function() loadReviews;

  /// Posts a reply and returns the updated review.
  final Future<ReviewModel> Function(String reviewId, String reply) onReply;

  @override
  State<ProviderReviewsScreen> createState() => _ProviderReviewsScreenState();
}

class _ProviderReviewsScreenState extends State<ProviderReviewsScreen> {
  List<ReviewModel>? _reviews;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final list = await widget.loadReviews();
      if (mounted) setState(() => _reviews = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _reply(ReviewModel review) async {
    final String? text = await showDialog<String>(
      context: context,
      builder: (_) => const _ReplyDialog(),
    );
    if (text == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = await widget.onReply(review.id, text);
      if (!mounted) return;
      setState(() {
        _reviews = [
          for (final r in _reviews ?? const <ReviewModel>[])
            r.id == review.id ? updated : r,
        ];
      });
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<ReviewModel>? reviews = _reviews;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const BotaAppBar(title: 'Reviews'),
      body: _error != null
          ? SectionErrorWidget(message: _error!, onRetry: _load)
          : reviews == null
          ? const Center(child: CircularProgressIndicator())
          : reviews.isEmpty
          ? const Center(
              child: SectionEmptyWidget(
                icon: Icons.star_outline_rounded,
                title: 'No reviews yet',
                message:
                    'Customers can rate a visit after you mark it completed.',
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: reviews.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) =>
                  _ReviewTile(review: reviews[i], onReply: _reply),
            ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review, required this.onReply});

  final ReviewModel review;
  final ValueChanged<ReviewModel> onReply;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    review.authorName,
                    style: AppTypography.titleSmall,
                  ),
                ),
                for (int i = 1; i <= 5; i++)
                  Icon(
                    i <= review.rating
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 16,
                    color: AppColors.star,
                  ),
              ],
            ),
            Text(
              review.formattedDate,
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (review.comment.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(review.comment, style: AppTypography.bodyMedium),
            ],
            const SizedBox(height: 8),
            if (review.reply != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(review.reply!, style: AppTypography.bodySmall),
              )
            else
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => onReply(review),
                  icon: const Icon(Icons.reply_rounded, size: 18),
                  label: const Text('Reply'),
                ),
              ),
            ReportReviewButton(reviewId: review.id),
          ],
        ),
      ),
    );
  }
}

/// Collects a public reply. One reply per review, so it says so.
class _ReplyDialog extends StatefulWidget {
  const _ReplyDialog();

  @override
  State<_ReplyDialog> createState() => _ReplyDialogState();
}

class _ReplyDialogState extends State<_ReplyDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String text = _controller.text.trim();
    return AlertDialog(
      title: const Text('Reply in public'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 1000,
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Everyone can see your reply. You can reply once.',
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: text.isEmpty
              ? null
              : () => Navigator.of(context).pop(text),
          child: const Text('Post reply'),
        ),
      ],
    );
  }
}
