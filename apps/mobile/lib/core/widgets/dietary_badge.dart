import 'package:flutter/material.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';

/// Canonical dietary options supported by the OdSaathi product catalog API.
const List<({String value, String label, String labelOr})> dietaryTypeOptions = [
  (value: 'veg', label: 'Vegetarian', labelOr: 'ଶାକାହାରୀ'),
  (value: 'non_veg', label: 'Non-vegetarian', labelOr: 'ଆମିଷ'),
  (value: 'egg', label: 'Contains egg', labelOr: 'ଅଣ୍ଡା ଯୁକ୍ତ'),
  (value: 'vegan', label: 'Vegan', labelOr: 'ଭିଗାନ୍'),
];

/// Returns true for merchant categories that support dietary classification.
bool isFoodCatalogCategory(String? slug) {
  return const {'food', 'restaurant', 'cafe', 'bakery'}.contains(slug);
}

/// Human-readable label for a canonical `dietary_type` value.
String? dietaryTypeLabel(String? dietaryType, {String locale = 'en'}) {
  final isOr = locale == 'or';
  return switch (dietaryType) {
    'veg' => isOr ? 'ଶାକାହାରୀ' : 'Vegetarian',
    'non_veg' => isOr ? 'ଆମିଷ' : 'Non-vegetarian',
    'egg' => isOr ? 'ଅଣ୍ଡା ଯୁକ୍ତ' : 'Contains egg',
    'vegan' => isOr ? 'ଭିଗାନ୍' : 'Vegan',
    _ => null,
  };
}

/// Compact chip label for dietary filter bars.
String dietaryFilterShortLabel(String dietaryType, {String locale = 'en'}) {
  final isOr = locale == 'or';
  return switch (dietaryType) {
    'veg' => isOr ? 'ଶାକାହାରୀ' : 'Veg',
    'non_veg' => isOr ? 'ଆମିଷ' : 'Non-Veg',
    'egg' => isOr ? 'ଅଣ୍ଡା ଯୁକ୍ତ' : 'Contains Egg',
    'vegan' => isOr ? 'ଭିଗାନ୍' : 'Vegan',
    _ => dietaryType,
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
    this.locale = 'en',
  });

  final String? dietaryType;
  final double size;
  final bool showLabel;
  final TextStyle? labelStyle;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final label = dietaryTypeLabel(dietaryType, locale: locale);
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


/// Horizontal multi-select / single-toggle dietary filter bar supporting
/// Veg (`veg`), Non-Veg (`non_veg`), Contains Egg (`egg`), and Vegan (`vegan`).
class DietaryFilterChips extends StatelessWidget {
  const DietaryFilterChips({
    super.key,
    required this.selectedTypes,
    required this.onToggle,
    this.locale = 'en',
    this.padding = EdgeInsets.zero,
  });

  final Set<String> selectedTypes;
  final ValueChanged<String> onToggle;
  final String locale;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = context.odsaathi;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: dietaryTypeOptions.map((opt) {
          final isSelected = selectedTypes.contains(opt.value);
          final accentColor = switch (opt.value) {
            'veg' => palette.success,
            'vegan' => const Color(0xFF15803D),
            'egg' => palette.warning,
            'non_veg' => OdSaathiColors.error,
            _ => palette.accent,
          };
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              avatar: DietaryBadge(dietaryType: opt.value, size: 14, locale: locale),
              label: Text(
                dietaryFilterShortLabel(opt.value, locale: locale),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? accentColor : palette.textPrimary,
                ),
              ),
              selected: isSelected,
              onSelected: (_) => onToggle(opt.value),
              backgroundColor: palette.cardElevated,
              selectedColor: accentColor.withValues(alpha: 0.14),
              checkmarkColor: accentColor,
              showCheckmark: false,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: isSelected ? accentColor : palette.border,
                ),
              ),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }
}
