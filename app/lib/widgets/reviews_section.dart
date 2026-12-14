import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import 'report_review.dart';
import '../design_system/app_typography.dart';
import '../models/review_model.dart';
import 'shimmer_skeleton.dart';
import '../design_system/bota_icons.dart';

/// Reviews section for the provider profile (§19.3.6): rating summary
/// (big score + star bar breakdown) followed by verified-customer review
/// cards. Empty state keeps the §18 promise — plain statement, one action.
class ReviewsSection extends StatelessWidget {
  const ReviewsSection({
    super.key,
    required this.rating,
    required this.reviewCount,
    required this.reviews,
    this.onSeeAll,
  });

  /// Provider's aggregate rating (0–5), shown big in the summary.
  final double rating;

  /// Total review count across the platform.
  final int reviewCount;

  /// The preview reviews to render (typically 2–6 most recent).
  final List<ReviewModel> reviews;

  /// "See all" affordance; omit while the reviews destination is unbuilt.
  final VoidCallback? onSeeAll;

  /// Per-star counts for the summary bars, derived from [reviews]. The
  /// repository will supply true platform-wide counts later; this keeps the
  /// UI contract stable until then.
  Map<int, int> get _starBreakdown {
    final Map<int, int> counts = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    for (final ReviewModel review in reviews) {
      final int key = review.rating.round().clamp(1, 5);
      counts[key] = counts[key]! + 1;
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  isAmharic ? 'ግምገማዎች' : 'Reviews',
                  style: AppTypography.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onSeeAll != null && reviews.isNotEmpty)
                TextButton(
                  onPressed: onSeeAll,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(isAmharic ? 'ሁሉንም' : 'See all'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (reviews.isEmpty)
            _ReviewsEmpty(isAmharic: isAmharic)
          else ...<Widget>[
            _RatingSummary(
              rating: rating,
              reviewCount: reviewCount,
              breakdown: _starBreakdown,
            ),
            const SizedBox(height: 16),
            for (int i = 0; i < reviews.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 12),
              _ReviewCard(review: reviews[i]),
            ],
          ],
        ],
      ),
    );
  }
}

/// Big score + stars + per-star bars, in a bordered white card.
class _RatingSummary extends StatelessWidget {
  const _RatingSummary({
    required this.rating,
    required this.reviewCount,
    required this.breakdown,
  });

  final double rating;
  final int reviewCount;
  final Map<int, int> breakdown;

  @override
  Widget build(BuildContext context) {
    final int maxCount = breakdown.values.fold(
      0,
      (int max, int count) => count > max ? count : max,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          // Score column.
          Column(
            children: <Widget>[
              Text(
                rating.toStringAsFixed(1),
                style: AppTypography.titleLarge.copyWith(
                  fontSize: 32,
                  height: 1,
                ),
              ),
              const SizedBox(height: 4),
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(BotaIcons.starFill, size: 16, color: AppColors.star),
                  Icon(BotaIcons.starFill, size: 16, color: AppColors.star),
                  Icon(BotaIcons.starFill, size: 16, color: AppColors.star),
                  Icon(BotaIcons.starFill, size: 16, color: AppColors.star),
                  Icon(BotaIcons.starFill, size: 16, color: AppColors.star),
                ],
              ),
              const SizedBox(height: 4),
              Text('$reviewCount reviews', style: AppTypography.bodySmall),
            ],
          ),
          const SizedBox(width: 20),
          // Per-star bars.
          Expanded(
            child: Column(
              children: <Widget>[
                for (final int stars in const <int>[5, 4, 3, 2, 1])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 10,
                          child: Text(
                            '$stars',
                            style: AppTypography.labelSmall,
                            textAlign: TextAlign.end,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: maxCount == 0
                                  ? 0
                                  : breakdown[stars]! / maxCount,
                              minHeight: 6,
                              backgroundColor: AppColors.surfaceAlt,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.star,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One verified-customer review card (§19.3.6).
class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});

  final ReviewModel review;

  @override
  Widget build(BuildContext context) {
    final bool isAmharic = Localizations.localeOf(context).languageCode == 'am';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              // Author initials chip.
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  review.initials,
                  style: AppTypography.labelLarge.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      review.authorName,
                      style: AppTypography.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: <Widget>[
                        Text(
                          review.formattedDate,
                          style: AppTypography.bodySmall,
                        ),
                        if (review.isVerifiedCustomer) ...<Widget>[
                          const SizedBox(width: 6),
                          Icon(
                            BotaIcons.sealCheckFill,
                            size: 14,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            isAmharic ? 'የረጋገጠ ደንበኛ' : 'Verified customer',
                            style: AppTypography.labelSmall.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              // Individual star rating.
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    BotaIcons.starFill,
                    size: 16,
                    color: AppColors.star,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    review.rating.toStringAsFixed(1),
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (review.comment.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              review.comment,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (review.reply != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Reply from the business',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(review.reply!, style: AppTypography.bodySmall),
                ],
              ),
            ),
          ],
          ReportReviewButton(reviewId: review.id),
        ],
      ),
    );
  }
}

/// §18 empty state: plain statement, supportive line, no error styling.
class _ReviewsEmpty extends StatelessWidget {
  const _ReviewsEmpty({required this.isAmharic});

  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: AppColors.surfaceAlt,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              BotaIcons.starFill,
              size: 24,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isAmharic ? 'እስካሁን ግምገማ የለም' : 'No reviews yet',
            style: AppTypography.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'የመጀመሪያው ግምገማ የእርስዎ ሊሆን ይችላል።'
                : 'Be the first to review after your visit.',
            style: AppTypography.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Skeleton replica of [ReviewsSection] for the loading state — summary
/// card plus two review cards so layout doesn't jump on load.
class ReviewsSectionSkeleton extends StatelessWidget {
  const ReviewsSectionSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ShimmerSkeleton.line(width: 100, height: 20),
          const SizedBox(height: 12),
          // Summary card.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: <Widget>[
                ShimmerSkeleton.block(width: 72, height: 64),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    children: <Widget>[
                      for (int i = 0; i < 3; i++) ...<Widget>[
                        if (i > 0) const SizedBox(height: 8),
                        ShimmerSkeleton.line(width: double.infinity, height: 6),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Two review cards.
          for (int i = 0; i < 2; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      ShimmerSkeleton.circle(size: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ShimmerSkeleton.line(width: 120, height: 14),
                      ),
                      ShimmerSkeleton.line(width: 40, height: 12),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ShimmerSkeleton.line(width: double.infinity),
                  const SizedBox(height: 4),
                  ShimmerSkeleton.line(width: 220),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
