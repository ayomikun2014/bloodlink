// ============================================================================
// lib/widgets/branded_loader.dart
//
// A premium branded loading overlay showing the BloodLink logo.png with
// pulse and glow animations. Used as a transition overlay before operations
// (login, navigation) for a minimum of 2 seconds.
//
// Also provides BrandedLoaderWidget for inline use (e.g., splash screen).
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/theme/app_colors.dart';

/// Shows a branded loading overlay while executing [task].
/// The overlay stays visible for at least [minDuration] (default 2 seconds).
/// Returns the result of [task].
Future<T> showBrandedLoader<T>(
  BuildContext context, {
  required Future<T> Function() task,
  Duration minDuration = const Duration(seconds: 2),
}) async {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 400),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.8, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          ),
          child: child,
        ),
      );
    },
    pageBuilder: (context, animation, secondaryAnimation) =>
        const PopScope(canPop: false, child: _BrandedLoaderContent()),
  );

  try {
    // Run the task and minimum-duration timer concurrently
    final List<dynamic> results = await Future.wait([
      task(),
      Future<void>.delayed(minDuration),
    ]);
    return results[0] as T;
  } finally {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Full-screen branded loader dialog content
// ─────────────────────────────────────────────────────────────────────────────

class _BrandedLoaderContent extends StatefulWidget {
  const _BrandedLoaderContent();

  @override
  State<_BrandedLoaderContent> createState() => _BrandedLoaderContentState();
}

class _BrandedLoaderContentState extends State<_BrandedLoaderContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(
      begin: 0.85,
      end: 1.08,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

    _glowAnimation = Tween<double>(
      begin: 4.0,
      end: 28.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.45),
                    blurRadius: _glowAnimation.value,
                    spreadRadius: _glowAnimation.value * 0.3,
                  ),
                  BoxShadow(
                    color: AppColors.primaryLight.withValues(alpha: 0.2),
                    blurRadius: _glowAnimation.value * 2,
                    spreadRadius: _glowAnimation.value * 0.1,
                  ),
                ],
              ),
              child: Image.asset(
                'assets/images/logo.png',
                width: 100,
                height: 100,
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Inline logo loader widget (e.g., for splash screen bottom indicator)
// ─────────────────────────────────────────────────────────────────────────────

/// A small pulsing logo.png widget for use as an inline loading indicator.
class BrandedLoaderWidget extends StatefulWidget {
  final double size;

  const BrandedLoaderWidget({super.key, this.size = 32.0});

  @override
  State<BrandedLoaderWidget> createState() => _BrandedLoaderWidgetState();
}

class _BrandedLoaderWidgetState extends State<BrandedLoaderWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(
      begin: 0.7,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: Opacity(
            opacity: 0.6 + 0.4 * _scaleAnimation.value,
            child: Image.asset(
              'assets/images/logo.png',
              width: widget.size,
              height: widget.size,
            ),
          ),
        );
      },
    );
  }
}
