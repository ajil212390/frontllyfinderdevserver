import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../screens/company/company_glass_theme.dart';

/// Smooth Liquid Glass shimmer sweep shared across skeleton loading placeholders.
class GlassShimmerScope extends StatefulWidget {
  final Widget child;

  const GlassShimmerScope({super.key, required this.child});

  @override
  State<GlassShimmerScope> createState() => _GlassShimmerScopeState();
}

class _GlassShimmerScopeState extends State<GlassShimmerScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ShimmerAnimationScope(
      animation: _controller,
      child: widget.child,
    );
  }
}

class _ShimmerAnimationScope extends InheritedWidget {
  final Animation<double> animation;

  const _ShimmerAnimationScope({
    required this.animation,
    required super.child,
  });

  static Animation<double>? of(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ShimmerAnimationScope>()
        ?.animation;
  }

  @override
  bool updateShouldNotify(_ShimmerAnimationScope oldWidget) =>
      animation != oldWidget.animation;
}

/// Animated shimmer bone shaped with Liquid Glass cool slate-blue tones.
class SkeletonBone extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;
  final EdgeInsetsGeometry? margin;

  const SkeletonBone({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 8,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final anim = _ShimmerAnimationScope.of(context);
    if (anim == null) {
      return Container(
        width: width,
        height: height,
        margin: margin,
        decoration: BoxDecoration(
          color: const Color(0xFFE1E8F5),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      );
    }
    return AnimatedBuilder(
      animation: anim,
      builder: (context, _) {
        final t = anim.value * 2.4 - 0.7;
        return Container(
          width: width,
          height: height,
          margin: margin,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            gradient: LinearGradient(
              begin: Alignment(t - 0.8, -0.2),
              end: Alignment(t + 0.8, 0.2),
              colors: const [
                Color(0xFFE1E8F5),
                Color(0xFFF6F9FF),
                Color(0xFFE1E8F5),
              ],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
        );
      },
    );
  }
}

/// Skeleton category chip row for the End User Store Finder home screen.
class StoreCategoryChipsSkeleton extends StatelessWidget {
  const StoreCategoryChipsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return GlassShimmerScope(
      child: Container(
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: CompanyGlassTokens.divider, width: 1),
          ),
        ),
        child: SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: const [
              _CategoryTabSkeleton(width: 72, isSelected: true),
              _CategoryTabSkeleton(width: 62),
              _CategoryTabSkeleton(width: 84),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryTabSkeleton extends StatelessWidget {
  final double width;
  final bool isSelected;

  const _CategoryTabSkeleton({
    required this.width,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 20),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isSelected
                ? CompanyGlassTokens.blue.withValues(alpha: 0.35)
                : Colors.transparent,
            width: 2.5,
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SkeletonBone(width: 16, height: 16, borderRadius: 5),
          const SizedBox(width: 6),
          SkeletonBone(width: width, height: 13, borderRadius: 6),
        ],
      ),
    );
  }
}

/// Skeleton cards matching the Store Finder Liquid Glass cards.
class StoreFinderSkeletonList extends StatelessWidget {
  final int itemCount;

  const StoreFinderSkeletonList({super.key, this.itemCount = 3});

  @override
  Widget build(BuildContext context) {
    return GlassShimmerScope(
      child: Column(
        children: List.generate(
          itemCount,
          (index) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: GlassCard(
              borderRadius: 24,
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 128,
                      width: double.infinity,
                      child: Stack(
                        children: [
                          const Positioned.fill(
                            child: SkeletonBone(height: 128, borderRadius: 0),
                          ),
                          Positioned(
                            top: 12,
                            right: 14,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.85),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const SkeletonBone(
                                  width: 145, height: 18, borderRadius: 7),
                              const SizedBox(width: 8),
                              const SkeletonBone(
                                  width: 64, height: 22, borderRadius: 11),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const SkeletonBone(
                              width: 112, height: 13, borderRadius: 6),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const [
                              SkeletonBone(
                                  width: 116, height: 38, borderRadius: 19),
                              SkeletonBone(
                                  width: 130, height: 38, borderRadius: 19),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating left glass rail skeleton for store & company product screens.
class ProductCategoryRailSkeleton extends StatelessWidget {
  final double availableHeight;
  final double bottomClearance;

  const ProductCategoryRailSkeleton({
    super.key,
    required this.availableHeight,
    this.bottomClearance = 94.0,
  });

  @override
  Widget build(BuildContext context) {
    const double tileHeight = 72.0;
    const double railVerticalPad = 7.0;
    const double topMargin = 10.0;
    const int count = 4;
    final double contentHeight = count * tileHeight + railVerticalPad * 2;
    final double maxHeight = math.max(
      tileHeight + railVerticalPad * 2,
      availableHeight - topMargin - bottomClearance,
    );
    final double sidebarHeight = math.min(contentHeight, maxHeight);

    return Padding(
      padding: const EdgeInsets.only(left: 10, top: topMargin),
      child: GlassShimmerScope(
        child: Container(
          width: 74,
          height: sidebarHeight,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xD9FFFFFF),
                Color(0xADFFFFFF),
                Color(0xC9F3F7FF),
              ],
            ),
            border: Border.all(
              color: const Color(0xEEFFFFFF),
              width: 1.2,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14141E3C),
                blurRadius: 18,
                offset: Offset(0, 8),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(vertical: railVerticalPad),
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                count,
                (index) => SizedBox(
                  height: tileHeight,
                  width: double.infinity,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      SkeletonBone(width: 38, height: 38, borderRadius: 13),
                      SizedBox(height: 6),
                      SkeletonBone(width: 44, height: 10, borderRadius: 5),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Product list skeleton cards for Storefront (`HomeScreen`) & `MyProductsScreen`.
class ProductCatalogSkeletonList extends StatelessWidget {
  final int itemCount;
  final bool showDualActionPills;

  const ProductCatalogSkeletonList({
    super.key,
    this.itemCount = 5,
    this.showDualActionPills = false,
  });

  @override
  Widget build(BuildContext context) {
    return GlassShimmerScope(
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 112),
        itemCount: itemCount + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return const Padding(
              padding: EdgeInsets.only(left: 2, bottom: 12),
              child: Row(
                children: [
                  SkeletonBone(width: 92, height: 16, borderRadius: 6),
                ],
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GlassCard(
              borderRadius: 22,
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SkeletonBone(width: 86, height: 86, borderRadius: 16),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SkeletonBone(
                            width: 140, height: 16, borderRadius: 6),
                        const SizedBox(height: 7),
                        const SkeletonBone(
                            width: 96, height: 12, borderRadius: 5),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: showDualActionPills
                              ? const [
                                  SkeletonBone(
                                      width: 28, height: 28, borderRadius: 14),
                                  SizedBox(width: 12),
                                  SkeletonBone(
                                      width: 28, height: 28, borderRadius: 14),
                                ]
                              : const [
                                  SkeletonBone(
                                      width: 88, height: 34, borderRadius: 17),
                                ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
