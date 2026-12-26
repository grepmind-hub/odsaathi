import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'odsaathi_colors.dart';
import 'odsaathi_palette.dart';
import 'odsaathi_tokens.dart';
import 'odsaathi_typography.dart';

export 'odsaathi_colors.dart';
export 'odsaathi_gradients.dart';
export 'odsaathi_palette.dart';
export 'odsaathi_tokens.dart';
export 'odsaathi_typography.dart';

/// OdSaathi Premium Theme — Metallic Teal & Pearl White Glossy UI.
class AppTheme {
  AppTheme._();

  // Official Metallic Teal Palette
  static const Color vibrantGreen = OdSaathiColors.brightTeal;
  static const Color actionGreen = OdSaathiColors.metallicTeal;
  static const Color deepEmerald = OdSaathiColors.deepMetallicTeal;
  static const Color freshLeaf = OdSaathiColors.aquaGlow;
  static const Color softLime = OdSaathiColors.lightAqua;
  static const Color lightMint = OdSaathiColors.lightAqua;
  static const Color pearlGreen = OdSaathiColors.pearlWhite;
  static const Color signatureOrange = OdSaathiColors.warning;
  static const Color warmPeach = Color(0xFFFFE4D1);
  static const Color skyBlue = OdSaathiColors.information;
  static const Color pureWhite = OdSaathiColors.pureWhite;
  static const Color carbon = OdSaathiColors.inkBlack;
  static const Color mutedSlate = OdSaathiColors.secondaryText;

  // Core & Semantic Aliases
  static const Color signatureEmerald = actionGreen;
  static const Color deepForest = deepEmerald;
  static const Color freshMint = lightMint;
  static const Color signatureAmber = signatureOrange;
  static const Color warmPorcelain = pearlGreen;
  static const Color emerald = actionGreen;
  static const Color emeraldDark = deepEmerald;
  static const Color forest = deepEmerald;
  static const Color forestDark = OdSaathiColors.darkOceanTeal;
  static const Color mint = actionGreen;
  static const Color mintLight = lightMint;
  static const Color canvas = pureWhite;
  static const Color amber = signatureOrange;
  static const Color amberLight = Color(0xFFFFF3E0);
  static const Color coral = signatureOrange;
  static const Color coralDark = Color(0xFFEA580C);
  static const Color coralLight = Color(0xFFFFF7ED);
  static const Color coralBorder = Color(0xFFFED7AA);
  static const Color merchantCoral = signatureOrange;
  static const Color merchantCoralLight = Color(0xFFFFF7ED);
  static const Color merchantCoralContainer = Color(0xFFFFF7ED);
  static const Color merchantCoralBorder = Color(0xFFFED7AA);
  static const Color plum = deepEmerald;
  static const Color plumDark = OdSaathiColors.darkOceanTeal;
  static const Color plumLight = lightMint;
  static const Color plumBorder = Color(0xFFE2E8F0);
  static const Color premiumGreen = vibrantGreen;
  static const Color premiumGreenDark = actionGreen;
  static const Color premiumGreenLight = lightMint;

  // Rider Amber Quick-Commerce Tokens
  static const Color riderAmber = signatureOrange;
  static const Color riderAmberDark = Color(0xFFD97706);
  static const Color riderAmberDeep = Color(0xFF92400E);
  static const Color riderAmberLight = Color(0xFFFFFBEB);
  static const Color riderAmberContainer = Color(0xFFFEF3C7);
  static const Color riderAmberBorder = Color(0xFFFDE68A);

  // Brand Surfaces & Layout
  static const Color brandMint = lightMint;
  static const Color brandCanvas = pearlGreen;
  static const Color brandBorder = OdSaathiColors.silverGlass;
  static const Color brandText = carbon;
  static const Color brandTextMuted = mutedSlate;

