import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/nurse/nurse_home_screen.dart
//
// Nurse dashboard home screen. Displays hospital stock counts, quick shortcuts,
// and matching lists of open requests.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/inventory_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/providers/analytics_provider.dart';
import 'package:bloodlink/providers/notification_provider.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'package:bloodlink/widgets/stat_card.dart';
import 'package:bloodlink/widgets/status_chip.dart';
import 'package:bloodlink/widgets/request_activity_strip.dart';

/// Homepage dashboard for clinical staff.
class NurseHomeScreen extends StatelessWidget {
  const NurseHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final staff = context.watch<AuthProvider>().currentUser;
    final inventoryProvider = context.watch<InventoryProvider>();
    final requestProvider = context.watch<RequestProvider>();
    final analyticsProvider = context.watch<AnalyticsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Image.asset(
              'assets/images/logo.png',
              width: 26.0,
              height: 26.0,
              fit: BoxFit.contain,
            ),
            AppSpacing.gapSm,
            const Text('BloodLink Staff'),
          ],
        ),
        actions: [
          Builder(
            builder: (context) {
              final currentUser = context.watch<AuthProvider>().currentUser;
              final uid = currentUser.uid;
              if (uid.isEmpty) return const SizedBox.shrink();

              final notifProvider = context.watch<NotificationProvider>();
              final unreadCount = notifProvider.unreadCount;

              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.notifications_none_outlined),
                    onPressed: () {
                      Navigator.pushNamed(context, AppRoutes.notifications);
                    },
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          unreadCount > 99 ? '99+' : '$unreadCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          AppSpacing.gapSm,
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            // Force reload maintenance jobs and stats
            final inv = context.read<InventoryProvider>();
            final req = context.read<RequestProvider>();
            final analytics = context.read<AnalyticsProvider>();
            await context.read<AuthProvider>().refreshUser();
            await inv.markExpiredUnits();
            req.startOpenRequestsStream();
            await analytics.loadDashboard();
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header welcome
                    Text(
                      'Welcome back,',
                      style: AppTypography.bodyLg.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      staff.fullName,
                      style: AppTypography.headingMd.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    AppSpacing.gapLg,

                    // Summary KPI Statistics
                    Row(
                      children: [
                        Expanded(
                          child: StatCard(
                            icon: Icons.kitchen,
                            value: '${inventoryProvider.totalUsableUnits}',
                            label: 'Usable Units',
                            color: AppColors.success,
                          ),
                        ),
                        AppSpacing.gapMd,
                        Expanded(
                          child: StatCard(
                            icon: Icons.volunteer_activism,
                            value: '${analyticsProvider.stats.totalUsedUnits}',
                            label: 'Used Units',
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
                            icon: Icons.dangerous_outlined,
                            value:
                                '${analyticsProvider.stats.totalExpiredUnits}',
                            label: 'Expired Units',
                            color: AppColors.danger,
                          ),
                        ),
                        AppSpacing.gapMd,
                        Expanded(
                          child: StatCard(
                            icon: Icons.report_problem_outlined,
                            value: '${requestProvider.openCount}',
                            label: 'Open Requests',
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    AppSpacing.gapLg,

                    // Action shortcuts list
                    Text('Quick Actions', style: AppTypography.headingSm),
                    AppSpacing.gapMd,

                    Row(
                      children: [
                        Expanded(
                          child: AppCard(
                            onTap: () {
                              Navigator.of(
                                context,
                              ).pushNamed(AppRoutes.createRequest);
                            },
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.add_alert_outlined,
                                  color: AppColors.primary,
                                  size: 32.0,
                                ),
                                AppSpacing.gapSm,
                                Text(
                                  'Raise Request',
                                  style: AppTypography.bodyMd.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                        AppSpacing.gapMd,
                        Expanded(
                          child: AppCard(
                            onTap: () {
                              Navigator.of(
                                context,
                              ).pushNamed(AppRoutes.recordDonation);
                            },
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.volunteer_activism_outlined,
                                  color: AppColors.success,
                                  size: 32.0,
                                ),
                                AppSpacing.gapSm,
                                Text(
                                  'Record Donor',
                                  style: AppTypography.bodyMd.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                        AppSpacing.gapMd,
                        Expanded(
                          child: AppCard(
                            onTap: () {
                              Navigator.of(
                                context,
                              ).pushNamed(AppRoutes.addBloodUnit);
                            },
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.add_box_outlined,
                                  color: AppColors.info,
                                  size: 32.0,
                                ),
                                AppSpacing.gapSm,
                                Text(
                                  'Add Unit',
                                  style: AppTypography.bodyMd.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    AppSpacing.gapLg,

                    // Active Requests section
                    Builder(
                      builder: (context) {
                        final openRequestsList = requestProvider.openRequests
                            .where(
                              (r) =>
                                  r.status == RequestStatus.pending ||
                                  r.status == RequestStatus.matched,
                            )
                            .toList();

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Open Requests',
                                  style: AppTypography.headingSm,
                                ),
                                if (openRequestsList.isNotEmpty)
                                  Text(
                                    '${openRequestsList.length} pending',
                                    style: AppTypography.bodySm.copyWith(
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                            AppSpacing.gapMd,

                            if (openRequestsList.isEmpty)
                              const EmptyState(
                                icon: Icons.done_all_rounded,
                                title: 'No Pending Requests',
                                message:
                                    'All patients have been matched and transfusion units fulfilled successfully.',
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: openRequestsList.take(5).length,
                                separatorBuilder: (context, index) =>
                                    AppSpacing.gapMd,
                                itemBuilder: (context, index) {
                                  final request = openRequestsList[index];
                                  return AppCard(
                                    onTap: () {
                                      requestProvider.selectRequest(request);
                                      Navigator.of(
                                        context,
                                      ).pushNamed(AppRoutes.requestManage);
                                    },
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 44.0,
                                              height: 44.0,
                                              decoration: const BoxDecoration(
                                                color: AppColors.primary,
                                                shape: BoxShape.circle,
                                              ),
                                              child: Center(
                                                child: Text(
                                                  request.bloodGroup,
                                                  style: AppTypography.label
                                                      .copyWith(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                ),
                                              ),
                                            ),
                                            AppSpacing.gapMd,
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    request.hospital,
                                                    style: AppTypography.bodyLg
                                                        .copyWith(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  Text(
                                                    'Patient: ${request.patientName}',
                                                    style: AppTypography.bodySm
                                                        .copyWith(
                                                          color: isDark
                                                              ? AppColors
                                                                    .darkTextSecondary
                                                              : AppColors
                                                                    .textSecondary,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            AppSpacing.gapSm,
                                            StatusChip.urgency(request.urgency),
                                          ],
                                        ),
                                        AppSpacing.gapMd,
                                        RequestActivityStrip(request: request),
                                      ],
                                    ),
                                  );
                                },
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
