import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/service_provider_model.dart';
import 'verified_badge.dart';

/// Horizontally scrollable "popular" provider card (§19.1 nearby rail).
///
/// Fixed 200px width so a ListView can lay these out in a horizontal rail.
/// Shows image, name, verified badge, rating, distance, and starting price —
/// no Book button (booking always starts from the detail page or the
/// available card).
class ProviderCardPopular extends StatelessWidget {
  const ProviderCardPopular({
    super.key,
    required this.provider,
    this.onTap,
    this.width = 200,
  });

  final ServiceProviderModel provider;
  final VoidCallback? onTap;

  /// Fixed card width for horizontal rails.
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Image (16:10 of card width).
              AspectRatio(
                aspectRatio: 16 / 10,
                child: Container(
                  color: AppColors.surfaceAlt,
                  child:
                      (provider.imageUrl == null || provider.imageUrl!.isEmpty)
                          ? Icon(
                              Icons.image_outlined,
                              size: 32,
                              color: AppColors.textPlaceholder,
                            )
                          : Image.network(
                              provider.imageUrl!,
                              fit: BoxFit.cover,
                              // Decorative: the card's text carries the meaning.
                              excludeFromSemantics: true,
                              errorBuilder: (_, _, _) => Icon(
                                Icons.image_outlined,
                                size: 32,
                                color: AppColors.textPlaceholder,
                              ),
                            ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Name + verified badge.
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            provider.name,
                            style: AppTypography.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (provider.isVerified) ...<Widget>[
                          const SizedBox(width: 4),
                          const VerifiedBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Category · location meta line.
                    Text(
                      '${provider.category.titleEn} · ${provider.location}',
                      style: AppTypography.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    // Rating + distance, announced as one sentence rather
                    // than "star 4 point 8 open paren 128".
                    Semantics(
                      label: <String>[
                        'Rated ${provider.rating.toStringAsFixed(1)} out of 5',
                        'from ${provider.reviewCount} reviews',
                        if (provider.distanceKm != null)
                          '${provider.distanceKm!.toStringAsFixed(1)} km away',
                      ].join(', '),
                      excludeSemantics: true,
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: AppColors.star,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            provider.rating.toStringAsFixed(1),
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 4),
                          // Expanded so long review counts ellipsize instead of
                          // overflowing at the 200px rail-card width.
                          Expanded(
                            child: Text(
                              '(${provider.reviewCount})',
                              style: AppTypography.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (provider.distanceKm != null) ...<Widget>[
                            const SizedBox(width: 8),
                            Text(
                              '${provider.distanceKm!.toStringAsFixed(1)} km',
                              style: AppTypography.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Starting price.
                    Text(
                      provider.formattedPrice,
                      style: AppTypography.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
