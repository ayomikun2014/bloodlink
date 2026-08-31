// ============================================================================
// lib/views/admin/admin_reports_screen.dart
//
// Admin audit logs screen. Streams real-time database action logs.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/utils/db_parse.dart';
import 'package:bloodlink/services/analytics_service.dart';
import 'package:bloodlink/services/inventory_service.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_loader.dart';
import 'package:bloodlink/widgets/empty_state.dart';

/// Registry log stream viewer for administrators.
class AdminReportsScreen extends StatelessWidget {
  const AdminReportsScreen({super.key});

  /// Internal side-effect actions that add noise to the audit view.
  static const Set<String> hiddenActions = {
    'donation_recorded_on_donor',
    'logout_error',
  };

  IconData _getActionIcon(String action) {
    if (action.startsWith('donation')) {
      return Icons.volunteer_activism_outlined;
    }
    if (action.startsWith('request')) return Icons.assignment_outlined;
    if (action.startsWith('unit')) {
      if (action.contains('deleted') || action.contains('expired')) {
        return Icons.delete_outline_rounded;
      }
      return Icons.inventory_2_outlined;
    }
    switch (action) {
      case 'donor_registered':
        return Icons.person_add_alt_1_outlined;
      case 'staff_account_created':
        return Icons.badge_outlined;
      case 'user_verified':
        return Icons.verified_outlined;
      case 'blood_test_scheduled':
        return Icons.event_outlined;
      case 'blood_test_cancelled':
      case 'scheduled_test_expired':
        return Icons.event_busy_outlined;
      case 'user_activated':
        return Icons.person_outline;
      case 'user_deactivated':
        return Icons.person_off_outlined;
      case 'profile_photo_updated':
      case 'user_updated':
        return Icons.edit_outlined;
      default:
        return Icons.history_toggle_off_rounded;
    }
  }

  Color _getActionColor(String action) {
    const danger = {
      'user_deactivated',
      'request_cancelled',
      'blood_test_cancelled',
      'unit_deleted',
      'scheduled_test_expired',
    };
    const success = {
      'donation_recorded',
      'user_verified',
      'unit_added',
      'donor_registered',
      'staff_account_created',
    };
    if (danger.contains(action)) return AppColors.danger;
    if (success.contains(action)) return AppColors.success;
    if (action == 'units_expired') return AppColors.warning;
    if (action.startsWith('request')) return AppColors.primary;
    return AppColors.info;
  }

  String _getReadableAction(String action, Map<String, dynamic> details) {
    String cap(Object? v) {
      final s = (v ?? '').toString();
      return s.isEmpty ? '—' : '${s[0].toUpperCase()}${s.substring(1)}';
    }

    switch (action) {
      case 'donor_registered':
        return 'New donor registered (${details['email'] ?? 'donor'})';
      case 'staff_account_created':
        return 'New ${details['role'] ?? 'staff'} account created';
      case 'user_verified':
        return 'Donor approved & verified';
      case 'blood_test_scheduled':
        final where = details['hospital'];
        return 'Blood test scheduled${where != null ? ' at $where' : ''}';
      case 'blood_test_cancelled':
        return 'Scheduled blood test cancelled';
      case 'scheduled_test_expired':
        return 'Scheduled blood test expired';
      case 'user_activated':
        return 'User account activated';
      case 'user_deactivated':
        return 'User account deactivated';
      case 'user_updated':
        return 'User profile updated';
      case 'profile_photo_updated':
        return 'Profile photo updated';
      case 'unit_added':
        return 'Blood unit (${details['group'] ?? '—'}) added to stock';
      case 'unit_deleted':
        return 'Blood unit removed from inventory';
      case 'unit_status_changed':
        return 'Blood unit marked ${cap(details['status'])}';
      case 'units_expired':
        return '${details['count'] ?? 0} unit(s) marked expired';
      case 'units_reserved':
        return '${details['count'] ?? 0} unit(s) reserved for a request';
      case 'request_created':
        return 'Blood request raised '
            '(${details['bloodGroup'] ?? '—'}, ${details['urgency'] ?? 'normal'})';
      case 'request_cancelled':
        return 'Blood request cancelled';
      case 'request_status_changed':
        return 'Request marked ${cap(details['status'])}';
      case 'request_units_added':
        return '${details['unitsAdded'] ?? 0} unit(s) fulfilled on a request';
      case 'donation_recorded':
        return 'Blood donation recorded';
      default:
        return action.replaceAll('_', ' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                'Real-Time Audit Logs',
                style: AppTypography.headingSm,
              ),
            ),
            const Divider(),

            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: AnalyticsService(
                  InventoryService(),
                ).streamRecentLogs(limit: 50),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: 'Error Loading Logs',
                      message:
                          'Could not load the real-time system audit logs database stream.',
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: AppLoader(message: 'Connecting to logs stream...'),
                    );
                  }

                  final docs = (snapshot.data ?? <Map<String, dynamic>>[])
                      .where((d) {
                        final action = d['action'] as String? ?? '';
                        return !hiddenActions.contains(action);
                      })
                      .toList();

                  if (docs.isEmpty) {
                    return const EmptyState(
                      icon: Icons.history_toggle_off_rounded,
                      title: 'Registry Clean',
                      message:
                          'No actions have been logged in the system audit registry yet.',
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    itemCount: docs.length,
                    separatorBuilder: (context, index) => AppSpacing.gapMd,
                    itemBuilder: (context, index) {
                      final data = docs[index];
                      final action =
                          data['action'] as String? ?? 'system_action';
                      final details = Db.jsonMap(data['details']);
                      final time = Db.dateOr(data['timestamp'], DateTime.now());

                      return AppCard(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: _getActionColor(
                                  action,
                                ).withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _getActionIcon(action),
                                color: _getActionColor(action),
                              ),
                            ),
                            AppSpacing.gapMd,
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _getReadableAction(action, details),
                                    style: AppTypography.bodyMd.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    'Performed by: ${data['performedBy'] ?? 'System'}',
                                    style: AppTypography.caption.copyWith(
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            AppSpacing.gapSm,
                            Text(
                              DateHelper.timeAgo(time),
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
