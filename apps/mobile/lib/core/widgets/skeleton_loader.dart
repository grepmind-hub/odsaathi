import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';

/// Shimmer skeleton shown while content loads (Light & Dark mode aware).
class SkeletonLoader extends StatelessWidget {
  const SkeletonLoader({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = 8,
    this.baseColor,
    this.highlightColor,
  });

  final double width;
  final double height;
  final double radius;
  final Color? baseColor;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedBase =
        baseColor ?? (isDark ? const Color(0xFF0F272B) : AppTheme.surfaceVariant);
    final resolvedHighlight =
        highlightColor ??
        (isDark ? const Color(0xFF1A3E44) : AppTheme.primaryContainer);

    final placeholder = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: resolvedBase,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    // Phase 8C.11: honor reduced-motion — static placeholder, no shimmer.
    if (MediaQuery.disableAnimationsOf(context)) {
      return placeholder;
    }
    return Shimmer.fromColors(
      baseColor: resolvedBase,
      highlightColor: resolvedHighlight,
      child: placeholder,
    );
  }
}

/// A row of skeletons simulating a text line (title + subtitle).
class SkeletonLine extends StatelessWidget {
  const SkeletonLine({
    super.key,
    this.titleWidth = 0.55,
    this.subtitleWidth = 0.85,
    this.height = 16,
    this.gap = 12,
  });

  final double titleWidth;
  final double subtitleWidth;
  final double height;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonLoader(
          width: MediaQuery.of(context).size.width * titleWidth,
          height: height,
        ),
        SizedBox(height: gap),
        SkeletonLoader(
          width: MediaQuery.of(context).size.width * subtitleWidth,
          height: height,
        ),
      ],
    );
  }
}

/// A grid of image skeletons (e.g. business photo grid).
class SkeletonImageGrid extends StatelessWidget {
  const SkeletonImageGrid({super.key, this.itemCount = 4, this.itemSize = 90});

  final int itemCount;
  final double itemSize;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: List.generate(itemCount, (_) {
        return SkeletonLoader(width: itemSize, height: itemSize, radius: 10);
      }),
    );
  }
}

/// Shimmer skeleton list for order cards, search results, and business cards.
class SkeletonCardList extends StatelessWidget {
  const SkeletonCardList({
    super.key,
    this.itemCount = 4,
    this.cardHeight = 112,
    this.padding = const EdgeInsets.symmetric(vertical: 6),
  });

  final int itemCount;
  final double cardHeight;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = context.odsaathi;
    return Column(
      children: List.generate(itemCount, (index) {
        return Padding(
          padding: padding,
          child: Container(
            height: cardHeight,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                const SkeletonLoader(width: 72, height: 72, radius: 12),
                const SizedBox(width: 14),
                Expanded(
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SkeletonLoader(width: 160, height: 15, radius: 6),
                      SizedBox(height: 8),
                      SkeletonLoader(width: 110, height: 12, radius: 6),
                      SizedBox(height: 10),
                      SkeletonLoader(width: 80, height: 12, radius: 6),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }
}

/// Shimmer skeleton grid for Food / Product category results.
class SkeletonProductGrid extends StatelessWidget {
  const SkeletonProductGrid({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final palette = context.odsaathi;
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 300;
        final width = twoColumns
            ? (constraints.maxWidth - 12) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: List.generate(itemCount, (_) {
            return Container(
              width: width,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonLoader(height: 96, radius: 12),
                  SizedBox(height: 10),
                  SkeletonLoader(width: 110, height: 14, radius: 6),
                  SizedBox(height: 6),
                  SkeletonLoader(width: 65, height: 12, radius: 6),
                ],
              ),
            );
          }),
        );
      },
    );
  }
}
