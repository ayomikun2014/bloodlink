// ============================================================================
// lib/widgets/app_card.dart
//
// Custom container widgets configured to inherit themed card guidelines.
// Defines AppCard and AppSection layout blocks.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';

/// Flat container styled with outline borders and optional tap actions.
class AppCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets? padding;
  final Color? color;
  final BorderSide? border;

  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.color,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final defaultBorder = BorderSide(
      color: isDark ? AppColors.darkOutline : AppColors.outline,
      width: 1.0,
    );

    final widgetCard = Card(
      color: color ?? (isDark ? AppColors.darkSurface : AppColors.surface),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        side: border ?? defaultBorder,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Padding(
          padding: padding ?? AppSpacing.cardPadding,
          child: child,
        ),
      ),
    );

    return widgetCard;
  }
}

/// A titled container module to structure lists and settings menus.
class AppSection extends StatelessWidget {
  final String title;
  final Widget child;
  final String? trailingLabel;
  final VoidCallback? onTrailingTap;

  const AppSection({
    super.key,
    required this.title,
    required this.child,
    this.trailingLabel,
    this.onTrailingTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: AppTypography.headingSm.copyWith(
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.textPrimary,
              ),
            ),
            if (trailingLabel != null && onTrailingTap != null)
              TextButton(
                onPressed: onTrailingTap,
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  trailingLabel!,
                  style: AppTypography.label.copyWith(
                    color: isDark ? AppColors.darkPrimary : AppColors.primary,
                    fontSize: 13.0,
                  ),
                ),
              ),
          ],
        ),
        AppSpacing.gapSm,
        child,
      ],
    );
  }
}
