import 'package:flutter/material.dart';

import 'abashyaka_colors.dart';

/// Adaptive color palette for Light (Pearl White V2.0) and Dark (Midnight Slate & Aqua) themes.
///
/// Access via `context.abashyaka` on any `BuildContext`.
@immutable
class AbashyakaPalette extends ThemeExtension<AbashyakaPalette> {
  const AbashyakaPalette({
    required this.canvas,
    required this.card,
    required this.cardElevated,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.accentSurface,
    required this.priceHighlight,
    required this.navBackground,
    required this.navActivePill,
    required this.navActiveText,
    required this.isDark,
  });

  final Color canvas;
  final Color card;
  final Color cardElevated;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color accentSurface;
  /// Brand orange for prices/CTAs (founder-specified #FF8000, both modes).
  final Color priceHighlight;
  final Color navBackground;
  final Color navActivePill;
  final Color navActiveText;
  final bool isDark;

  Color get success => isDark ? accentSoft : AbashyakaColors.success;
  Color get successSurface =>
      isDark ? accentSurface : AbashyakaColors.successSurface;
  Color get danger =>
      isDark ? const Color(0xFFFDA4AF) : AbashyakaColors.error;
  Color get dangerSurface =>
      isDark ? const Color(0xFF4C0519) : AbashyakaColors.errorSurface;
  Color get warning =>
      isDark ? AbashyakaColors.metallicGold : AbashyakaColors.warning;
  Color get warningSurface => isDark
      ? Color.alphaBlend(warning.withValues(alpha: 0.12), card)
      : AbashyakaColors.warningSurface;

  static const light = AbashyakaPalette(
    canvas: AbashyakaColors.pearlWhite,
    card: AbashyakaColors.pureWhite,
    cardElevated: AbashyakaColors.pureWhite,
    border: AbashyakaColors.aquaSilverBorder,
    textPrimary: AbashyakaColors.primaryText,
    textSecondary: AbashyakaColors.secondaryText,
    textMuted: AbashyakaColors.mutedText,
    accent: Color(0xFF008C95),
    accentSoft: Color(0xFF28B7A4),
    accentSurface: AbashyakaColors.iceAquaWhite,
    priceHighlight: Color(0xFFFF8000),
    navBackground: AbashyakaColors.pureWhite,
    navActivePill: AbashyakaColors.iceAquaWhite,
    navActiveText: AbashyakaColors.signatureTeal,
    isDark: false,
  );

  /// Option 2: Midnight Slate & Luminous Aqua Dark Mode
  static const dark = AbashyakaPalette(
    canvas: Color(0xFF081719),
    card: Color(0xFF10272B),
    cardElevated: Color(0xFF173338),
    border: Color(0xFF315057),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFFB6C8CE),
    textMuted: Color(0xFF94A3B8),
    accent: Color(0xFF5DD9CA),
    accentSoft: Color(0xFF5DD9CA),
    accentSurface: Color(0xFF164648),
    priceHighlight: Color(0xFFFF8000),
    navBackground: Color(0xFF10272B),
    navActivePill: Color(0xFF164648),
    navActiveText: Color(0xFF5DD9CA),
    isDark: true,
  );

  @override
  AbashyakaPalette copyWith({
    Color? canvas,
    Color? card,
    Color? cardElevated,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentSoft,
    Color? accentSurface,
    Color? priceHighlight,
    Color? navBackground,
    Color? navActivePill,
    Color? navActiveText,
    bool? isDark,
  }) {
    return AbashyakaPalette(
      canvas: canvas ?? this.canvas,
      card: card ?? this.card,
      cardElevated: cardElevated ?? this.cardElevated,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      accentSurface: accentSurface ?? this.accentSurface,
      priceHighlight: priceHighlight ?? this.priceHighlight,
      navBackground: navBackground ?? this.navBackground,
      navActivePill: navActivePill ?? this.navActivePill,
      navActiveText: navActiveText ?? this.navActiveText,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  AbashyakaPalette lerp(ThemeExtension<AbashyakaPalette>? other, double t) {
    if (other is! AbashyakaPalette) return this;
    return AbashyakaPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardElevated: Color.lerp(cardElevated, other.cardElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentSurface: Color.lerp(accentSurface, other.accentSurface, t)!,
      priceHighlight: Color.lerp(priceHighlight, other.priceHighlight, t)!,
      navBackground: Color.lerp(navBackground, other.navBackground, t)!,
      navActivePill: Color.lerp(navActivePill, other.navActivePill, t)!,
      navActiveText: Color.lerp(navActiveText, other.navActiveText, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

extension AbashyakaThemeContext on BuildContext {
  AbashyakaPalette get abashyaka {
    final ext = Theme.of(this).extension<AbashyakaPalette>();
    if (ext != null) return ext;
    return Theme.of(this).brightness == Brightness.dark
        ? AbashyakaPalette.dark
        : AbashyakaPalette.light;
  }
}
