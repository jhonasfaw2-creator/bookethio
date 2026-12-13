import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';

/// What the customer chose: 1–5 stars and an optional comment.
@immutable
class VisitRating {
  const VisitRating({required this.stars, this.comment});

  final int stars;
  final String? comment;
}

/// Asks how a completed visit went. Closes with a [VisitRating], or null if
/// the customer backs out.
Future<VisitRating?> showRateVisitSheet(
  BuildContext context, {
  required String businessName,
  int initialStars = 0,
}) {
  return showModalBottomSheet<VisitRating>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) =>
        _RateVisitSheet(businessName: businessName, initialStars: initialStars),
  );
}

class _RateVisitSheet extends StatefulWidget {
  const _RateVisitSheet({required this.businessName, this.initialStars = 0});

  final String businessName;

  /// Stars already tapped in the Bookings list.
  final int initialStars;

  @override
  State<_RateVisitSheet> createState() => _RateVisitSheetState();
}

class _RateVisitSheetState extends State<_RateVisitSheet> {
  final TextEditingController _comment = TextEditingController();
  late int _stars = widget.initialStars.clamp(0, 5);

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _send() {
    final String text = _comment.text.trim();
    Navigator.of(
      context,
    ).pop(VisitRating(stars: _stars, comment: text.isEmpty ? null : text));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'How was ${widget.businessName}?',
            style: AppTypography.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              for (int i = 1; i <= 5; i++)
                IconButton(
                  key: ValueKey('star-$i'),
                  tooltip: '$i ${i == 1 ? 'star' : 'stars'}',
                  iconSize: 36,
                  onPressed: () => setState(() => _stars = i),
                  icon: Icon(
                    i <= _stars
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: i <= _stars
                        ? AppColors.star
                        : AppColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _comment,
            maxLength: 1000,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Tell others what you liked (optional)',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _stars == 0 ? null : _send,
            child: const Text('Send'),
          ),
        ],
      ),
    );
  }
}
