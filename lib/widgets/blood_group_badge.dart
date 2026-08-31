// ============================================================================
// lib/widgets/blood_group_badge.dart
//
// Renders the designated blood group codes (e.g. "O-") in standard group colors.
// Aids immediate recognition and clinical visibility.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_typography.dart';

/// Available sizes for the blood badge.
enum BloodBadgeSize { sm, md, lg }

/// Circular badge showing a blood group code.
class BloodGroupBadge extends StatelessWidget {
  final String bloodGroup;
  final BloodBadgeSize size;
  final bool showDroplet;

  const BloodGroupBadge({
    super.key,
    required this.bloodGroup,
    this.size = BloodBadgeSize.md,
    this.showDroplet = false,
  });

  @override
  Widget build(BuildContext context) {
    final groupColor = AppColors.bloodGroupColor(bloodGroup);

    double dimension;
    double fontSize;
    double iconSize;

    switch (size) {
      case BloodBadgeSize.sm:
        dimension = 32.0;
        fontSize = 11.0;
        iconSize = 10.0;
        break;
      case BloodBadgeSize.md:
        dimension = 44.0;
        fontSize = 14.0;
        iconSize = 14.0;
        break;
      case BloodBadgeSize.lg:
        dimension = 64.0;
        fontSize = 20.0;
        iconSize = 20.0;
        break;
    }

    return Container(
      width: dimension,
      height: dimension,
      decoration: BoxDecoration(
        color: groupColor,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(3.0),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showDroplet) ...[
                  Icon(
                    Icons.water_drop,
                    color: Colors.white,
                    size: iconSize,
                  ),
                  const SizedBox(width: 2.0),
                ],
                Text(
                  bloodGroup,
                  style: AppTypography.label.copyWith(
                    color: Colors.white,
                    fontSize: fontSize,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
