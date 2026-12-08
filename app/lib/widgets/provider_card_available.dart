import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../models/service_provider_model.dart';
import 'verified_badge.dart';

/// Vertical provider card (§10.1) with photo, verified badge, rating,
/// location, **Next Slot** badge, starting price in ETB, and an explicit
/// "Book" action button.
///
/// Card-level tap opens the provider; the Book button stops propagation and
/// starts the booking flow directly (§21).
class ProviderCardAvailable extends StatelessWidget {
  const ProviderCardAvailable({
    super.key,
    required this.provider,
    this.onTap,
    required this.onBook,
  });

  final ServiceProviderModel provider;
  final VoidCallback? onTap;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    return Container(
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _ProviderPhoto(imageUrl: provider.imageUrl),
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
                    // Location + open/closed dot.
                    Row(
                      children: <Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: provider.isOpen
                                ? AppColors.success
                                : AppColors.error,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            provider.location,
                            style: AppTypography.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Rating row. The star glyph and punctuation are noise to a
                    // screen reader, so the row is announced as one sentence.
                    Semantics(
                      label: 'Rated ${provider.rating.toStringAsFixed(1)} out '
                          'of 5 from ${provider.reviewCount} reviews',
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
                          Text(
                            '(${provider.reviewCount})',
                            style: AppTypography.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Next Slot badge.
                    if (provider.nextSlot != null) ...<Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Next slot · ${provider.nextSlot}',
                          style: AppTypography.labelSmall.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    // Price + Book action row.
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            provider.formattedPrice,
                            style: AppTypography.bodyMedium.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        SizedBox(
                          height: 40,
                          child: FilledButton(
                            onPressed: onBook,
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Book'),
                          ),
                        ),
                      ],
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

/// 16:10 photo area with `surfaceAlt` placeholder (§10.1).
class _ProviderPhoto extends StatelessWidget {
  const _ProviderPhoto({required this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 10,
      child: Container(
        color: AppColors.surfaceAlt,
        child: (imageUrl == null || imageUrl!.isEmpty)
            ? Center(
                child: Icon(
                  Icons.image_outlined,
                  size: 32,
                  color: AppColors.textPlaceholder,
                ),
              )
            : Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                // The photo adds nothing beyond the card's text for a screen
                // reader, so keep it out of the accessibility tree.
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => Center(
                  child: Icon(
                    Icons.image_outlined,
                    size: 32,
                    color: AppColors.textPlaceholder,
                  ),
                ),
              ),
      ),
    );
  }
}
