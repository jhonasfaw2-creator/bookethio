import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import 'auth_widgets.dart' show AuthBackButton;

// The settings language shared by You, the Business tab and the pages they
// open, from the approved provider home prototype: a big title, rows with a
// soft violet icon tile, the current value under the name, hairlines between
// rows, and grey section words instead of boxed groups (Apple HIG, "Lists
// and tables": the row's content does the grouping, not a card around it).

/// The big page title used by the tabs (You, Business) and settings pages.
class SettingsTitle extends StatelessWidget {
  const SettingsTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: AppTypography.display.copyWith(
        fontSize: 34,
        height: 40 / 34,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.9,
        color: AppColors.textPrimary,
      ),
    ),
  );
}

/// Grey words over a run of rows ("Settings", "Support").
class SettingsLabel extends StatelessWidget {
  const SettingsLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 4),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppTypography.labelLarge.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
    ),
  );
}

/// One settings row: a violet icon tile, the name, the current value under
/// it, and a caret (or a control).
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    this.icon,
    required this.title,
    this.value,
    this.onTap,
    this.trailing,
    this.attention = false,
    this.destructive = false,
    this.divider = true,
  });

  final IconData? icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;
  final Widget? trailing;

  /// The value needs doing (payout not set): it reads in violet.
  final bool attention;
  final bool destructive;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final Color ink = destructive ? AppColors.error : AppColors.textPrimary;
    return Semantics(
      button: onTap != null && trailing == null,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: divider
                ? const Border(bottom: BorderSide(color: AppColors.border))
                : null,
          ),
          child: Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: destructive
                        ? AppColors.errorSoft
                        : AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon!,
                    size: 20,
                    color: destructive ? AppColors.error : AppColors.primary,
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AppTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w500,
                        color: ink,
                      ),
                    ),
                    if (value != null)
                      Text(
                        value!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySmall.copyWith(
                          color: attention
                              ? AppColors.primaryHover
                              : AppColors.textSecondary,
                          fontWeight: attention ? FontWeight.w600 : null,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ??
                  (onTap == null || destructive
                      ? const SizedBox.shrink()
                      : const Icon(
                          BotaIcons.caretRight,
                          size: 16,
                          color: AppColors.textPlaceholder,
                        )),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fade and rise once on first build, 40 ms apart (the prototype's stagger).
/// Shows at once under Reduce motion.
class RiseIn extends StatelessWidget {
  const RiseIn({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduceMotionOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 400 + index * 40),
      curve: Interval(
        (index * 40) / (400 + index * 40),
        1,
        curve: AppMotion.emDec,
      ),
      builder: (BuildContext context, double t, Widget? child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// A page opened from a settings row: the round back button, the big title,
/// an optional line under it, then [children] as one scrolling list.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final List<Widget> all = <Widget>[
      SettingsTitle(title),
      if (subtitle != null) ...<Widget>[
        const SizedBox(height: 8),
        Text(
          subtitle!,
          style: AppTypography.bodyLarge.copyWith(
            color: AppColors.textSecondary,
            height: 22 / 16,
          ),
        ),
      ],
      const SizedBox(height: 14),
      ...children,
    ];
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 6),
              child: AuthBackButton(
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: <Widget>[
                  for (int i = 0; i < all.length; i++)
                    i > 12 ? all[i] : RiseIn(index: i, child: all[i]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One choice in [showChoiceSheet].
class Choice<T> {
  const Choice(this.value, this.title, {this.subtitle});

  final T value;
  final String title;
  final String? subtitle;
}

/// A sheet listing [choices], the current one ticked in ink (choices are
/// ink across the app; violet is kept for the main button). Pops with the
/// chosen value, or null.
Future<T?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<Choice<T>> choices,
  required T current,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    barrierColor: AppColors.backdrop,
    builder: (BuildContext sheet) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheet).height * 0.75,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: AppTypography.titleLarge.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              children: <Widget>[
                for (int i = 0; i < choices.length; i++)
                  _ChoiceRow<T>(
                    choice: choices[i],
                    selected: choices[i].value == current,
                    divider: i < choices.length - 1,
                    onTap: () => Navigator.pop(sheet, choices[i].value),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.choice,
    required this.selected,
    required this.divider,
    required this.onTap,
  });

  final Choice<T> choice;
  final bool selected;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: divider
              ? const Border(bottom: BorderSide(color: AppColors.border))
              : null,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    choice.title,
                    style: AppTypography.bodyLarge.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (choice.subtitle != null)
                    Text(
                      choice.subtitle!,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            AnimatedOpacity(
              opacity: selected ? 1 : 0,
              duration: AppMotion.durationOf(
                context,
                const Duration(milliseconds: 180),
              ),
              child: const Icon(
                BotaIcons.checkCircleFill,
                size: 22,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The header for pages opened from a tab: the round back button, the title
/// in bold on the left, white with no shadow, and a hairline once the page
/// scrolls under it. Replaces Material's default AppBar on BOTA pages.
class BotaAppBar extends StatelessWidget implements PreferredSizeWidget {
  const BotaAppBar({super.key, required this.title, this.actions, this.bottom});

  final String title;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize =>
      Size.fromHeight(64 + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final bool canPop = Navigator.of(context).canPop();
    return AppBar(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 64,
      automaticallyImplyLeading: false,
      leadingWidth: canPop ? 68 : 0,
      leading: canPop
          ? Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Center(
                child: AuthBackButton(
                  onPressed: () => Navigator.maybePop(context),
                ),
              ),
            )
          : null,
      centerTitle: false,
      titleSpacing: canPop ? 6 : 20,
      title: Semantics(
        header: true,
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.titleLarge.copyWith(
            fontSize: 22,
            height: 28 / 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      actions: actions,
      bottom: bottom,
      notificationPredicate: (ScrollNotification n) => n.depth == 0,
      shape: const Border(bottom: BorderSide(color: Colors.transparent)),
    );
  }
}

/// The text-field look used across BOTA (the grouped-field outline as a
/// single field): white, 14 px corners, a grey hairline, an ink ring when
/// focused, red when wrong. For forms that need TextFormField validation.
InputDecoration botaInput({String? hint, String? label, String? prefix}) {
  OutlineInputBorder line(Color c, double w) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c, width: w),
  );
  return InputDecoration(
    hintText: hint,
    labelText: label,
    prefixText: prefix,
    filled: true,
    fillColor: AppColors.surface,
    hintStyle: AppTypography.bodyLarge.copyWith(
      color: AppColors.textPlaceholder,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: line(AppColors.borderStrong, 1),
    enabledBorder: line(AppColors.borderStrong, 1),
    focusedBorder: line(AppColors.textPrimary, 2),
    errorBorder: line(AppColors.error, 1),
    focusedErrorBorder: line(AppColors.error, 2),
  );
}

/// A choice pill: ink when chosen (choices are ink across the app; violet
/// is kept for the main button).
class InkPill extends StatelessWidget {
  const InkPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.durationOf(
          context,
          const Duration(milliseconds: 160),
        ),
        constraints: const BoxConstraints(minHeight: 40, minWidth: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.textPrimary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.textPrimary : AppColors.borderStrong,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.labelLarge.copyWith(
            color: selected ? AppColors.onPrimary : AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

/// A field-shaped row that opens a choice (category, bank, area): the label
/// small above, the current value, and a caret.
class PickField extends StatelessWidget {
  const PickField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.borderStrong),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: AppTypography.labelMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      value ?? 'Choose',
                      style: AppTypography.bodyLarge.copyWith(
                        color: value == null
                            ? AppColors.textPlaceholder
                            : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                BotaIcons.caretDown,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
