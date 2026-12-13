import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/glass_surface.dart';

/// Height of the floating bar; screens pad their lists by this plus margins.
const double kBotaTabBarHeight = 62;

/// Space a screen must leave at the bottom so its last item clears the bar.
const double kBotaTabBarClearance = kBotaTabBarHeight + 22;

/// One tab in [BotaTabBar].
class BotaTab {
  const BotaTab({required this.label, this.icon, this.initials});

  final String label;

  /// Glyph drawn in the violet gradient when selected, grey otherwise.
  final IconData? icon;

  /// Shown in a small round avatar instead of [icon] (the You tab).
  final String? initials;
}

/// The floating glass tab bar from the Home prototype: a glass pill on the
/// left with the tabs (the selected one sits in a brighter lens and shows
/// its label), and a round glass search button on the right, as iOS 26
/// places search.
class BotaTabBar extends StatelessWidget {
  const BotaTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelect,
    this.onSearch,
    this.searchSelected = false,
  });

  final List<BotaTab> tabs;

  /// Index into [tabs]; ignored while [searchSelected].
  final int selected;
  final ValueChanged<int> onSelect;

  /// Draws the round search button when set; the business side has none.
  final VoidCallback? onSearch;
  final bool searchSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        GlassSurface(
          child: SizedBox(
            height: kBotaTabBarHeight,
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (int i = 0; i < tabs.length; i++)
                    _TabButton(
                      tab: tabs[i],
                      selected: !searchSelected && i == selected,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onSelect(i);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
        const Spacer(),
        if (onSearch != null)
          Semantics(
            button: true,
            selected: searchSelected,
            label: 'Search',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onSearch!();
              },
              child: GlassSurface(
                borderRadius: BorderRadius.circular(kBotaTabBarHeight / 2),
                child: SizedBox.square(
                  dimension: kBotaTabBarHeight,
                  child: Icon(
                    BotaIcons.magnifyingGlass,
                    size: 24,
                    color: searchSelected
                        ? AppColors.primary
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final BotaTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Duration d = AppMotion.durationOf(
      context,
      const Duration(milliseconds: 320),
    );
    final Widget glyph = tab.initials != null
        ? AnimatedContainer(
            duration: d,
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? AppColors.primarySoft : const Color(0xFFE4E4E8),
              border: Border.all(
                color: selected ? AppColors.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: tab.initials!.isEmpty
                ? Icon(
                    BotaIcons.userFill,
                    size: 16,
                    color: selected
                        ? AppColors.primaryHover
                        : AppColors.textSecondary,
                  )
                : Text(
                    tab.initials!,
                    style: AppTypography.labelSmall.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? AppColors.primaryHover
                          : AppColors.textSecondary,
                    ),
                  ),
          )
        : ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (Rect r) => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: selected
                  ? const <Color>[Color(0xFFC6A6F4), AppColors.primary]
                  : const <Color>[Color(0xFF8E8E94), Color(0xFF8E8E94)],
            ).createShader(r),
            child: Icon(tab.icon, size: 26, color: Colors.white),
          );

    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: d,
          curve: AppMotion.emDec,
          height: 48,
          padding: EdgeInsets.symmetric(horizontal: selected ? 16 : 14),
          decoration: BoxDecoration(
            // The brighter glass lens under the selected tab.
            color: selected ? const Color(0xF2FFFFFF) : const Color(0x00FFFFFF),
            borderRadius: BorderRadius.circular(24),
            boxShadow: selected
                ? const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x121E0A3C),
                      blurRadius: 8,
                      offset: Offset(0, 1),
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AnimatedScale(
                scale: selected ? 1 : 0.92,
                duration: d,
                curve: Curves.elasticOut,
                child: glyph,
              ),
              AnimatedSize(
                duration: d,
                curve: AppMotion.emDec,
                child: selected
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          tab.label,
                          maxLines: 1,
                          style: AppTypography.labelLarge,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
