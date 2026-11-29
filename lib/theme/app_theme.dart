import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// DhanPath Design System
/// Official Paper & Forest Green Aesthetic (from Screen Designs)
/// 100% sharp 0px corners, warm ivory paper canvas, forest green & saffron accents.
class AppTheme {
  AppTheme._();

  // ━━━ Spacing Tokens ━━━
  static const double spacingXs = 4;
  static const double spacingSm = 8;
  static const double spacingMd = 16;
  static const double spacingLg = 24;
  static const double spacingXl = 32;
  static const double spacingXxl = 48;

  // ━━━ Corner Radius Tokens (Sharp 0px Architectural Cut) ━━━
  static const double radiusXs = 0;
  static const double radiusSm = 0;
  static const double radiusMd = 0;
  static const double radiusLg = 0;
  static const double radiusXl = 0;

  // ━━━ Component Dimensions ━━━
  static const double bottomBarHeight = 72;
  static const double buttonHeight = 48;
  static const double minTouchTarget = 48;
  static const double iconSizeSm = 20;
  static const double iconSizeMd = 24;
  static const double iconSizeLg = 40;

  // ━━━ Animation Durations ━━━
  static const Duration animFast = Duration(milliseconds: 150);
  static const Duration animMedium = Duration(milliseconds: 300);
  static const Duration animSlow = Duration(milliseconds: 500);

  // ━━━ Brand Colors (DhanPath Official Palette) ━━━
  static const Color brandCanvas = Color(0xFFF5F2EB); // Warm paper canvas
  static const Color brandCard = Color(0xFFFBFAF6); // Crisp ivory card
  static const Color brandGreen = Color(0xFF14532D); // Deep Forest Green
  static const Color brandOrange = Color(0xFFD97706); // Warm Saffron / Amber
  static const Color brandDark = Color(0xFF1C1917); // Stone Black
  static const Color brandMuted = Color(0xFF66605B); // Stone Gray
  static const Color brandBorder = Color(0xFFD9D3C5); // 1px Warm Border
  static const Color brandSage = Color(0xFFDEE7DF); // Category icon tint

  // ━━━ Semantic Colors ━━━
  static const Color incomeLight = Color(0xFF14532D);
  static const Color incomeDark = Color(0xFF22C55E);
  static const Color expenseLight = Color(0xFF1C1917);
  static const Color expenseDark = Color(0xFFFBFAF6);
  static const Color creditLight = Color(0xFF14532D);
  static const Color creditDark = Color(0xFF22C55E);
  static const Color transferLight = Color(0xFF1C1917);
  static const Color transferDark = Color(0xFFE0DBCF);
  static const Color investmentLight = Color(0xFF14532D);
  static const Color investmentDark = Color(0xFF22C55E);

  // ━━━ Budget Colors ━━━
  static const Color budgetSafe = Color(0xFF14532D);
  static const Color budgetWarning = Color(0xFFD97706);
  static const Color budgetDanger = Color(0xFFDC2626);

  // ━━━ Backward Compatibility Aliases ━━━
  static const Color primaryColor = brandGreen;
  static const Color incomeGreen = incomeLight;
  static const Color expenseRed = Color(0xFFDC2626);
  static const Color neonGreen = brandGreen;
  static const Color darkCard = Color(0xFF1C1917);
  static const Color pureBlack = Color(0xFF1C1917);
  static const Color budgetSuccess = brandGreen;
  static const Color brandPurple = brandDark;
  static const Color brandBlue = brandGreen;
  static const Color brandWhite = Colors.white;
  static const Color brandGrey = brandMuted;
  static const Color brandMint = Color(0xFFDEE7DF);

  static Color get background => brandCanvas;
  static Color get surface => brandCard;
  static Color get primary => brandGreen;
  static Color get secondary => brandDark;
  static Color get accent => brandOrange;
  static Color get inputFill => brandCard;
  static Color get cardBorder => brandBorder;
  static Color get textDark => brandDark;
  static Color get textLight => brandMuted;
  static Color get error => const Color(0xFFDC2626);

