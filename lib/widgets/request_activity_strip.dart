// ============================================================================
// lib/widgets/request_activity_strip.dart
//
// A premium, constant row-based activity strip showing live donor statuses
// (Committed, On Way, Arrived, Completed, Rejected).
// Automatically updates with operation changes and stays aligned on a single row.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/models/blood_request_model.dart';

/// A sleek horizontal strip presenting live donor movement metrics.
class RequestActivityStrip extends StatelessWidget {
  final BloodRequestModel request;

  const RequestActivityStrip({super.key, required this.request});

  Widget _buildItem(
    BuildContext context,
    IconData icon,
    String label,
    int count,
    Color color,
    bool isDark,
  ) {
    final hasActiveCount = count > 0;
    return Expanded(
      child: Tooltip(
        message: '$label: $count',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13.0,
              color: color.withValues(alpha: hasActiveCount ? 1.0 : 0.35),
            ),
            const SizedBox(height: 3),
            Text(
              '$count',
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.bold,
                color: isDark
                    ? (hasActiveCount
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.25))
                    : (hasActiveCount
                          ? Colors.black87
                          : Colors.black.withValues(alpha: 0.25)),
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(
                color: isDark
                    ? (hasActiveCount
                          ? Colors.white70
                          : Colors.white.withValues(alpha: 0.25))
                    : (hasActiveCount
                          ? Colors.black54
                          : Colors.black.withValues(alpha: 0.25)),
                fontSize: 8.5,
                fontWeight: hasActiveCount
                    ? FontWeight.w600
                    : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 4.0),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.02)
            : Colors.black.withValues(alpha: 0.012),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.04),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildItem(
            context,
            Icons.volunteer_activism_outlined,
            'Committed',
            request.committedCount,
            Colors.orange,
            isDark,
          ),
          _buildDivider(isDark),
          _buildItem(
            context,
            Icons.directions_run,
            'On Way',
            request.onWayCount,
            AppColors.info,
            isDark,
          ),
          _buildDivider(isDark),
          _buildItem(
            context,
            Icons.where_to_vote,
            'Arrived',
            request.arrivedCount,
            AppColors.success,
            isDark,
          ),
          _buildDivider(isDark),
          _buildItem(
            context,
            Icons.check_circle_outline,
            'Complete',
            request.completedCount,
            AppColors.success,
            isDark,
          ),
          _buildDivider(isDark),
          _buildItem(
            context,
            Icons.cancel_outlined,
            'Reject',
            request.rejectedCount,
            AppColors.danger,
            isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildDivider(bool isDark) {
    return Container(
      width: 0.8,
      height: 18,
      color: isDark
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.black.withValues(alpha: 0.05),
    );
  }
}
