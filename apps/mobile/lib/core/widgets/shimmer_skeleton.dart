import 'package:flutter/material.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';

/// Lightweight, dependency-free shimmer bone for Light and Dark mode loading states.
class OdSaathiShimmerBox extends StatefulWidget {
  final double? width;
  final double height;
  final double borderRadius;

  const OdSaathiShimmerBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 12,
  });

  @override
  State<OdSaathiShimmerBox> createState() => _OdSaathiShimmerBoxState();
}

class _OdSaathiShimmerBoxState extends State<OdSaathiShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.odsaathi.isDark;
    final base = isDark ? const Color(0xFF152436) : const Color(0xFFE5ECEE);
    final highlight =
        isDark ? const Color(0xFF22364E) : const Color(0xFFF6FAFA);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final slide = _controller.value * 2 - 1;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment(slide - 1, -0.2),
              end: Alignment(slide + 1, 0.2),
              colors: [base, highlight, base],
            ),
          ),
        );
      },
    );
  }
}

/// Reusable dashboard skeleton matching Partner (Merchant / Rider) layouts.
class OdSaathiDashboardSkeleton extends StatelessWidget {
  const OdSaathiDashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: const [
        OdSaathiShimmerBox(height: 92, borderRadius: 20),
        SizedBox(height: 14),
        OdSaathiShimmerBox(height: 80, borderRadius: 18),
        SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: OdSaathiShimmerBox(height: 96, borderRadius: 16)),
            SizedBox(width: 12),
            Expanded(child: OdSaathiShimmerBox(height: 96, borderRadius: 16)),
          ],
        ),
        SizedBox(height: 16),
        OdSaathiShimmerBox(height: 132, borderRadius: 18),
        SizedBox(height: 12),
        OdSaathiShimmerBox(height: 110, borderRadius: 18),
      ],
    );
  }
}
