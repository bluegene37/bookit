// Gene - Dec, 25, 2026: zero-dependency animated shimmer skeletons respecting reduced-motion settings
import 'package:flutter/material.dart';

import '../theme/neumorphic_colors.dart';

class ShimmerBox extends StatefulWidget {
  final double? width;
  final double height;
  final double borderRadius;

  const ShimmerBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 12,
  });

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      _controller?.dispose();
      _controller = null;
      /*
    } else if (_controller == null) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1350),
      )..repeat();
    }
    */
      // Gene - Dec, 30, 2026: use ??= assignment when creating shimmer controller
    } else {
      _controller ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1350),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark
        ? const Color(0xFF232836)
        : const Color(0xFFE2E8F0);
    final highlightColor = isDark
        ? const Color(0xFF31384B)
        : const Color(0xFFF1F5F9);

    final ctrl = _controller;
    if (ctrl == null) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      );
    }

    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final slide = (ctrl.value * 2.0) - 1.0;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment(-1.0 + slide, -0.2),
              end: Alignment(1.0 + slide, 0.2),
              colors: [baseColor, highlightColor, baseColor],
              stops: const [0.15, 0.5, 0.85],
            ),
          ),
        );
      },
    );
  }
}

class DiscoveryCardSkeletonList extends StatelessWidget {
  final int itemCount;

  const DiscoveryCardSkeletonList({super.key, this.itemCount = 3});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark
        ? NeumorphicColors.darkSurface
        : NeumorphicColors.lightSurface;
    final border = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    return ExcludeSemantics(
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(height: 16),
        itemBuilder: (context, _) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: border),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerBox(height: 144, borderRadius: 16),
                SizedBox(height: 14),
                ShimmerBox(width: 210, height: 18, borderRadius: 8),
                SizedBox(height: 8),
                ShimmerBox(width: 150, height: 13, borderRadius: 6),
                SizedBox(height: 12),
                Row(
                  children: [
                    ShimmerBox(width: 112, height: 26, borderRadius: 14),
                    SizedBox(width: 10),
                    ShimmerBox(width: 78, height: 26, borderRadius: 14),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class StorefrontDetailSkeleton extends StatelessWidget {
  const StorefrontDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                ShimmerBox(height: 200, borderRadius: 20),
                SizedBox(height: 18),
                ShimmerBox(width: 240, height: 24, borderRadius: 8),
                SizedBox(height: 10),
                ShimmerBox(width: 180, height: 14, borderRadius: 6),
                SizedBox(height: 18),
                ShimmerBox(height: 76, borderRadius: 16),
                SizedBox(height: 12),
                ShimmerBox(height: 76, borderRadius: 16),
                SizedBox(height: 12),
                ShimmerBox(height: 76, borderRadius: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BookingCardSkeletonList extends StatelessWidget {
  final int itemCount;

  const BookingCardSkeletonList({super.key, this.itemCount = 3});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark
        ? NeumorphicColors.darkSurface
        : NeumorphicColors.lightSurface;

    return ExcludeSemantics(
      child: ListView.separated(
        padding: const EdgeInsets.all(20),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (context, _) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShimmerBox(width: 180, height: 18, borderRadius: 6),
              SizedBox(height: 8),
              ShimmerBox(width: 130, height: 13, borderRadius: 6),
              SizedBox(height: 12),
              ShimmerBox(height: 36, borderRadius: 10),
            ],
          ),
        ),
      ),
    );
  }
}
