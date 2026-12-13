import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';
import '../design_system/widgets/pen_loader.dart';

/// Pull to refresh that writes the Ribbon B as one pen line while the
/// finger pulls (complete at [trigger] points), then loops the pen loader
/// until [onRefresh] finishes (approved prototype, FOUNDATIONS "Branded
/// loader"). Works with clamping (Android) and bouncing (iOS) scrolling.
class PenRefresh extends StatefulWidget {
  const PenRefresh({
    super.key,
    required this.child,
    required this.onRefresh,
    this.topOffset = 0,
    this.trigger = 72,
  });

  final Widget child;
  final Future<void> Function() onRefresh;

  /// Where the mark sits below the top (under a pinned header).
  final double topOffset;
  final double trigger;

  @override
  State<PenRefresh> createState() => _PenRefreshState();
}

class _PenRefreshState extends State<PenRefresh>
    with SingleTickerProviderStateMixin {
  double _pull = 0;
  bool _busy = false;
  bool _armed = false;
  late final AnimationController _back = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..addListener(() => setState(() => _pull = _from * (1 - _back.value)));
  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _set(double v) {
    final double next = v.clamp(0.0, widget.trigger * 1.5);
    final bool armed = next >= widget.trigger;
    if (armed && !_armed) HapticFeedback.selectionClick();
    setState(() {
      _pull = next;
      _armed = armed;
    });
  }

  Future<void> _release() async {
    if (_busy) return;
    if (_armed) {
      setState(() => _busy = true);
      try {
        await widget.onRefresh();
      } finally {
        if (mounted) {
          setState(() {
            _busy = false;
            _armed = false;
          });
          _settle();
        }
      }
    } else {
      _settle();
    }
  }

  void _settle() {
    if (_pull == 0) return;
    _from = _pull;
    _back.forward(from: 0);
  }

  bool _onScroll(ScrollNotification n) {
    if (_busy || n.depth != 0) return false;
    if (n is OverscrollNotification &&
        n.dragDetails != null &&
        n.overscroll < 0) {
      // Clamping scroll (Android): the pull arrives as overscroll at the top.
      _back.stop();
      _set(_pull - n.overscroll * 0.5);
    } else if (n is ScrollUpdateNotification && n.dragDetails != null) {
      if (n.metrics.pixels < 0) {
        // Bouncing scroll (iOS): the list itself goes below zero.
        _set(-n.metrics.pixels);
      } else if (_pull > 0 && (n.scrollDelta ?? 0) > 0) {
        _set(_pull - (n.scrollDelta ?? 0));
      }
    } else if (n is ScrollEndNotification ||
        (n is UserScrollNotification && n.direction.name == 'idle')) {
      _release();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final double shown = _busy ? widget.trigger : _pull;
    final double t = (shown / widget.trigger).clamp(0.0, 1.0);
    final bool reduce = AppMotion.reduceMotionOf(context);
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: <Widget>[
          widget.child,
          if (shown > 0)
            Positioned(
              top: widget.topOffset + 8 + (reduce ? 0 : 24 * t),
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Opacity(
                    opacity: t,
                    child: Semantics(
                      label: _busy ? 'Refreshing' : 'Pull to refresh',
                      liveRegion: _busy,
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          shape: BoxShape.circle,
                          boxShadow: AppColors.elevationMedium,
                        ),
                        child: _busy
                            ? const PenLoader(size: 30, semanticsLabel: '')
                            : PenMark(progress: t, size: 30),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
