import 'package:flutter/material.dart';

class OdSaathiLogoMark extends StatelessWidget {
  const OdSaathiLogoMark({
    super.key,
    this.size = 40,
    this.showBadge = true,
    this.badgeColor,
    this.borderColor,
  });

  final double size;
  final bool showBadge;
  final Color? badgeColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: showBadge
          ? BoxDecoration(
              color: badgeColor ?? Colors.white,
              borderRadius: BorderRadius.circular(size * 0.25),
              border: borderColor == null
                  ? null
                  : Border.all(color: borderColor!),
            )
          : null,
      child: Image.asset(
        'assets/odsaathi/brand_mark.png',
        fit: BoxFit.contain,
        semanticLabel: 'OdSaathi logo',
      ),
    );
  }
}

class OdSaathiWordmark extends StatelessWidget {
  const OdSaathiWordmark({super.key});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.asset(
          'assets/odsaathi/heritage_wordmark.png',
          width: 300,
          fit: BoxFit.contain,
          semanticLabel: 'OdSaathi',
        ),
      ),
    );
  }
}
