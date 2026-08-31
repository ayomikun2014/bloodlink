// ============================================================================
// lib/widgets/app_background.dart
//
// Wraps a screen's body with an animated floating logo background.
// Multiple small logo.png images drift and rotate gently across the screen
// at very low opacity, creating a subtle, living background effect.
// Used app-wide via AppScaffold for both admin and user panels.
// ============================================================================

import 'dart:math';
import 'package:flutter/material.dart';

/// A wrapper widget that overlays animated floating logo images behind content.
class AppBackground extends StatefulWidget {
  final Widget child;

  /// Overrides the default `theme.scaffoldBackgroundColor` fill.
  /// Pass [Colors.transparent] to let a parent's own background (e.g. a
  /// gradient) show through while keeping the floating-logo effect on top.
  final Color? backgroundColor;

  const AppBackground({super.key, required this.child, this.backgroundColor});

  @override
  State<AppBackground> createState() => _AppBackgroundState();
}

class _AppBackgroundState extends State<AppBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_FloatingLogo> _logos;

  @override
  void initState() {
    super.initState();

    // Fixed seed for deterministic, consistent layout across sessions
    final random = Random(42);
    _logos = List.generate(10, (i) {
      return _FloatingLogo(
        startX: random.nextDouble(),
        startY: random.nextDouble(),
        driftX: 0.15 + random.nextDouble() * 0.35,
        driftY: 0.10 + random.nextDouble() * 0.30,
        size: 18.0 + random.nextDouble() * 22.0,
        baseAngle: random.nextDouble() * 2 * pi,
        spinRate: (random.nextDouble() - 0.5) * 2 * pi,
        alpha: 0.03 + random.nextDouble() * 0.035,
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 40),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      height: double.infinity,
      color: widget.backgroundColor ?? theme.scaffoldBackgroundColor,
      child: Stack(
        children: [
          // ── Animated floating logos layer ─────────────────────────────────
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRect(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      return LayoutBuilder(
                        builder: (context, constraints) {
                          final w = constraints.maxWidth;
                          final h = constraints.maxHeight;
                          final t = _controller.value;

                          return Stack(
                            clipBehavior: Clip.hardEdge,
                            children: _logos.map((logo) {
                              // Compute position with smooth wrapping
                              final x =
                                  ((logo.startX + t * logo.driftX) % 1.0) * w;
                              final y =
                                  ((logo.startY + t * logo.driftY) % 1.0) * h;
                              final angle = logo.baseAngle + t * logo.spinRate;
                              final opacity = isDark
                                  ? logo.alpha * 0.5
                                  : logo.alpha;

                              return Positioned(
                                left: x - logo.size / 2,
                                top: y - logo.size / 2,
                                child: Transform.rotate(
                                  angle: angle,
                                  child: Opacity(
                                    opacity: opacity,
                                    child: Image.asset(
                                      'assets/images/logo.png',
                                      width: logo.size,
                                      height: logo.size,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),

          // ── Content layer ────────────────────────────────────────────────
          widget.child,
        ],
      ),
    );
  }
}

/// Data model for a floating logo particle.
class _FloatingLogo {
  /// Normalized starting X position (0–1).
  final double startX;

  /// Normalized starting Y position (0–1).
  final double startY;

  /// X drift distance per full animation cycle (fraction of screen width).
  final double driftX;

  /// Y drift distance per full animation cycle (fraction of screen height).
  final double driftY;

  /// Pixel size of the rendered logo.
  final double size;

  /// Starting rotation angle in radians.
  final double baseAngle;

  /// Total rotation per animation cycle in radians.
  final double spinRate;

  /// Base opacity (very low for subtle effect).
  final double alpha;

  const _FloatingLogo({
    required this.startX,
    required this.startY,
    required this.driftX,
    required this.driftY,
    required this.size,
    required this.baseAngle,
    required this.spinRate,
    required this.alpha,
  });
}
