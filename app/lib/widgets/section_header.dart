import 'package:flutter/material.dart';

import '../design_system/app_typography.dart';

/// Section title with an optional "See all" trailing button (§19.1).
///
/// The trailing control is a 48px-min-height tertiary action; pass
/// [onSeeAll] only when a destination actually exists — the button hides
/// itself otherwise so sections never show dead affordances.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.onSeeAll,
    this.seeAllLabel = 'See all',
  });

  /// Section title, rendered in `titleMedium` (20/28 600).
  final String title;

  /// Invoked when the trailing "See all" is tapped; omit to hide it.
  final VoidCallback? onSeeAll;

  /// Overridable label for localization ("ሁሉንም ይመልከቱ").
  final String seeAllLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            // Marked as a heading so screen readers can jump between sections.
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: AppTypography.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(seeAllLabel),
            ),
        ],
      ),
    );
  }
}
