// ============================================================================
// lib/views/donor/request_card.dart
//
// Stylized card representing a single blood request for donor view dashboard.
// Displays target blood type badge, urgency chip, hospital details, and distance.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/blood_group_badge.dart';
import 'package:bloodlink/widgets/status_chip.dart';

/// Card showing essential info of a blood request.
class RequestCard extends StatelessWidget {
  final BloodRequestModel request;
  final VoidCallback onTap;

  const RequestCard({super.key, required this.request, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BloodGroupBadge(
            bloodGroup: request.bloodGroup,
            size: BloodBadgeSize.md,
            showDroplet: true,
          ),
          AppSpacing.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        request.hospital,
                        style: AppTypography.bodyLg.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    AppSpacing.gapSm,
                    StatusChip.urgency(request.urgency),
                  ],
                ),
                AppSpacing.gapXs,
                Text(
                  'Reason: ${request.reason}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySm.copyWith(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                ),
                AppSpacing.gapSm,
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Needs ${request.unitsNeeded} unit${request.unitsNeeded == 1 ? '' : 's'}',
                      style: AppTypography.label.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      DateHelper.timeAgo(request.createdAt),
                      style: AppTypography.label.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
