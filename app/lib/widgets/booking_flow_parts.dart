import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_typography.dart';
import '../design_system/bota_icons.dart';
import '../design_system/widgets/glass_icon.dart';
import '../design_system/widgets/glass_surface.dart';
import '../models/service_provider_model.dart';

/// Pieces shared by Review and pay, the pay step and "You're booked",
/// drawn from the approved booking prototype.

/// A white page with a glass bar on top (Back and a title) and, if given,
/// a floating glass bar at the bottom. [children] scroll between them.
class FlowPage extends StatelessWidget {
  const FlowPage({
    super.key,
    required this.title,
    required this.children,
    this.bottom,
    this.onBack,
  });

  final String title;
  final List<Widget> children;
  final Widget? bottom;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            // Short pages: build every part, so nothing waits on scroll.
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                pad.top + 64 + 12,
                20,
                pad.bottom + (bottom == null ? 24 : 120),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: pad.top + 64,
            child: GlassSurface(
              borderRadius: BorderRadius.zero,
              shadow: false,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.border)),
                ),
                child: Padding(
                  padding: EdgeInsets.only(top: pad.top),
                  child: Row(
                    children: <Widget>[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Back',
                        onPressed:
                            onBack ?? () => Navigator.of(context).maybePop(),
                        icon: const Icon(BotaIcons.caretLeft, size: 22),
                      ),
                      Expanded(
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: AppTypography.titleSmall.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 56),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (bottom != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: pad.bottom + 14,
              child: GlassSurface(
                borderRadius: BorderRadius.circular(28),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: bottom,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A section heading inside a flow page.
class FlowTitle extends StatelessWidget {
  const FlowTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppTypography.titleSmall.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// The booking at a glance: the business's tint and glass icon, its name
/// and the service, then label/value rows, and an optional Change link.
class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.provider,
    required this.serviceLine,
    required this.rows,
    this.onChange,
    this.footer,
  });

  final ServiceProviderModel provider;
  final String serviceLine;
  final List<(String, String)> rows;
  final VoidCallback? onChange;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final GlassKind kind = glassKindFor(provider.category.titleEn);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x0A1E0A3C),
            blurRadius: 14,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      kind.light.withValues(alpha: 0.22),
                      kind.light.withValues(alpha: 0.5),
                    ],
                  ),
                ),
                alignment: Alignment.center,
                child: BotaGlassIcon(kind, size: 40),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      provider.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleSmall.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      serviceLine,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFEFEFEF)),
          ),
          for (final (String label, String value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: 124,
                    child: Text(
                      label,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.right,
                      style: AppTypography.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (onChange != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onChange,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  foregroundColor: AppColors.textPrimary,
                  textStyle: AppTypography.bodyMedium.copyWith(
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                  ),
                ),
                child: const Text('Change'),
              ),
            ),
          ?footer,
        ],
      ),
    );
  }
}

/// One price line: label on the left, amount on the right. [strong] marks
/// what is paid now.
class PriceLine extends StatelessWidget {
  const PriceLine(this.label, this.value, {super.key, this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = AppTypography.bodyLarge.copyWith(
      fontSize: 15,
      fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
      color: AppColors.textPrimary,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

/// A plain paragraph in the flow's grey.
class FlowText extends StatelessWidget {
  const FlowText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppTypography.bodyMedium.copyWith(
      fontSize: 15,
      height: 22 / 15,
      color: const Color(0xFF4F4F4F),
    ),
  );
}

/// A soft grey note, with an optional action (Try again).
class FlowNotice extends StatelessWidget {
  const FlowNotice(this.text, {super.key, this.action, this.error = false});

  final String text;
  final Widget? action;
  final bool error;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: error ? AppColors.errorSoft : AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(
            text,
            style: AppTypography.bodyMedium.copyWith(
              color: error ? AppColors.error : AppColors.textPrimary,
            ),
          ),
        ),
        ?action,
      ],
    ),
  );
}
