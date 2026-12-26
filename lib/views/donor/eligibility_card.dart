// ============================================================================
// lib/views/donor/eligibility_card.dart
//
// Displays donor eligibility status (cooldown progress or eligibility approval).
// Uses dynamic HSL-based color mappings and clean progress indicators.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/widgets/app_card.dart';

/// Renders a dynamic, modern eligibility panel for donors.
class EligibilityCard extends StatelessWidget {
  final DonorModel donor;
  final String verificationStatus;

  const EligibilityCard({
    super.key,
    required this.donor,
    required this.verificationStatus,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final isVerified = verificationStatus == 'verified';
    final hasDonated = donor.lastDonationDate != null;
    final inCooldown =
        hasDonated && DateHelper.isInCooldown(donor.lastDonationDate);
    final isEligible = isVerified && donor.isEligible && !inCooldown;

    // Build cooldown state details
    int daysLeft = 0;
    double progress = 1.0;
    String cooldownStr = '';

    if (inCooldown) {
      final nextDate = donor.nextEligibleDate!;
      daysLeft = DateHelper.daysUntil(nextDate);
      // Ensure positive days left
      if (daysLeft < 0) daysLeft = 0;

      final daysSince = DateHelper.daysSince(donor.lastDonationDate!);
      // standard 90 days cooldown
      progress = (daysSince / 90.0).clamp(0.0, 1.0);
      cooldownStr = 'Next eligible: ${DateHelper.formatDate(nextDate)}';
    }

    // Modern color theme mappings based on state
    final Color badgeColor;
    final Color textColor;
    final Color iconColor;
    final IconData statusIcon;

    if (!isVerified) {
      if (verificationStatus == 'scheduled') {
        badgeColor = isDark
            ? AppColors.info.withValues(alpha: 0.15)
            : AppColors.infoSurface;
        textColor = isDark
            ? AppColors.info.withValues(alpha: 0.9)
            : AppColors.info;
        iconColor = textColor;
        statusIcon = Icons.calendar_month_rounded;
      } else {
        badgeColor = isDark
            ? AppColors.warning.withValues(alpha: 0.15)
            : AppColors.warningSurface;
        textColor = isDark
            ? AppColors.warning.withValues(alpha: 0.9)
            : AppColors.warning;
        iconColor = textColor;
        statusIcon = Icons.hourglass_empty_rounded;
      }
    } else if (isEligible) {
      badgeColor = isDark
          ? AppColors.success.withValues(alpha: 0.15)
          : AppColors.successSurface;
      textColor = isDark
          ? AppColors.success.withValues(alpha: 0.9)
          : AppColors.success;
      iconColor = textColor;
      statusIcon = Icons.check_circle_rounded;
    } else if (inCooldown) {
      badgeColor = isDark
          ? AppColors.warning.withValues(alpha: 0.15)
          : AppColors.warningSurface;
      textColor = isDark
          ? AppColors.warning.withValues(alpha: 0.9)
          : AppColors.warning;
      iconColor = textColor;
      statusIcon = Icons.hourglass_empty_rounded;
    } else {
      badgeColor = isDark
          ? AppColors.darkPrimary.withValues(alpha: 0.15)
          : AppColors.dangerSurface;
      textColor = isDark ? AppColors.darkPrimary : AppColors.danger;
      iconColor = textColor;
      statusIcon = Icons.info_outline_rounded;
    }

    return AppCard(
      color: badgeColor,
      border: BorderSide(color: textColor.withValues(alpha: 0.2)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(statusIcon, color: iconColor, size: 28.0),
              AppSpacing.gapMd,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      !isVerified
                          ? (verificationStatus == 'scheduled'
                                ? 'Verification Scheduled'
                                : 'Verification Pending')
                          : (isEligible
                                ? 'Eligible to Donate'
                                : inCooldown
                                ? 'In Cooldown Period'
                                : 'Temporarily Deferred'),
                      style: AppTypography.headingSm.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (!isVerified)
                      Text(
                        verificationStatus == 'scheduled'
                            ? 'Please complete your scheduled blood test.'
                            : 'Upload your blood test result and await admin approval.',
                        style: AppTypography.bodySm.copyWith(
                          color: textColor.withValues(alpha: 0.8),
                        ),
                      )
                    else if (isEligible)
                      Text(
                        'You are ready to save lives today!',
                        style: AppTypography.bodySm.copyWith(
                          color: textColor.withValues(alpha: 0.8),
                        ),
                      )
                    else if (inCooldown)
                      Text(
                        '$daysLeft days left of recovery',
                        style: AppTypography.bodySm.copyWith(
                          color: textColor.withValues(alpha: 0.8),
                        ),
                      )
                    else
                      Text(
                        donor.ineligibilityReason ??
                            'Please check with clinical staff.',
                        style: AppTypography.bodySm.copyWith(
                          color: textColor.withValues(alpha: 0.8),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (inCooldown) ...[
            AppSpacing.gapMd,
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor: textColor.withValues(alpha: 0.1),
                valueColor: AlwaysStoppedAnimation<Color>(textColor),
                minHeight: 6.0,
              ),
            ),
            AppSpacing.gapSm,
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${(progress * 100).toInt()}% recovered',
                  style: AppTypography.label.copyWith(
                    color: textColor.withValues(alpha: 0.8),
                  ),
                ),
                Text(
                  cooldownStr,
                  style: AppTypography.label.copyWith(
                    color: textColor.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