  // Core Color tokens
  static const Color primary = deepEmerald;
  static const Color primaryContainer = lightMint;
  static const Color secondary = vibrantGreen;
  static const Color secondaryContainer = warmPeach;
  static const Color background = pearlGreen;
  static const Color surface = pureWhite;
  static const Color surfaceVariant = pearlGreen;
  static const Color mainText = carbon;
  static const Color textPrimary = mainText;
  static const Color secondaryText = mutedSlate;
  static const Color textSecondary = secondaryText;
  static const Color hintText = OdSaathiColors.placeholderText;
  static const Color textMuted = OdSaathiColors.mutedText;
  static const Color border = OdSaathiColors.silverGlass;
  static const Color divider = Color(0xFFE2E8F0);
  static const Color success = OdSaathiColors.success;
  static const Color successContainer = OdSaathiColors.successSurface;
  static const Color warning = OdSaathiColors.warning;
  static const Color warningContainer = OdSaathiColors.warningSurface;
  static const Color error = OdSaathiColors.error;
  static const Color errorContainer = OdSaathiColors.errorSurface;
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onSecondary = OdSaathiColors.primaryText;
  static const Color onSurface = OdSaathiColors.primaryText;
  static const double cardRadius = OdSaathiRadius.categoryCard;
  static const double buttonRadius = OdSaathiRadius.button;

  // Typography
  static TextTheme _textTheme(BuildContext context) {
    final baseTheme = Theme.of(context).textTheme;
    TextTheme jakartaBase;
    try {
      jakartaBase = GoogleFonts.plusJakartaSansTextTheme(baseTheme).apply(
        fontFamilyFallback: const ['Noto Sans Oriya', 'sans-serif'],
      );
    } catch (_) {
      jakartaBase = baseTheme.apply(
        fontFamily: 'sans-serif',
        fontFamilyFallback: const ['Noto Sans Oriya', 'sans-serif'],
      );
    }
    return jakartaBase.copyWith(
      displayLarge: OdSaathiTypography.displayHeading(fontSize: 32),
      displayMedium: OdSaathiTypography.displayHeading(),
      headlineLarge: OdSaathiTypography.pageTitle(),
      headlineMedium: OdSaathiTypography.sectionTitle(),
      headlineSmall: OdSaathiTypography.cardTitle(fontSize: 18),
      titleLarge: OdSaathiTypography.cardTitle(),
      titleMedium: OdSaathiTypography.cardTitle(fontSize: 14),
      bodyLarge: OdSaathiTypography.bodyLarge(),
      bodyMedium: OdSaathiTypography.bodyMedium(),
      bodySmall: OdSaathiTypography.supportingText(),
    );
  }

