// ============================================================================
// lib/core/theme/app_typography.dart
//
// Defines typography style tokens for BloodLink using Google Fonts.
// Poppins is used for prominent headlines and statistics.
// Inter is used for clean, highly legible body copy and UI labels.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The central typography definition system for BloodLink.
abstract final class AppTypography {
  // ── Poppins Styles (Headings & Numbers) ────────────────────────────────────
  
  static TextStyle get displayLg => GoogleFonts.poppins(
        fontSize: 30.0,
        fontWeight: FontWeight.bold,
        height: 1.2,
      );

  static TextStyle get headingLg => GoogleFonts.poppins(
        fontSize: 24.0,
        fontWeight: FontWeight.w600,
        height: 1.2,
      );

  static TextStyle get headingMd => GoogleFonts.poppins(
        fontSize: 20.0,
        fontWeight: FontWeight.w600,
        height: 1.2,
      );

  static TextStyle get headingSm => GoogleFonts.poppins(
        fontSize: 17.0,
        fontWeight: FontWeight.w600,
        height: 1.2,
      );

  static TextStyle get numeric => GoogleFonts.poppins(
        fontSize: 28.0,
        fontWeight: FontWeight.bold,
        height: 1.1,
      );

  // ── Inter Styles (Body & Labels) ──────────────────────────────────────────

  static TextStyle get bodyLg => GoogleFonts.inter(
        fontSize: 16.0,
        fontWeight: FontWeight.normal,
        height: 1.4,
      );

  static TextStyle get bodyMd => GoogleFonts.inter(
        fontSize: 14.0,
        fontWeight: FontWeight.normal,
        height: 1.4,
      );

  static TextStyle get bodySm => GoogleFonts.inter(
        fontSize: 13.0,
        fontWeight: FontWeight.normal,
        height: 1.4,
      );

  static TextStyle get label => GoogleFonts.inter(
        fontSize: 14.0,
        fontWeight: FontWeight.w600,
        height: 1.2,
      );

  static TextStyle get caption => GoogleFonts.inter(
        fontSize: 12.0,
        fontWeight: FontWeight.normal,
        height: 1.2,
      );

  // ── Material 3 TextTheme Bridge ────────────────────────────────────────────

  /// Constructs a custom Material 3 TextTheme mapped to the BloodLink style guide.
  static TextTheme buildTextTheme(Color primaryText, Color secondaryText) {
    return TextTheme(
      displayLarge: displayLg.copyWith(color: primaryText),
      displayMedium: numeric.copyWith(color: primaryText), // Mapping numeric style to displayMedium
      headlineLarge: headingLg.copyWith(color: primaryText),
      headlineMedium: headingMd.copyWith(color: primaryText),
      headlineSmall: headingSm.copyWith(color: primaryText),
      bodyLarge: bodyLg.copyWith(color: primaryText),
      bodyMedium: bodyMd.copyWith(color: primaryText),
      bodySmall: bodySm.copyWith(color: secondaryText),
      labelLarge: label.copyWith(color: primaryText),
      labelMedium: label.copyWith(color: secondaryText),
      labelSmall: caption.copyWith(color: secondaryText),
    );
  }
}
