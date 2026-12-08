import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/app_motion.dart';

/// Shimmer skeleton primitives (§16) for provider cards and category rows.
///
/// A single subtle opacity pulse — deliberately no sliding-gradient sweep,
/// which costs frames on the low-end devices this app targets.
class ShimmerSkeleton extends StatefulWidget {
  const ShimmerSkeleton({
    super.key,
    this.width,
    this.height = 12,
    this.radius = 8,
    this.shape = BoxShape.rectangle,
  });

  final double? width;
  final double height;
  final double radius;
  final BoxShape shape;

  /// Full-width rounded line, 12px tall.
  factory ShimmerSkeleton.line({double? width, double height = 12}) =>
      ShimmerSkeleton(width: width, height: height);

  /// Circle (avatars, icons).
  factory ShimmerSkeleton.circle({double size = 48}) => ShimmerSkeleton(
        width: size,
        height: size,
        shape: BoxShape.circle,
        radius: size / 2,
      );

  /// Rounded block (images, thumbnails).
  factory ShimmerSkeleton.block({double? width, double height = 100}) =>
      ShimmerSkeleton(width: width, height: height);

  @override
  State<ShimmerSkeleton> createState() => _ShimmerSkeletonState();
}

class _ShimmerSkeletonState extends State<ShimmerSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  /// Start or stop the pulse with the platform reduce-motion setting. An
  /// endlessly repeating animation is exactly what that setting exists to
  /// suppress (and stopping it also saves the frames).
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduceMotionOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  late final Animation<double> _opacity = Tween<double>(
    begin: 0.5,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduceMotionOf(context)) {
      // Static placeholder at mid-opacity — still reads as "loading".
      return _skeletonBox();
    }
    return FadeTransition(opacity: _opacity, child: _skeletonBox());
  }

  Widget _skeletonBox() {
    return Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        shape: widget.shape,
        borderRadius: widget.shape == BoxShape.rectangle
            ? BorderRadius.circular(widget.radius)
            : null,
      ),
    );
  }
}

/// Skeleton replica of a provider card (§10.1) — mirrors the real card's
/// layout 1:1 so content doesn't jump when loading completes.
class ProviderCardSkeleton extends StatelessWidget {
  const ProviderCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Image block (16:10).
          ShimmerSkeleton.block(width: double.infinity, height: 100),
          const SizedBox(height: 8),
          // Name row.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              ShimmerSkeleton.line(width: 140, height: 16),
              ShimmerSkeleton.line(width: 40, height: 12),
            ],
          ),
          const SizedBox(height: 8),
          ShimmerSkeleton.line(width: 180, height: 12),
          const SizedBox(height: 8),
          ShimmerSkeleton.line(width: 90, height: 12),
        ],
      ),
    );
  }
}

/// Skeleton replica of a popular-rail card (§19.1) — fixed 200px width
/// matching [ProviderCardPopular] so the rail doesn't jump on load.
class PopularCardSkeleton extends StatelessWidget {
  const PopularCardSkeleton({super.key, this.width = 200});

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
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ShimmerSkeleton.block(width: double.infinity, height: 90),
          const SizedBox(height: 8),
          ShimmerSkeleton.line(width: 120, height: 14),
          const SizedBox(height: 8),
          ShimmerSkeleton.line(width: double.infinity, height: 12),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              ShimmerSkeleton.line(width: 48, height: 12),
              ShimmerSkeleton.line(width: 40, height: 12),
            ],
          ),
        ],
      ),
    );
  }
}

/// Skeleton row for the category quick-tile grid (§19.1).
class CategoryTileSkeleton extends StatelessWidget {
  const CategoryTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ShimmerSkeleton.circle(size: 40),
          const SizedBox(height: 8),
          ShimmerSkeleton.line(width: 56, height: 12),
        ],
      ),
    );
  }
}
