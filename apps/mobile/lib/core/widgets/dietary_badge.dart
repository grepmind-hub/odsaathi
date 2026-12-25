import 'package:flutter/material.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';

/// Canonical dietary options supported by the OdSaathi product catalog API.
const List<({String value, String label})> dietaryTypeOptions = [
  (value: 'veg', label: 'Vegetarian'),
  (value: 'non_veg', label: 'Non-vegetarian'),
  (value: 'egg', label: 'Contains egg'),
  (value: 'vegan', label: 'Vegan'),
];

/// Returns true for merchant categories that support dietary classification.
bool isFoodCatalogCategory(String? slug) {
  return const {'food', 'restaurant', 'cafe', 'bakery'}.contains(slug);
}

/// Human-readable label for a canonical `dietary_type` value.
String? dietaryTypeLabel(String? dietaryType) {
  return switch (dietaryType) {
    'veg' => 'Vegetarian',
    'non_veg' => 'Non-vegetarian',
    'egg' => 'Contains egg',
    'vegan' => 'Vegan',
    _ => null,
  };
}

/// FSSAI-style dietary symbol badge:
/// - `veg`: green square with filled circle
/// - `non_veg`: red square with filled upward triangle
/// - `egg`: amber square with filled egg oval
/// - `vegan`: green square with filled leaf/V mark
class DietaryBadge extends StatelessWidget {
  const DietaryBadge({
    super.key,
    required this.dietaryType,
    this.size = 16,
    this.showLabel = false,
    this.labelStyle,
  });

  final String? dietaryType;
  final double size;
  final bool showLabel;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final label = dietaryTypeLabel(dietaryType);
    if (label == null) return const SizedBox.shrink();

    final palette = context.odsaathi;
    final Color color = switch (dietaryType) {
      'veg' => palette.success,
      'vegan' => const Color(0xFF15803D),
      'egg' => palette.warning,
      'non_veg' => OdSaathiColors.error,
      _ => palette.textSecondary,
    };

    final symbol = Semantics(
      label: label,
      child: Tooltip(
        message: label,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            border: Border.all(
              color: color,
              width: size >= 18 ? 1.6 : 1.4,
            ),
            borderRadius: BorderRadius.circular(size * 0.22),
          ),
          child: CustomPaint(
            painter: _DietarySymbolPainter(
              type: dietaryType!,
              color: color,
            ),
          ),
        ),
      ),
    );

    if (!showLabel) return symbol;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        symbol,
        const SizedBox(width: 6),
        Text(
          label,
          style: labelStyle ??
              TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
        ),
      ],
    );
  }
}

class _DietarySymbolPainter extends CustomPainter {
  const _DietarySymbolPainter({required this.type, required this.color});

  final String type;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final cx = size.width / 2;
    final cy = size.height / 2;

    switch (type) {
      case 'non_veg':
        final r = size.width * 0.28;
        final path = Path()
          ..moveTo(cx, cy - r * 0.95)
          ..lineTo(cx + r, cy + r * 0.85)
          ..lineTo(cx - r, cy + r * 0.85)
          ..close();
        canvas.drawPath(path, paint);
      case 'egg':
        final rect = Rect.fromCenter(
          center: Offset(cx, cy),
          width: size.width * 0.44,
          height: size.height * 0.56,
        );
        canvas.drawOval(rect, paint);
      case 'vegan':
        // Crisp leaf silhouette tilted 35 deg inside the green square
        final path = Path()
          ..moveTo(cx - size.width * 0.24, cy + size.height * 0.22)
          ..quadraticBezierTo(
            cx - size.width * 0.26,
            cy - size.height * 0.24,
            cx + size.width * 0.24,
            cy - size.height * 0.24,
          )
          ..quadraticBezierTo(
            cx + size.width * 0.24,
            cy + size.height * 0.24,
            cx - size.width * 0.24,
            cy + size.height * 0.22,
          )
          ..close();
        canvas.drawPath(path, paint);
      case 'veg':
      default:
        canvas.drawCircle(Offset(cx, cy), size.width * 0.24, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DietarySymbolPainter oldDelegate) {
    return oldDelegate.type != type || oldDelegate.color != color;
  }
}
