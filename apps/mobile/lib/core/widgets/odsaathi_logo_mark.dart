import 'package:flutter/material.dart';
import 'package:odsaathi_mobile/core/theme/app_theme.dart';

/// OdSaathi vector route loop and waypoint.
///
/// Pure flat vector geometry (no gradients or raster bitmaps) so it scales
/// crisply from 20px header badges to 140px splash emblems.
class OdSaathiLogoMark extends StatelessWidget {
  const OdSaathiLogoMark({
    super.key,
    this.size = 40,
    this.showBadge = true,
    this.badgeColor,
    this.letterColor,
    this.accentColor,
    this.borderColor,
  });

  final double size;
  final bool showBadge;
  final Color? badgeColor;
  final Color? letterColor;
  final Color? accentColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.odsaathi;
    final resolvedBadge =
        badgeColor ??
        (palette.isDark
            ? const Color(0xFF152232)
            : OdSaathiColors.signatureTeal);
    final resolvedLetter =
        letterColor ??
        (showBadge ? OdSaathiColors.pureWhite : OdSaathiColors.signatureTeal);
    final resolvedAccent = accentColor ?? OdSaathiColors.saffronOrange;

    return Semantics(
      label: 'OdSaathi logo',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _OdSaathiLogoPainter(
            showBadge: showBadge,
            badgeColor: resolvedBadge,
            letterColor: resolvedLetter,
            accentColor: resolvedAccent,
            borderColor: borderColor,
          ),
        ),
      ),
    );
  }
}

class _OdSaathiLogoPainter extends CustomPainter {
  const _OdSaathiLogoPainter({
    required this.showBadge,
    required this.badgeColor,
    required this.letterColor,
    required this.accentColor,
    this.borderColor,
  });

  final bool showBadge;
  final Color badgeColor;
  final Color letterColor;
  final Color accentColor;
  final Color? borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final h = size.height;

    if (showBadge) {
      final rect = Rect.fromLTWH(0, 0, s, h);
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.25));
      canvas.drawRRect(rrect, Paint()..color = badgeColor);
      if (borderColor != null) {
        canvas.drawRRect(
          rrect.deflate(0.75),
          Paint()
            ..color = borderColor!
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }

    final route = Paint()
      ..color = letterColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.103;
    canvas.drawCircle(Offset(s * 0.47, h * 0.50), s * 0.2385, route);
    canvas.drawCircle(
      Offset(s * 0.70, h * 0.29),
      s * 0.073,
      Paint()..color = accentColor,
    );
  }

  @override
  bool shouldRepaint(covariant _OdSaathiLogoPainter oldDelegate) =>
      oldDelegate.showBadge != showBadge ||
      oldDelegate.badgeColor != badgeColor ||
      oldDelegate.letterColor != letterColor ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.borderColor != borderColor;
}

/// Compact horizontal brand lockup: [OdSaathi mark] + "OdSaathi" wordmark.
class OdSaathiBrandLockup extends StatelessWidget {
  const OdSaathiBrandLockup({
    super.key,
    this.iconSize = 32,
    this.fontSize = 20,
    this.onTealHeader = true,
  });

  final double iconSize;
  final double fontSize;
  final bool onTealHeader;

  @override
  Widget build(BuildContext context) {
    final palette = context.odsaathi;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OdSaathiLogoMark(
          size: iconSize,
          badgeColor: onTealHeader
              ? OdSaathiColors.pureWhite
              : OdSaathiColors.signatureTeal,
          letterColor: onTealHeader
              ? OdSaathiColors.signatureTeal
              : OdSaathiColors.pureWhite,
        ),
        const SizedBox(width: 8),
        Text(
          'OdSaathi',
          style: OdSaathiTypography.brandWordmark(
            fontSize: fontSize,
            color: onTealHeader
                ? OdSaathiColors.pureWhite
                : palette.textPrimary,
          ).copyWith(fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}
