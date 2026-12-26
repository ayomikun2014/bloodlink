// ============================================================================
// lib/core/theme/app_colors.dart
//
// Defines the visual color palette tokens for the BloodLink application.
//
// IMPORTANT SAFETY DESIGN:
//   These are the ONLY color values allowed in the app. No custom inline Color
//   instantiations should exist in layout components or pages.
//   This ensures a unified, premium, and easily modifiable design system.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';

/// The central color palette token repository for BloodLink.
abstract final class AppColors {
  // ── BRAND COLORS ─────────────────────────────────────────────────────────
  static const Color primary = Color(
    0xFFC62828,
  ); // Crimson Red (Brand & Buttons)
  static const Color primaryDark = Color(
    0xFF8E0000,
  ); // Darker red for pressed states
  static const Color primaryLight = Color(
    0xFFFF5F52,
  ); // Bright accent/highlight red
  static const Color primarySurface = Color(
    0xFFFDECEA,
  ); // Subtle light red surface wash
  static const Color onPrimary = Color(0xFFFFFFFF); // Text on primary buttons

  // ── ROLE ACCENTS ─────────────────────────────────────────────────────────
  static const Color donorAccent = Color(0xFFC62828); // Crimson
  static const Color nurseAccent = Color(0xFF00796B); // Teal
  static const Color adminAccent = Color(0xFF1565C0); // Blue

  // ── LIGHT NEUTRALS ───────────────────────────────────────────────────────
  static const Color background = Color(0xFFFCF9F9); // Main background wash
  static const Color surface = Color(0xFFFFFFFF); // Cards, Dialogs, Fields
  static const Color surfaceVariant = Color(
    0xFFF3F1F1,
  ); // Inputs and grey blocks
  static const Color outline = Color(0xFFE4E0E0); // Dividers and borders
  static const Color textPrimary = Color(
    0xFF1B1B1B,
  ); // Primary readability text
  static const Color textSecondary = Color(
    0xFF6E6A6A,
  ); // Labels, subtitles, captions
  static const Color textDisabled = Color(
    0xFFA9A5A5,
  ); // Disabled fields/options

  // ── DARK MODE NEUTRALS ───────────────────────────────────────────────────
  static const Color darkBackground = Color(0xFF121212);
  static const Color darkSurface = Color(0xFF1E1E1E);
  static const Color darkSurfaceVariant = Color(0xFF2A2A2A);
  static const Color darkOutline = Color(0xFF333333);
  static const Color darkTextPrimary = Color(0xFFECECEC);
  static const Color darkTextSecondary = Color(0xFFA0A0A0);
  static const Color darkPrimary = Color(
    0xFFEF5350,
  ); // Lighter red for dark mode accessibility

  // ── SEMANTIC STATUSES ────────────────────────────────────────────────────
  static const Color success = Color(0xFF2E7D32);
  static const Color successSurface = Color(0xFFE8F5E9);

  static const Color warning = Color(0xFFED8A00);
  static const Color warningSurface = Color(0xFFFFF4E5);

  static const Color danger = Color(0xFFC62828);
  static const Color dangerSurface = Color(0xFFFDECEA);

  static const Color info = Color(0xFF0277BD);
  static const Color infoSurface = Color(0xFFE3F2FD);

  // ── GAMIFICATION TIERS ───────────────────────────────────────────────────
  static const Color tierPlatinum = Color(0xFF00B4D8); // Cyan
  static const Color tierGold = Color(0xFFFFB703); // Amber
  static const Color tierSilver = Color(0xFFA8A29E); // Grey
  static const Color tierBronze = Color(0xFFB45309); // Brown

  // ── BLOOD GROUP SCANNING MAP ─────────────────────────────────────────────
  // Instant visual pattern matching for clinical safety.
  static const Color groupAPos = Color(0xFFE53935);
  static const Color groupANeg = Color(0xFFEF5350);
  static const Color groupBPos = Color(0xFF1E88E5);
  static const Color groupBNeg = Color(0xFF64B5F6);
  static const Color groupABPos = Color(0xFF8E24AA);
  static const Color groupABNeg = Color(0xFFBA68C8);
  static const Color groupOPos = Color(0xFF43A047);
  static const Color groupONeg = Color(0xFF66BB6A);

  // ── STATIC MAP HELPERS ───────────────────────────────────────────────────

  /// Resolves the specific color assigned to each of the 8 blood groups.
  static Color bloodGroupColor(String group) {
    switch (group.toUpperCase().trim()) {
      case 'A+':
        return groupAPos;
      case 'A-':
        return groupANeg;
      case 'B+':
        return groupBPos;
      case 'B-':
        return groupBNeg;
      case 'AB+':
        return groupABPos;
      case 'AB-':
        return groupABNeg;
      case 'O+':
        return groupOPos;
      case 'O-':
        return groupONeg;
      default:
        return textSecondary;
    }
  }

  /// Resolves semantic colors based on blood request urgency levels.
  static Color urgencyColor(RequestUrgency urgency) {
    switch (urgency) {
      case RequestUrgency.emergency:
        return danger;
      case RequestUrgency.urgent:
        return warning;
      case RequestUrgency.routine:
        return info;
    }
  }

  /// Resolves semantic surface background washes based on blood request urgency.
  static Color urgencySurface(RequestUrgency urgency) {
    switch (urgency) {
      case RequestUrgency.emergency:
        return dangerSurface;
      case RequestUrgency.urgent:
        return warningSurface;
      case RequestUrgency.routine:
        return infoSurface;
    }
  }

  /// Evaluates current inventory stock volume and highlights danger levels.
  static Color stockColor(int count) {
    if (count <= 2) return danger; // Critical stock threshold
    if (count <= 5) return warning; // Low stock threshold
    return success; // Sufficient stock
  }

  /// Returns the accent theme color corresponding to the active role environment.
  static Color roleAccent(UserRole role) {
    switch (role) {
      case UserRole.donor:
        return donorAccent;
      case UserRole.staff:
        return nurseAccent;
      case UserRole.admin:
        return adminAccent;
    }
  }
}
