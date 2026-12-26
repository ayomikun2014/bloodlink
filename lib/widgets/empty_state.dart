// ============================================================================
// lib/widgets/empty_state.dart
//
// Friendly empty layout state helper displays when data structures are empty.
// Includes styled icons, descriptive titles, and callback action prompts.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/widgets/app_button.dart';

/// Informative empty layout view.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  // ── Named Constructors ────────────────────────────────────────────────────

  /// Emits when no compatible blood requests match the signed-in donor profile.
  factory EmptyState.noRequests() {
    return const EmptyState(
      icon: Icons.bloodtype_outlined,
      title: 'No requests right now',
      message:
          "When a hospital needs your blood type, you'll see it here. Thank you for staying ready!",
    );
  }

  /// Emits when a donor has no verified donation logs.
  factory EmptyState.noDonations() {
    return const EmptyState(
      icon: Icons.history,
      title: 'No donations yet',
      message:
          'Your completed donation records will appear here. Ready to make an impact?',
    );
  }

  /// Emits when the blood bank stock registers zero units.
  factory EmptyState.noStock() {
    return const EmptyState(
      icon: Icons.kitchen_outlined,
      title: 'The fridge is empty',
      message:
          'No blood units match current search criteria. Record a donation to update the bank.',
    );
  }

  /// Emits when search queries match zero items.
  factory EmptyState.noResults() {
    return const EmptyState(
      icon: Icons.search_off,
      title: 'Nothing matched your search',
      message: 'Double-check spellings or filter options and try again.',
    );
  }

  /// Emits during network connection or Firestore fetch failures.
  factory EmptyState.error(String? errorMessage, VoidCallback onRetry) {
    return EmptyState(
      icon: Icons.error_outline,
      title: 'Something went wrong',
      message:
          errorMessage ??
          'Could not complete query. Please check your connection.',
      actionLabel: 'Try Again',
      onAction: onRetry,
    );
  }

  // ── Layout ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 64.0,
              color: isDark
                  ? AppColors.darkTextSecondary.withValues(alpha: 0.5)
                  : AppColors.textSecondary.withValues(alpha: 0.4),
            ),
            AppSpacing.gapMd,
            Text(
              title,
              style: AppTypography.headingMd.copyWith(
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            AppSpacing.gapXs,
            Text(
              message,
              style: AppTypography.bodyMd.copyWith(
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null && onAction != null) ...[
              AppSpacing.gapLg,
              AppButton(
                label: actionLabel!,
                onPressed: onAction!,
                isFullWidth: false,
                variant: AppButtonVariant.primary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
