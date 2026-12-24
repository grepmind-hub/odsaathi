import 'package:flutter/material.dart';

import '../theme/odsaathi_colors.dart';
import '../theme/odsaathi_gradients.dart';
import '../theme/odsaathi_tokens.dart';
import '../theme/odsaathi_typography.dart';
import 'fluid_wave_painter.dart';

/// The official promotional hero banner for OdSaathi Home screen.
class PremiumBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final String buttonText;
  final VoidCallback? onExploreTap;
  final Widget? illustration;
  final double height;
  final double radius;

  const PremiumBanner({
    super.key,
    this.title = 'Everything local.',
    this.subtitle = 'At your doorstep.',
    this.buttonText = 'Explore Now',
    this.onExploreTap,
    this.illustration,
    this.height = 155.0,
    this.radius = OdSaathiRadius.banner,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: OdSaathiGradients.promotionalBanner,
        boxShadow: const [
          BoxShadow(
            color: Color(0x24003F46),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          children: [
            // Decorative background fluid wave
            const Positioned.fill(
              child: CustomPaint(
                painter: FluidWavePainter(
                  variant: FluidWaveVariant.promotional,
                ),
              ),
            ),

            // Foreground Content
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  // Text and CTA
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          style:
                              OdSaathiTypography.displayHeading(
                                color: OdSaathiColors.pureWhite,
                              ).copyWith(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                        ),
                        Text(
                          subtitle,
                          style: OdSaathiTypography.bodyMedium(
                            color: OdSaathiColors.lightAqua,
                          ).copyWith(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 12),

                        // Explore Now Button
                        InkWell(
                          onTap: onExploreTap,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: OdSaathiColors.pureWhite,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x1F000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  buttonText,
                                  style:
                                      OdSaathiTypography.buttonText(
                                        color: OdSaathiColors.deepMetallicTeal,
                                      ).copyWith(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: OdSaathiColors.deepMetallicTeal,
                                  size: 13,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Right 3D Illustration / Graphic
                  Expanded(
                    flex: 4,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child:
                          illustration ??
                          Image.asset(
                            'assets/odsaathi/home_banner_bags.png',
                            height: 100,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.shopping_bag_outlined,
                                  size: 64,
                                  color: OdSaathiColors.aquaGlow,
                                ),
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
