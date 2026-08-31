// ============================================================================
// lib/widgets/status_chip.dart
//
// Displays status and metadata states using colors, text, and icons.
// Includes pulsing animation loops for emergency urgency levels.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';

/// Configurable status chip display widget.
class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final Color surfaceColor;
  final IconData? icon;
  final bool shouldPulse;

  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    required this.surfaceColor,
    this.icon,
    this.shouldPulse = false,
  });

  // ── Named Constructors ────────────────────────────────────────────────────

  /// Urgency level indicator chip. Alerts and emergency chips animate.
  factory StatusChip.urgency(RequestUrgency urgency) {
    switch (urgency) {
      case RequestUrgency.emergency:
        return StatusChip(
          label: 'EMERGENCY',
          color: AppColors.danger,
          surfaceColor: AppColors.dangerSurface,
          icon: Icons.flash_on,
          shouldPulse: true,
        );
      case RequestUrgency.urgent:
        return const StatusChip(
          label: 'Urgent',
          color: AppColors.warning,
          surfaceColor: AppColors.warningSurface,
          icon: Icons.warning_amber,
        );
      case RequestUrgency.routine:
        return const StatusChip(
          label: 'Routine',
          color: AppColors.info,
          surfaceColor: AppColors.infoSurface,
          icon: Icons.info_outline,
        );
    }
  }

  /// Request status state chip.
  factory StatusChip.requestStatus(RequestStatus status) {
    switch (status) {
      case RequestStatus.pending:
        return const StatusChip(
          label: 'Pending',
          color: AppColors.warning,
          surfaceColor: AppColors.warningSurface,
          icon: Icons.hourglass_empty,
        );
      case RequestStatus.matched:
        return const StatusChip(
          label: 'Matched',
          color: AppColors.info,
          surfaceColor: AppColors.infoSurface,
          icon: Icons.people_outline,
        );
      case RequestStatus.fulfilled:
        return const StatusChip(
          label: 'Fulfilled',
          color: AppColors.success,
          surfaceColor: AppColors.successSurface,
          icon: Icons.check_circle_outline,
        );
      case RequestStatus.cancelled:
        return const StatusChip(
          label: 'Cancelled',
          color: AppColors.textDisabled,
          surfaceColor: AppColors.surfaceVariant,
          icon: Icons.cancel_outlined,
        );
    }
  }

  /// Blood inventory status chip.
  factory StatusChip.unitStatus(UnitStatus status) {
    switch (status) {
      case UnitStatus.available:
        return const StatusChip(
          label: 'Available',
          color: AppColors.success,
          surfaceColor: AppColors.successSurface,
          icon: Icons.inventory_2_outlined,
        );
      case UnitStatus.reserved:
        return const StatusChip(
          label: 'Reserved',
          color: AppColors.info,
          surfaceColor: AppColors.infoSurface,
          icon: Icons.bookmark_border,
        );
      case UnitStatus.used:
        return const StatusChip(
          label: 'Used',
          color: AppColors.textSecondary,
          surfaceColor: AppColors.surfaceVariant,
          icon: Icons.check,
        );
      case UnitStatus.expired:
        return const StatusChip(
          label: 'Expired',
          color: AppColors.danger,
          surfaceColor: AppColors.dangerSurface,
          icon: Icons.error_outline,
        );
      case UnitStatus.discarded:
        return const StatusChip(
          label: 'Discarded',
          color: AppColors.textDisabled,
          surfaceColor: AppColors.surfaceVariant,
          icon: Icons.delete_outline,
        );
    }
  }

  /// Donor eligibility status chip.
  factory StatusChip.eligibility(bool isEligible) {
    return isEligible
        ? const StatusChip(
            label: 'Eligible',
            color: AppColors.success,
            surfaceColor: AppColors.successSurface,
            icon: Icons.check_circle,
          )
        : const StatusChip(
            label: 'Cooldown / Ineligible',
            color: AppColors.warning,
            surfaceColor: AppColors.warningSurface,
            icon: Icons.remove_circle_outline,
          );
  }

  /// Inventory volume stock alert chip.
  factory StatusChip.stock(int count) {
    if (count <= 2) {
      return StatusChip(
        label: 'Critical',
        color: AppColors.danger,
        surfaceColor: AppColors.dangerSurface,
        icon: Icons.report,
        shouldPulse: true,
      );
    }
    if (count <= 5) {
      return const StatusChip(
        label: 'Low Stock',
        color: AppColors.warning,
        surfaceColor: AppColors.warningSurface,
        icon: Icons.warning,
      );
    }
    return const StatusChip(
      label: 'In Stock',
      color: AppColors.success,
      surfaceColor: AppColors.successSurface,
      icon: Icons.done_all,
    );
  }

  // ── Layout ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final chipContent = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
        border: Border.fromBorderSide(
          BorderSide(color: color.withValues(alpha: 0.2), width: 1.0),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: 14.0),
            AppSpacing.gapXxs,
          ],
          Text(
            label,
            style: AppTypography.bodySm.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    if (shouldPulse) {
      return _PulsingWrapper(child: chipContent);
    }

    return chipContent;
  }
}

/// Helper stateful widget to wrap a pulsing UI component.
class _PulsingWrapper extends StatefulWidget {
  final Widget child;

  const _PulsingWrapper({required this.child});

  @override
  State<_PulsingWrapper> createState() => _PulsingWrapperState();
}

class _PulsingWrapperState extends State<_PulsingWrapper>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.5, end: 1.0).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _animation,
      child: widget.child,
    );
  }
}
