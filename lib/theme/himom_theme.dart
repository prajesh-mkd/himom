import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Himom Theme - Elderly-Friendly Design System
/// 
/// Design principles:
/// - Large, high-contrast text for readability
/// - Calming color palette (soft blues/greens)
/// - Large touch targets (min 48dp)
/// - Clear visual hierarchy
class HimomTheme {
  // ============================================
  // COLOR PALETTE
  // ============================================
  
  // Primary Colors - Calming Blues
  static const Color primaryBlue = Color(0xFF2196F3);
  static const Color primaryBlueDark = Color(0xFF1976D2);
  static const Color primaryBlueLight = Color(0xFFBBDEFB);
  
  // Secondary Colors - Reassuring Greens
  static const Color secondaryGreen = Color(0xFF4CAF50);
  static const Color secondaryGreenDark = Color(0xFF388E3C);
  static const Color secondaryGreenLight = Color(0xFFC8E6C9);
  
  // Status Colors
  static const Color statusActive = Color(0xFF4CAF50);      // Green - Service Active
  static const Color statusWarning = Color(0xFFFF9800);     // Orange - Attention
  static const Color statusCritical = Color(0xFFF44336);    // Red - Emergency
  static const Color statusInactive = Color(0xFF9E9E9E);    // Gray - Inactive
  
  // Background Colors
  static const Color backgroundLight = Color(0xFFF5F7FA);
  static const Color backgroundWhite = Color(0xFFFFFFFF);
  static const Color backgroundCard = Color(0xFFFFFFFF);
  
  // Text Colors
  static const Color textPrimary = Color(0xFF212121);
  static const Color textSecondary = Color(0xFF757575);
  static const Color textOnPrimary = Color(0xFFFFFFFF);
  
  // ============================================
  // TEXT STYLES - Large & Readable
  // ============================================
  
  static TextStyle get headingLarge => GoogleFonts.inter(
    fontSize: 32,
    fontWeight: FontWeight.bold,
    color: textPrimary,
    height: 1.3,
  );
  
  static TextStyle get headingMedium => GoogleFonts.inter(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.3,
  );
  
  static TextStyle get headingSmall => GoogleFonts.inter(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.4,
  );
  
  static TextStyle get bodyLarge => GoogleFonts.inter(
    fontSize: 18,
    fontWeight: FontWeight.normal,
    color: textPrimary,
    height: 1.5,
  );
  
  static TextStyle get bodyMedium => GoogleFonts.inter(
    fontSize: 16,
    fontWeight: FontWeight.normal,
    color: textSecondary,
    height: 1.5,
  );
  
  static TextStyle get buttonText => GoogleFonts.inter(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: textOnPrimary,
    height: 1.2,
  );
  
  static TextStyle get statusText => GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: textSecondary,
    height: 1.4,
  );
  
  // ============================================
  // BUTTON STYLES - Large Touch Targets
  // ============================================
  
  static ButtonStyle get primaryButton => ElevatedButton.styleFrom(
    backgroundColor: primaryBlue,
    foregroundColor: textOnPrimary,
    minimumSize: const Size(double.infinity, 60),
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    ),
    elevation: 2,
  );
  
  static ButtonStyle get secondaryButton => ElevatedButton.styleFrom(
    backgroundColor: secondaryGreen,
    foregroundColor: textOnPrimary,
    minimumSize: const Size(double.infinity, 60),
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    ),
    elevation: 2,
  );
  
  static ButtonStyle get outlineButton => OutlinedButton.styleFrom(
    foregroundColor: primaryBlue,
    minimumSize: const Size(double.infinity, 60),
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    ),
    side: const BorderSide(color: primaryBlue, width: 2),
  );
  
  static ButtonStyle get dangerButton => ElevatedButton.styleFrom(
    backgroundColor: statusCritical,
    foregroundColor: textOnPrimary,
    minimumSize: const Size(double.infinity, 60),
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    ),
    elevation: 2,
  );
  
  // ============================================
  // CARD STYLES
  // ============================================
  
  static BoxDecoration get cardDecoration => BoxDecoration(
    color: backgroundCard,
    borderRadius: BorderRadius.circular(20),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.08),
        blurRadius: 20,
        offset: const Offset(0, 4),
      ),
    ],
  );
  
  static BoxDecoration get statusCardActive => BoxDecoration(
    color: backgroundCard,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: statusActive, width: 3),
    boxShadow: [
      BoxShadow(
        color: statusActive.withOpacity(0.2),
        blurRadius: 20,
        offset: const Offset(0, 4),
      ),
    ],
  );
  
  static BoxDecoration get statusCardInactive => BoxDecoration(
    color: backgroundCard,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: statusInactive, width: 2),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.05),
        blurRadius: 10,
        offset: const Offset(0, 2),
      ),
    ],
  );
  
  // ============================================
  // THEME DATA
  // ============================================
  
  static ThemeData get lightTheme => ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    primaryColor: primaryBlue,
    scaffoldBackgroundColor: backgroundLight,
    colorScheme: const ColorScheme.light(
      primary: primaryBlue,
      secondary: secondaryGreen,
      surface: backgroundCard,
      error: statusCritical,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: backgroundWhite,
      foregroundColor: textPrimary,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: headingSmall,
    ),
    cardTheme: CardThemeData(
      color: backgroundCard,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: primaryButton,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: backgroundWhite,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: primaryBlueLight, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: primaryBlueLight, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: primaryBlue, width: 2),
      ),
      labelStyle: bodyMedium,
      hintStyle: bodyMedium.copyWith(color: textSecondary.withOpacity(0.6)),
    ),
  );
}
