// ============================================================================
// lib/core/theme/app_spacing.dart
//
// Establishes a strict 4pt spacing scale, border radii, and widget dimensions.
//
// IMPORTANT SAFETY DESIGN:
//   No raw double spacing sizes (like margin: 15 or padding: 22) should exist
//   in layout code. Everything must refer to [AppSpacing] constants.
// ============================================================================

import 'package:flutter/material.dart';

/// The central spacing, radius, and dimension system for BloodLink.
abstract final class AppSpacing {
  // ── 4pt scale ─────────────────────────────────────────────────────────────
  static const double xxs = 4.0;
  static const double xs = 8.0;
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double lg = 24.0;
  static const double xl = 32.0;
  static const double xxl = 48.0;

  // ── Radii ─────────────────────────────────────────────────────────────────
  static const double radiusSm = 8.0;   // Chips, small controls
  static const double radiusMd = 12.0;  // Text fields
  static const double radiusLg = 16.0;  // Cards, buttons
  static const double radiusXl = 24.0;  // Bottom sheets, pill badges

  // ── Dimensions ────────────────────────────────────────────────────────────
  static const double buttonHeight = 52.0;
  static const double fieldHeight = 56.0;
  
  static const double iconSm = 18.0;
  static const double iconMd = 24.0;
  static const double iconLg = 32.0;

  static const double avatarSm = 36.0;
  static const double avatarMd = 48.0;
  static const double avatarLg = 88.0;

  // ── Ready-made EdgeInsets ─────────────────────────────────────────────────
  static const EdgeInsets screenPadding = EdgeInsets.symmetric(horizontal: md);
  static const EdgeInsets cardPadding = EdgeInsets.all(md);
  static const EdgeInsets sectionGap = EdgeInsets.symmetric(vertical: lg);

  // ── SizedBox Helpers ──────────────────────────────────────────────────────
  static const SizedBox gapXxs = SizedBox(width: xxs, height: xxs);
  static const SizedBox gapXs = SizedBox(width: xs, height: xs);
  static const SizedBox gapSm = SizedBox(width: sm, height: sm);
  static const SizedBox gapMd = SizedBox(width: md, height: md);
  static const SizedBox gapLg = SizedBox(width: lg, height: lg);
  static const SizedBox gapXl = SizedBox(width: xl, height: xl);
  static const SizedBox gapXxl = SizedBox(width: xxl, height: xxl);
}
