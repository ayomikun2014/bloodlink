// ============================================================================
// lib/views/admin/admin_dashboard_screen.dart
//
// Admin dashboard analytics overview. Displays KPI charts, fl_chart graphs,
// and plain-English AI diagnostics.
// ============================================================================

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/providers/analytics_provider.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/stat_card.dart';
import 'package:bloodlink/widgets/branded_loader.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/core/utils/db_parse.dart';
import 'package:bloodlink/services/analytics_service.dart';
import 'package:bloodlink/services/inventory_service.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'package:bloodlink/providers/user_provider.dart';
import 'package:bloodlink/models/user_model.dart';

/// Analytics overview dashboard for system administrators.
class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final analyticsProvider = context.watch<AnalyticsProvider>();
    final userProvider = context.watch<UserProvider>();
    final stats = analyticsProvider.stats;

    if (analyticsProvider.isLoading) {
      return const Scaffold(
        body: Center(child: BrandedLoaderWidget(size: 64.0)),
      );
    }

    if (analyticsProvider.state == ViewState.error) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.danger,
                  size: 64.0,
                ),
                AppSpacing.gapMd,
                Text(
                  'Dashboard Loading Failed',
                  style: AppTypography.headingSm.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapSm,
                Text(
                  analyticsProvider.errorMessage ??
                      'An unexpected error occurred.',
                  style: AppTypography.bodyMd,
                  textAlign: TextAlign.center,
                ),
                AppSpacing.gapLg,
                ElevatedButton.icon(
                  onPressed: () => analyticsProvider.loadDashboard(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Toolbar
              Row(
                children: [
                  Text('Dashboard Overview', style: AppTypography.headingSm),
                  const Spacer(),
                  IconButton(
                    onPressed: () => analyticsProvider.loadDashboard(),
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                  ),
                ],
              ),
              AppSpacing.gapMd,

              // Section: KPI Rows
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      icon: Icons.people,
                      value: '${stats.totalDonors}',
                      label: 'Total Donors',
                      color: AppColors.primary,
                    ),
                  ),
                  AppSpacing.gapMd,
                  Expanded(
                    child: StatCard(
                      icon: Icons.kitchen,
                      value: '${stats.totalUnits}',
                      label: 'Fridge Stock',
                      color: AppColors.success,
                    ),
                  ),
                  AppSpacing.gapMd,
                  Expanded(
                    child: StatCard(
                      icon: Icons.bloodtype,
                      value: '${(stats.fulfilmentRate * 100).toInt()}%',
                      label: 'Fulfilment Rate',
                      color: AppColors.info,
                    ),
                  ),
                ],
              ),
              AppSpacing.gapMd,
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      icon: Icons.how_to_reg,
                      value: '${stats.pendingUsersApproval}',
                      label: 'Pending Approvals',
                      color: AppColors.warning,
                    ),
                  ),
                  AppSpacing.gapMd,
                  Expanded(
                    child: StatCard(
                      icon: Icons.pending_actions,
                      value: '${stats.pendingRequests}',
                      label: 'Pending Requests',
                      color: AppColors.primary,
                    ),
                  ),
                  AppSpacing.gapMd,
                  Expanded(
                    child: StatCard(
                      icon: Icons.calendar_month,
                      value: '${stats.scheduledDonors}',
                      label: 'Scheduled Tests',
                      color: AppColors.info,
                    ),
                  ),
                ],
              ),
              AppSpacing.gapMd,
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      icon: Icons.volunteer_activism,
                      value: '${stats.totalUsedUnits}',
                      label: 'Used Units',
                      color: AppColors.info,
                    ),
                  ),
                  AppSpacing.gapMd,
                  Expanded(
                    child: StatCard(
                      icon: Icons.dangerous_outlined,
                      value: '${stats.totalExpiredUnits}',
                      label: 'Expired Units',
                      color: AppColors.danger,
                    ),
                  ),
                  AppSpacing.gapMd,
                  Expanded(
                    child: StatCard(
                      icon: Icons.delete_sweep_outlined,
                      value: '${stats.totalDiscardedUnits}',
                      label: 'Discarded Units',
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              AppSpacing.gapLg,

              // Charts Row
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Chart 1: Stock by blood group
                  Expanded(
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Inventory Levels by Blood Group',
                            style: AppTypography.headingSm,
                          ),
                          AppSpacing.gapLg,
                          SizedBox(
                            height: 200.0,
                            child: BarChart(
                              BarChartData(
                                borderData: FlBorderData(show: false),
                                gridData: const FlGridData(show: false),
                                titlesData: FlTitlesData(
                                  leftTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  rightTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  topTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      getTitlesWidget: (val, meta) {
                                        final idx = val.toInt();
                                        if (idx >= 0 &&
                                            idx <
                                                AppConstants
                                                    .bloodGroups
                                                    .length) {
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8.0,
                                            ),
                                            child: Text(
                                              AppConstants.bloodGroups[idx],
                                              style: AppTypography.caption,
                                            ),
                                          );
                                        }
                                        return const SizedBox();
                                      },
                                    ),
                                  ),
                                ),
                                barGroups: List.generate(
                                  AppConstants.bloodGroups.length,
                                  (idx) {
                                    final group = AppConstants.bloodGroups[idx];
                                    final count =
                                        stats.stockByGroup[group] ?? 0;
                                    return BarChartGroupData(
                                      x: idx,
                                      barRods: [
                                        BarChartRodData(
                                          toY: count.toDouble(),
                                          color: AppColors.bloodGroupColor(
                                            group,
                                          ),
                                          width: 16.0,
                                          borderRadius: BorderRadius.circular(
                                            AppSpacing.radiusSm,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  AppSpacing.gapLg,

                  // Chart 2: Donation trend
                  Expanded(
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Monthly Donation Trends',
                            style: AppTypography.headingSm,
                          ),
                          AppSpacing.gapLg,
                          SizedBox(
                            height: 200.0,
                            child: stats.donationTrend.isEmpty
                                ? const Center(
                                    child: Text('No historical data.'),
                                  )
                                : LineChart(
                                    LineChartData(
                                      borderData: FlBorderData(show: false),
                                      gridData: const FlGridData(show: false),
                                      titlesData: FlTitlesData(
                                        leftTitles: const AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                        rightTitles: const AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                        topTitles: const AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                        bottomTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            getTitlesWidget: (val, meta) {
                                              final idx = val.toInt();
                                              if (idx >= 0 &&
                                                  idx <
                                                      stats
                                                          .donationTrend
                                                          .length) {
                                                return Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 8.0,
                                                      ),
                                                  child: Text(
                                                    stats
                                                        .donationTrend[idx]
                                                        .month,
                                                    style:
                                                        AppTypography.caption,
                                                  ),
                                                );
                                              }
                                              return const SizedBox();
                                            },
                                          ),
                                        ),
                                      ),
                                      lineBarsData: [
                                        LineChartBarData(
                                          spots: List.generate(
                                            stats.donationTrend.length,
                                            (idx) {
                                              return FlSpot(
                                                idx.toDouble(),
                                                stats.donationTrend[idx].count
                                                    .toDouble(),
                                              );
                                            },
                                          ),
                                          isCurved: true,
                                          color: AppColors.primary,
                                          barWidth: 3.0,
                                          isStrokeCapRound: true,
                                          dotData: const FlDotData(show: true),
                                          belowBarData: BarAreaData(
                                            show: true,
                                            color: AppColors.primary.withValues(
                                              alpha: 0.1,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              AppSpacing.gapLg,
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Real-Time Audit Logs',
                      style: AppTypography.headingSm,
                    ),
                    AppSpacing.gapMd,
                    const Divider(),
                    StreamBuilder<List<Map<String, dynamic>>>(
                      stream: AnalyticsService(
                        InventoryService(),
                      ).streamRecentLogs(limit: 15),
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return const EmptyState(
                            icon: Icons.error_outline_rounded,
                            title: 'Error Loading Logs',
                            message:
                                'Could not load the real-time system audit logs database stream.',
                          );
                        }

                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: AppSpacing.xl,
                            ),
                            child: Center(
                              child: BrandedLoaderWidget(size: 40.0),
                            ),
                          );
                        }

                        final docs = (snapshot.data ?? <Map<String, dynamic>>[])
                            .where((d) {
                              final action = d['action'] as String? ?? '';
                              return !_hiddenActions.contains(action);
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

                        final isDarkEnv =
                            Theme.of(context).brightness == Brightness.dark;

                        return ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.md,
                          ),
                          itemCount: docs.length,
                          separatorBuilder: (context, index) =>
                              AppSpacing.gapMd,
                          itemBuilder: (context, index) {
                            final data = docs[index];
                            final action =
                                data['action'] as String? ?? 'system_action';
                            final details = Db.jsonMap(data['details']);
                            final time = Db.dateOr(
                              data['timestamp'],
                              DateTime.now(),
                            );

                            final performedByUid =
                                data['performedBy'] as String? ?? 'System';
                            String performedByName = 'System';
                            if (performedByUid != 'System') {
                              final u = userProvider.users.firstWhere(
                                (x) => x.uid == performedByUid,
                                orElse: () => UserModel.empty(),
                              );
                              performedByName = u.isNotEmpty
                                  ? u.fullName
                                  : performedByUid;
                            }

                            return Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: isDarkEnv
                                    ? AppColors.darkSurfaceVariant
                                    : AppColors.surfaceVariant,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(
                                      AppSpacing.sm,
                                    ),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _getReadableAction(action, details),
                                          style: AppTypography.bodyMd.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          'Performed by: $performedByName',
                                          style: AppTypography.caption.copyWith(
                                            color: isDarkEnv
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Internal side-effect actions hidden from the audit view.
  static const Set<String> _hiddenActions = {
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
}
