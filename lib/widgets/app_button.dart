// ============================================================================
// lib/widgets/app_button.dart
//
// Implements core custom buttons using spacing, colors, and typography tokens.
// Includes AppButton, AppIconButton, and AppFab widgets.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';

/// Supported visual button variants.
enum AppButtonVariant { primary, secondary, danger, outline, text }

/// A unified, highly-configurable primary action button.
/// Includes an integrated loading indicator to prevent double taps.
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final bool isFullWidth;
  final AppButtonVariant variant;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.isFullWidth = true,
    this.variant = AppButtonVariant.primary,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Resolve colors based on current button variant
    Color bg;
    Color fg;
    BorderSide border = BorderSide.none;

    switch (variant) {
      case AppButtonVariant.primary:
        bg = isDark ? AppColors.darkPrimary : AppColors.primary;
        fg = isDark ? AppColors.textPrimary : AppColors.onPrimary;
        break;
      case AppButtonVariant.secondary:
        bg = AppColors.primarySurface;
        fg = AppColors.primary;
        break;
      case AppButtonVariant.danger:
        bg = AppColors.danger;
        fg = AppColors.onPrimary;
        break;
      case AppButtonVariant.outline:
        bg = Colors.transparent;
        fg = isDark ? AppColors.darkPrimary : AppColors.primary;
        border = BorderSide(color: fg, width: 1.5);
        break;
      case AppButtonVariant.text:
        bg = Colors.transparent;
        fg = isDark ? AppColors.darkPrimary : AppColors.primary;
        break;
    }

    final buttonStyle =
        ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          elevation: 0,
          minimumSize: Size(
            isFullWidth ? double.infinity : 0,
            AppSpacing.buttonHeight,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            side: border,
          ),
          textStyle: AppTypography.label,
        ).copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return variant == AppButtonVariant.outline ||
                      variant == AppButtonVariant.text
                  ? Colors.transparent
                  : AppColors.textDisabled.withValues(alpha: 0.15);
            }
            return bg;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AppColors.textDisabled;
            }
            return fg;
          }),
        );

    // Disable clicks during loading states
    final clickAction = (isLoading || onPressed == null) ? null : onPressed;

    Widget buttonContent;
    if (isLoading) {
      buttonContent = SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.0,
          valueColor: AlwaysStoppedAnimation<Color>(fg),
        ),
      );
    } else {
      buttonContent = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: AppSpacing.iconSm),
            AppSpacing.gapXs,
          ],
          Text(label),
        ],
      );
    }

    return ElevatedButton(
      style: buttonStyle,
      onPressed: clickAction,
      child: buttonContent,
    );
  }
}

/// A custom circular icon button containing optional badge numbers.
class AppIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final int badgeCount;
  final Color? color;
  final Color? iconColor;

  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.badgeCount = 0,
    this.color,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finalBgColor = color ?? theme.colorScheme.surfaceContainerHighest;
    final finalIconColor = iconColor ?? theme.colorScheme.onSurface;

    Widget button = InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(50),
      child: Container(
        height: 48,
        width: 48,
        decoration: BoxDecoration(color: finalBgColor, shape: BoxShape.circle),
        child: Icon(icon, color: finalIconColor, size: AppSpacing.iconMd),
      ),
    );

    if (badgeCount > 0) {
      button = Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              child: Center(
                child: Text(
                  badgeCount > 99 ? '99+' : badgeCount.toString(),
                  style: AppTypography.caption.copyWith(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return button;
  }
}

/// A customized Extended Floating Action Button.
class AppFab extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  const AppFab({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FloatingActionButton.extended(
      onPressed: onPressed,
      backgroundColor: isDark ? AppColors.darkPrimary : AppColors.primary,
      foregroundColor: isDark ? AppColors.textPrimary : AppColors.onPrimary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
      ),
      icon: Icon(icon, size: AppSpacing.iconSm),
      label: Text(label, style: AppTypography.label),
    );
  }
}
