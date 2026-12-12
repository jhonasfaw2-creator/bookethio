import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../app_colors.dart';
import '../app_motion.dart';
import '../app_typography.dart';

/// Which look a [BotaButton] takes.
enum BotaButtonStyle {
  /// Violet pill: the one main action on a screen.
  primary,

  /// White pill with a 1 px ink outline: the second choice.
  ghost,
}

/// BOTA's 52 px pill button, matching `.pri` and `.ghost` in the prototypes.
///
/// * Press: scales to 0.97 on a snappy spring and springs back on release.
/// * Disabled ([onPressed] null): quiet grey fill, grey label.
/// * Becoming enabled: one light sweep across the button, so the person
///   sees that the step is now ready (the prototypes' "shine").
/// * [loading]: the label gives way to three pulsing dots and taps are
///   ignored.
///
/// Under Reduce motion there is no scale, no sweep, and the dots hold still.
class BotaButton extends StatefulWidget {
  const BotaButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = BotaButtonStyle.primary,
    this.loading = false,
    this.icon,
    this.expand = true,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final BotaButtonStyle style;
  final bool loading;
  final IconData? icon;

  /// Fill the available width (the default, like the prototypes' footers).
  final bool expand;

  /// What a screen reader says while [loading], e.g. "Booking…".
  final String? semanticsLabel;

  @override
  State<BotaButton> createState() => _BotaButtonState();
}

class _BotaButtonState extends State<BotaButton> with TickerProviderStateMixin {
  // Scale is driven by a spring, so a quick tap still lands softly.
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final AnimationController _dots = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  bool get _enabled => widget.onPressed != null && !widget.loading;

  @override
  void initState() {
    super.initState();
    if (widget.loading) _dots.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(BotaButton old) {
    super.didUpdateWidget(old);
    final bool reduce = AppMotion.reduceMotionOf(context);
    if (old.onPressed == null && widget.onPressed != null && !reduce) {
      _shine.forward(from: 0);
    }
    if (widget.loading && !_dots.isAnimating && !reduce) {
      _dots.repeat(reverse: true);
    } else if (!widget.loading && _dots.isAnimating) {
      _dots.stop();
    }
  }

  @override
  void dispose() {
    _scale.dispose();
    _shine.dispose();
    _dots.dispose();
    super.dispose();
  }

  void _springTo(double target) {
    if (AppMotion.reduceMotionOf(context)) return;
    _scale.animateWith(
      SpringSimulation(AppMotion.springSnappy, _scale.value, target, 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool primary = widget.style == BotaButtonStyle.primary;
    final bool showEnabledLook = widget.onPressed != null;
    final Color fill = primary
        ? (showEnabledLook ? AppColors.primary : AppColors.disabledFill)
        : AppColors.surface;
    final Color fg = primary
        ? (showEnabledLook ? AppColors.onPrimary : AppColors.textPlaceholder)
        : (showEnabledLook ? AppColors.textPrimary : AppColors.textPlaceholder);
    final BorderSide side = primary
        ? BorderSide.none
        : BorderSide(
            color: showEnabledLook
                ? AppColors.textPrimary
                : AppColors.borderStrong,
          );

    final Widget content = widget.loading
        ? _Dots(controller: _dots, color: fg)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (widget.icon != null) ...<Widget>[
                Icon(widget.icon, size: 20, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.button.copyWith(color: fg),
                ),
              ),
            ],
          );

    final Widget button = AnimatedContainer(
      duration: AppMotion.durationOf(
        context,
        const Duration(milliseconds: 200),
      ),
      curve: AppMotion.std,
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 26),
      decoration: ShapeDecoration(
        color: fill,
        shape: StadiumBorder(side: side),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          content,
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _shine,
                builder: (context, _) => _shine.isAnimating
                    ? _ShineSweep(t: AppMotion.emDec.transform(_shine.value))
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.loading ? (widget.semanticsLabel ?? widget.label) : null,
      excludeSemantics: widget.loading,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => _springTo(0.97) : null,
        onTapUp: _enabled ? (_) => _springTo(1) : null,
        onTapCancel: _enabled ? () => _springTo(1) : null,
        onTap: _enabled ? widget.onPressed : null,
        child: AnimatedBuilder(
          animation: _scale,
          builder: (context, child) =>
              Transform.scale(scale: _scale.value, child: child),
          child: widget.expand
              ? SizedBox(width: double.infinity, child: button)
              : button,
        ),
      ),
    );
  }
}

/// A soft diagonal band of light that crosses the button once.
class _ShineSweep extends StatelessWidget {
  const _ShineSweep({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    // Same stops as the CSS: transparent 35%, white .5 at 50%, transparent 65%,
    // slid from fully left to fully right.
    final double shift = -1.3 + 2.6 * t;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment(-1 + shift, -0.4),
          end: Alignment(1 + shift, 0.4),
          colors: const <Color>[
            Color(0x00FFFFFF),
            Color(0x80FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: const <double>[0.35, 0.5, 0.65],
        ),
      ),
    );
  }
}

/// Three 7 px dots that pulse one after another, like the prototypes.
class _Dots extends StatelessWidget {
  const _Dots({required this.controller, required this.color});

  final AnimationController controller;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List<Widget>.generate(3, (i) {
          // Stagger each dot by 130 ms of an 800 ms cycle.
          final double phase = (controller.value + i * 0.16) % 1.0;
          final double opacity = controller.isAnimating
              ? 0.25 + 0.75 * (1 - (2 * phase - 1).abs())
              : 0.6;
          return Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : 5),
            child: Opacity(
              opacity: opacity,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
