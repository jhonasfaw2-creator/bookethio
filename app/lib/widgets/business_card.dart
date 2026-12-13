import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/glass_icon.dart';
import '../design_system/widgets/glass_surface.dart';
import '../models/service_provider_model.dart';
import '../services/links.dart';

/// A business on Home: photo (or a tinted glass-icon placeholder), the next
/// free time and a save heart over it, then name, rating and where it is.
///
/// [wide] is the full-width "Top rated" card, which also shows the price;
/// otherwise it is the 236 px card of the "Popular" rail.
class BusinessCard extends StatelessWidget {
  const BusinessCard({
    super.key,
    required this.provider,
    required this.onTap,
    required this.saved,
    required this.onToggleSave,
    this.wide = false,
  });

  final ServiceProviderModel provider;
  final VoidCallback onTap;
  final bool saved;
  final VoidCallback onToggleSave;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ServiceProviderModel p = provider;
    final GlassKind kind = glassKindFor(p.category.titleEn);
    final String area = p.location.split(',').first.trim();
    final String meta = <String>[
      p.category.titleFor(Localizations.localeOf(context)),
      if (area.isNotEmpty) area,
      if (p.distanceKm != null) distanceLabel(p.distanceKm!),
      if (wide && p.nextSlot != null) 'Next free ${p.nextSlot}',
    ].join(' · ');
    // Like Airbnb's "Guest favourite": only when the reviews back it up.
    final bool loved = p.rating >= 4.8 && p.reviewCount >= 10;

    final Widget photo = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: AspectRatio(
        aspectRatio: wide ? 4 / 3.3 : 236 / 140,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _Picture(provider: p, kind: kind, wide: wide),
            if (wide && loved)
              const Positioned(
                left: 12,
                top: 12,
                child: _Tag('Loved by customers'),
              ),
            if (!wide && p.nextSlot != null)
              Positioned(
                left: 10,
                top: 10,
                child: GlassSurface(
                  borderRadius: BorderRadius.circular(15),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          BotaIcons.clock,
                          size: 14,
                          color: AppColors.textPrimary,
                        ),
                        const SizedBox(width: 5),
                        // Clear of the heart button on the 236 px card.
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 140),
                          child: Text(
                            p.nextSlotShort ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.labelMedium.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(
              right: 8,
              top: 8,
              child: _HeartButton(saved: saved, onTap: onToggleSave),
            ),
          ],
        ),
      ),
    );

    return Semantics(
      button: true,
      label:
          '${p.name}. $meta. ${p.ratingSemantics}.'
          '${p.nextSlot != null ? ' Next free ${p.nextSlot}.' : ''}',
      onLongPressHint: 'Show quick actions',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: () => _quickActions(context),
        child: SizedBox(
          width: wide ? double.infinity : 236,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              photo,
              const SizedBox(height: 10),
              ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.titleSmall.copyWith(
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (!p.isNew) ...<Widget>[
                          const Icon(
                            BotaIcons.starFill,
                            size: 13,
                            color: AppColors.star,
                          ),
                          const SizedBox(width: 3),
                        ],
                        Text(
                          wide && !p.isNew
                              ? '${p.ratingText} ${p.reviewCountText}'
                              : p.ratingText,
                          style: AppTypography.bodyMedium.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodySmall,
                    ),
                    if (wide && p.startingPriceETB > 0) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        p.formattedPrice,
                        style: AppTypography.bodyMedium.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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

/// The business's own photo, or a soft tint of its category colour with the
/// glass icon, the honest placeholder from the prototype.
class _Picture extends StatelessWidget {
  const _Picture({
    required this.provider,
    required this.kind,
    required this.wide,
  });

  final ServiceProviderModel provider;
  final GlassKind kind;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final Widget placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            kind.light.withValues(alpha: 0.18),
            kind.light.withValues(alpha: 0.42),
          ],
        ),
      ),
      child: Align(
        alignment: const Alignment(0.72, 0.55),
        child: BotaGlassIcon(kind, size: wide ? 104 : 80),
      ),
    );
    final String? url = provider.imageUrl;
    if (url == null || url.isEmpty) return placeholder;
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => placeholder,
      frameBuilder: (context, child, frame, sync) => sync || frame != null
          ? child
          : const ColoredBox(color: AppColors.surfaceAlt),
    );
  }
}

extension on BusinessCard {
  /// Hold a card: Book, Save, Share and Directions, at most one tap away
  /// (Apple HIG "Context menus": a few frequent actions, no repeats of the
  /// tap itself beyond the main one).
  Future<void> _quickActions(BuildContext context) async {
    HapticFeedback.mediumImpact();
    final ServiceProviderModel p = provider;
    final String where = p.fullAddress ?? p.location;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      barrierColor: AppColors.backdrop,
      builder: (BuildContext sheet) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                p.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              _Action(
                icon: BotaIcons.calendarPlusFill,
                label: 'Book',
                onTap: () {
                  Navigator.pop(sheet);
                  onTap();
                },
              ),
              _Action(
                icon: saved ? BotaIcons.heartFill : BotaIcons.heart,
                label: saved ? 'Remove from saved' : 'Save',
                onTap: () {
                  Navigator.pop(sheet);
                  onToggleSave();
                },
              ),
              _Action(
                icon: BotaIcons.shareNetworkFill,
                label: 'Share',
                onTap: () {
                  Navigator.pop(sheet);
                  SharePlus.instance.share(
                    ShareParams(
                      text:
                          '${p.name}, ${p.category.titleEn} in ${p.location}. '
                          'Book it on BOTA.',
                    ),
                  );
                },
              ),
              if (where.isNotEmpty)
                _Action(
                  icon: BotaIcons.navigationArrowFill,
                  label: 'Directions',
                  onTap: () {
                    Navigator.pop(sheet);
                    openLink(
                      context,
                      directionsTo(
                        name: p.name,
                        address: where,
                        lat: p.lat,
                        lng: p.lng,
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 52,
        child: Row(
          children: <Widget>[
            Icon(icon, size: 22, color: AppColors.textPrimary),
            const SizedBox(width: 14),
            Text(
              label,
              style: AppTypography.bodyLarge.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _HeartButton extends StatelessWidget {
  const _HeartButton({required this.saved, required this.onTap});

  final bool saved;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: saved,
      label: saved ? 'Saved' : 'Save',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: GlassSurface(
            borderRadius: BorderRadius.circular(17),
            child: SizedBox(
              width: 34,
              height: 34,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, a) =>
                    ScaleTransition(scale: a, child: child),
                child: Icon(
                  saved ? BotaIcons.heartFill : BotaIcons.heart,
                  key: ValueKey<bool>(saved),
                  size: 19,
                  color: saved ? AppColors.primary : AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small white label on a photo, e.g. "Loved by customers".
class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xF2FFFFFF),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x14000000), blurRadius: 6),
        ],
      ),
      child: Text(
        text,
        style: AppTypography.labelMedium.copyWith(color: AppColors.textPrimary),
      ),
    );
  }
}
