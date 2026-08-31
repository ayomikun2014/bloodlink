// ============================================================================
// lib/core/responsive/responsive.dart
//
// Responsive layout utilities for handling mobile, tablet, and desktop viewports.
// Helps handle screen resizing without layout explosions.
// ============================================================================

import 'package:flutter/material.dart';

/// Screen size categories.
enum ScreenSize { mobile, tablet, desktop }

/// Helper extension on [BuildContext] to simplify responsive queries.
extension ResponsiveExtension on BuildContext {
  /// Resolves the screen width of the current layout context.
  double get screenWidth => MediaQuery.of(this).size.width;

  /// Resolves the current screen size enum based on width breakpoints.
  ScreenSize get screenSize {
    final width = screenWidth;
    if (width > 1024) return ScreenSize.desktop;
    if (width >= 600) return ScreenSize.tablet;
    return ScreenSize.mobile;
  }

  bool get isMobile => screenSize == ScreenSize.mobile;
  bool get isTablet => screenSize == ScreenSize.tablet;
  bool get isDesktop => screenSize == ScreenSize.desktop;
}

/// A responsive widget builder that swaps layout hierarchy based on screen size.
class Responsive extends StatelessWidget {
  final Widget mobile;
  final Widget? tablet;
  final Widget? desktop;

  const Responsive({
    super.key,
    required this.mobile,
    this.tablet,
    this.desktop,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width > 1024) {
          return desktop ?? tablet ?? mobile;
        }
        if (width >= 600) {
          return tablet ?? mobile;
        }
        return mobile;
      },
    );
  }
}

/// Layout box to constrain and center wide web layouts (like admin views)
/// so they do not stretch forms and cards to unreasonable screen widths.
class MaxWidthBox extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const MaxWidthBox({
    super.key,
    required this.child,
    this.maxWidth = 1200.0,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
