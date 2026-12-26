// ============================================================================
// lib/widgets/blood_group_selector.dart
//
// A tap-to-select grid of 8 blood group badges.
// Provides a cleaner UX than standard dropdowns.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';

/// Interactive grid allowing single-tap selection of blood groups.
class BloodGroupSelector extends StatelessWidget {
  final String? selected;
  final ValueChanged<String> onChanged;
  final bool showError;

  const BloodGroupSelector({
    super.key,
    required this.selected,
    required this.onChanged,
    this.showError = false,
  });

  @override
  Widget build(BuildContext context) {
    final groups = AppConstants.bloodGroups;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Blood Group', style: AppTypography.label),
        AppSpacing.gapXs,
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: AppSpacing.sm,
            mainAxisSpacing: AppSpacing.sm,
            childAspectRatio: 1.4,
          ),
          itemCount: groups.length,
          itemBuilder: (context, index) {
            final group = groups[index];
            final isSelected = selected == group;
            final color = AppColors.bloodGroupColor(group);
            final isDark = Theme.of(context).brightness == Brightness.dark;

            return InkWell(
              onTap: () => onChanged(group),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                decoration: BoxDecoration(
                  color: isSelected ? color : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.fromBorderSide(
                    BorderSide(
                      color: isSelected
                          ? color
                          : (isDark
                                ? AppColors.darkOutline
                                : AppColors.outline),
                      width: isSelected ? 2.0 : 1.0,
                    ),
                  ),
                ),
                child: Center(
                  child: Text(
                    group,
                    style: AppTypography.headingSm.copyWith(
                      color: isSelected
                          ? Colors.white
                          : (isDark
                                ? AppColors.darkTextPrimary
                                : AppColors.textPrimary),
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        if (showError) ...[
          AppSpacing.gapXs,
          Text(
            'Please select a blood group.',
            style: AppTypography.caption.copyWith(color: AppColors.danger),
          ),
        ],
      ],
    );
  }
}