  // ━━━ Text Theme Builder ━━━
  static TextTheme _buildTextTheme(Color primary, Color secondary) {
    return TextTheme(
      displayLarge: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w800,
        fontSize: 32,
        letterSpacing: -0.8,
      ),
      displayMedium: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w700,
        fontSize: 28,
        letterSpacing: -0.5,
      ),
      displaySmall: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w700,
        fontSize: 24,
      ),
      headlineLarge: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w700,
        fontSize: 22,
      ),
      headlineMedium: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w600,
        fontSize: 20,
      ),
      headlineSmall: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w600,
        fontSize: 18,
      ),
      titleLarge: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w700,
        fontSize: 18,
      ),
      titleMedium: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w600,
        fontSize: 16,
      ),
      titleSmall: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
      bodyLarge: GoogleFonts.inter(color: primary, fontSize: 16, height: 1.5),
      bodyMedium: GoogleFonts.inter(color: secondary, fontSize: 14, height: 1.4),
      bodySmall: GoogleFonts.inter(color: secondary, fontSize: 12, height: 1.3),
      labelLarge: GoogleFonts.inter(
        color: primary,
        fontWeight: FontWeight.w700,
        fontSize: 14,
        letterSpacing: 0.2,
      ),
      labelMedium: GoogleFonts.inter(
        color: secondary,
        fontWeight: FontWeight.w600,
        fontSize: 12,
        letterSpacing: 0.8,
      ),
      labelSmall: GoogleFonts.inter(
        color: secondary,
        fontWeight: FontWeight.w600,
        fontSize: 11,
        letterSpacing: 0.8,
      ),
    );
  }

  // ━━━━━━━━━━ LIGHT THEME (Paper Canvas & Forest Green) ━━━━━━━━━━
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme.light(
        primary: brandGreen,
        onPrimary: Colors.white,
        primaryContainer: Color(0xFFDEE7DF),
        onPrimaryContainer: brandGreen,
        secondary: brandOrange,
        onSecondary: Colors.white,
        secondaryContainer: Color(0xFFFDF2E9),
        onSecondaryContainer: brandDark,
        surface: brandCard,
        onSurface: brandDark,
        error: Color(0xFFDC2626),
        outline: brandBorder,
        surfaceContainerHighest: brandCanvas,
      ),
      scaffoldBackgroundColor: brandCanvas,
      textTheme: _buildTextTheme(brandDark, brandMuted),
      cardTheme: const CardThemeData(
        color: brandCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: brandBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: brandCanvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: brandDark),
        titleTextStyle: GoogleFonts.inter(
          color: brandDark,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: brandGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: spacingLg,
            vertical: spacingMd,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: brandGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: brandDark,
          elevation: 0,
          side: const BorderSide(color: brandBorder, width: 1),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brandCard,
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: brandBorder, width: 1),
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: brandBorder, width: 1),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: brandGreen, width: 1.5),
        ),
        errorBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: Color(0xFFDC2626), width: 1),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: spacingMd,
          vertical: spacingMd,
        ),
        hintStyle: GoogleFonts.inter(color: brandMuted, fontSize: 14),
      ),
      chipTheme: const ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: brandBorder, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        thickness: 1.0,
        color: brandBorder,
        space: 1.0,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: brandDark,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: brandCard,
      ),
      dialogTheme: const DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: brandCard,
      ),
    );
  }

  // ━━━━━━━━━━ DARK THEME (Forest Night) ━━━━━━━━━━
  static ThemeData get darkTheme {
    const darkBg = Color(0xFF10281C); // Deep Forest Dark
    const darkSurface = Color(0xFF163E2B);
    const darkBorder = Color(0xFF23553C);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: brandGreen,
        onPrimary: Colors.white,
        primaryContainer: darkSurface,
        onPrimaryContainer: Colors.white,
        secondary: brandOrange,
        onSecondary: Colors.white,
        surface: darkSurface,
        onSurface: Colors.white,
        error: Color(0xFFEF4444),
        outline: darkBorder,
        surfaceContainerHighest: darkBg,
      ),
      scaffoldBackgroundColor: darkBg,
      textTheme: _buildTextTheme(Colors.white, const Color(0xFFA7C2B4)),
      cardTheme: const CardThemeData(
        color: darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: darkBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: darkBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: GoogleFonts.inter(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w700,
        ),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: brandOrange,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      ),
      dialogTheme: const DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: darkSurface,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: darkSurface,
      ),
    );
  }
}

/// Extension to access semantic transaction colors from theme
extension ThemeColorExtensions on ColorScheme {
  Color get income => brightness == Brightness.dark
      ? AppTheme.incomeDark
      : AppTheme.incomeLight;
  Color get expense => brightness == Brightness.dark
      ? AppTheme.expenseDark
      : AppTheme.expenseLight;
  Color get credit => brightness == Brightness.dark
      ? AppTheme.creditDark
      : AppTheme.creditLight;
  Color get transfer => brightness == Brightness.dark
      ? AppTheme.transferDark
      : AppTheme.transferLight;
  Color get investment => brightness == Brightness.dark
      ? AppTheme.investmentDark
      : AppTheme.investmentLight;
  Color get success => brightness == Brightness.dark
      ? AppTheme.incomeDark
      : AppTheme.incomeLight;
  Color get warning => brightness == Brightness.dark
      ? AppTheme.budgetWarning
      : AppTheme.budgetWarning;
}