  static ThemeData lightTheme(BuildContext context) {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      extensions: const [OdSaathiPalette.light],
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.light(
        primary: primary,
        primaryContainer: primaryContainer,
        secondary: secondary,
        onSecondary: onSecondary,
        secondaryContainer: secondaryContainer,
        onSurface: onSurface,
        onSurfaceVariant: OdSaathiColors.secondaryText,
        surfaceContainerHighest: surfaceVariant,
        outline: border,
        error: error,
        errorContainer: errorContainer,
        onErrorContainer: error,
      ),
      textTheme: _textTheme(context),
      primaryColor: primary,
      dividerTheme: const DividerThemeData(
        color: divider,
        space: 1,
        thickness: 1,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shadowColor: const Color(0x0C003F46),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: const BorderSide(color: error),
        ),
        hintStyle: const TextStyle(
          color: OdSaathiColors.mutedText,
          fontSize: 14,
        ),
        labelStyle: const TextStyle(
          color: secondaryText,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          elevation: 0,
          minimumSize: const Size(double.infinity, 54),
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          elevation: 0,
          minimumSize: const Size(double.infinity, 54),
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(double.infinity, 50),
          padding: const EdgeInsets.symmetric(vertical: 14),
          side: const BorderSide(color: border, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: surface,
        elevation: 6,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: actionGreen,
        unselectedItemColor: secondaryText,
        showSelectedLabels: true,
        showUnselectedLabels: true,
        selectedLabelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: OdSaathiColors.signatureTeal,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: OdSaathiTypography.pageTitle(
          color: Colors.white,
          fontSize: 18,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: secondary,
        foregroundColor: onSecondary,
        elevation: 4,
        shape: CircleBorder(),
      ),
    );
  }

  /// Option 2: Midnight Slate & Luminous Aqua Dark Mode theme.
  static ThemeData darkTheme(BuildContext context) {
    const p = OdSaathiPalette.dark;
    final baseText = _textTheme(context)
        .apply(bodyColor: p.textPrimary, displayColor: p.textPrimary);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      extensions: const [OdSaathiPalette.dark],
      scaffoldBackgroundColor: p.canvas,
      colorScheme: ColorScheme.dark(
        primary: const Color(0xFF008C95),
        onPrimary: const Color(0xFF050F11),
        primaryContainer: p.accentSurface,
        secondary: p.accentSoft,
        onSecondary: const Color(0xFF050F11),
        secondaryContainer: p.cardElevated,
        onSecondaryContainer: p.textPrimary,
        surface: p.card,
        onSurface: p.textPrimary,
        onSurfaceVariant: p.textSecondary,
        surfaceContainerHigh: p.card,
        surfaceContainerHighest: p.cardElevated,
        outline: p.border,
        error: p.danger,
        errorContainer: p.dangerSurface,
        onErrorContainer: OdSaathiColors.errorSurface,
      ),
      textTheme: baseText,
      primaryColor: p.accent,
      dividerTheme: const DividerThemeData(
        color: Color(0xFF244147),
        space: 1,
        thickness: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(
          color: p.textSecondary,
          fontSize: 14,
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: p.card,
        dialBackgroundColor: p.cardElevated,
        dialHandColor: p.accent,
        dialTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return p.textPrimary;
        }),
        hourMinuteColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return p.accent;
          return p.cardElevated;
        }),
        hourMinuteTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return p.textPrimary;
        }),
        dayPeriodColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return p.accent;
          return p.cardElevated;
        }),
        dayPeriodTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return p.textPrimary;
        }),
        dayPeriodBorderSide: BorderSide(color: p.border),
        entryModeIconColor: p.textSecondary,
        helpTextStyle: TextStyle(
          color: p.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: p.accent,
        headerForegroundColor: Colors.white,
        dayForegroundColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          if (states.contains(WidgetState.disabled)) return p.textMuted;
          return p.textPrimary;
        }),
        dayBackgroundColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return p.accent;
          return Colors.transparent;
        }),
        todayForegroundColor: WidgetStatePropertyAll(p.accentSoft),
        todayBorder: BorderSide(color: p.accentSoft),
      ),
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: p.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: p.accentSoft, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(buttonRadius),
          borderSide: BorderSide(color: p.danger),
        ),
        hintStyle: TextStyle(color: p.textMuted, fontSize: 14),
        labelStyle: TextStyle(
          color: p.textSecondary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF008C95),
          foregroundColor: const Color(0xFF050F11),
          elevation: 0,
          minimumSize: const Size(double.infinity, 54),
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF008C95),
          foregroundColor: const Color(0xFF050F11),
          elevation: 0,
          minimumSize: const Size(double.infinity, 54),
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.accentSoft,
          minimumSize: const Size(double.infinity, 50),
          padding: const EdgeInsets.symmetric(vertical: 14),
          side: BorderSide(color: p.border, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(buttonRadius),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.cardElevated,
        contentTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: p.accentSoft,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.border),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentSoft,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: p.navBackground,
        elevation: 6,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: p.accentSoft,
        unselectedItemColor: p.textMuted,
        showSelectedLabels: true,
        showUnselectedLabels: true,
        selectedLabelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFF0A4143),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: OdSaathiTypography.pageTitle(
          color: Colors.white,
          fontSize: 18,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: const Color(0xFF008C95),
        foregroundColor: const Color(0xFF050F11),
        elevation: 4,
        shape: const CircleBorder(),
      ),
    );
  }
}

/// Base spacing unit (4 px).
const double kGridUnit = 4.0;
const double kScreenPadding = 16.0;
const double kCardRadius = 18.0;
const double kInputHeight = 56.0;
const double kMinTouchTarget = 48.0;

/// Phase 8C.11: height for fixed-height horizontal rails that grows with
/// the user's text scale (clamped) so cards never overflow at large text.
double scaledRailHeight(BuildContext context, double baseHeight) {
  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
  return baseHeight * scale.clamp(1.0, 1.8);
}
