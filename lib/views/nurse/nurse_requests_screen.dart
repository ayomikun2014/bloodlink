import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/nurse/nurse_requests_screen.dart
//
// List view showing all open and pending blood requests for staff dashboard.
// Integrates status selectors and search filter criteria.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'package:bloodlink/widgets/status_chip.dart';
import 'package:bloodlink/widgets/request_activity_strip.dart';

/// Active listing page of all hospital open requests.
class NurseRequestsScreen extends StatefulWidget {
  const NurseRequestsScreen({super.key});

  @override
  State<NurseRequestsScreen> createState() => _NurseRequestsScreenState();
}

class _NurseRequestsScreenState extends State<NurseRequestsScreen> {
  RequestUrgency? _filterUrgency;
  RequestStatus? _filterStatus;

  @override
  Widget build(BuildContext context) {
    final requestProvider = context.watch<RequestProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Filter requests in client-side memory
    final filtered = requestProvider.openRequests.where((r) {
      if (_filterUrgency != null && r.urgency != _filterUrgency) return false;
      if (_filterStatus != null && r.status != _filterStatus) return false;
      return true;
    }).toList();

    return AppScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Patient Requests'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Filters section
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    // Urgency Filter Dropdown
                    DropdownButton<RequestUrgency?>(
                      value: _filterUrgency,
                      hint: const Text('All Urgency'),
                      underline: const SizedBox(),
                      icon: const Icon(Icons.arrow_drop_down, size: 20),
                      style: AppTypography.bodySm.copyWith(
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.textPrimary,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('All Urgency'),
                        ),
                        ...RequestUrgency.values.map(
                          (u) => DropdownMenuItem(
                            value: u,
                            child: Text(u.displayName),
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        setState(() => _filterUrgency = val);
                      },
                    ),
                    AppSpacing.gapMd,

                    // Status Filter Dropdown
                    DropdownButton<RequestStatus?>(
                      value: _filterStatus,
                      hint: const Text('All Status'),
                      underline: const SizedBox(),
                      icon: const Icon(Icons.arrow_drop_down, size: 20),
                      style: AppTypography.bodySm.copyWith(
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.textPrimary,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('All Status'),
                        ),
                        ...RequestStatus.values.map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(s.displayName),
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        setState(() => _filterStatus = val);
                      },
                    ),
                  ],
                ),
              ),
            ),
            const Divider(),

            // List of requests
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500.0),
                  child: RefreshIndicator(
                    onRefresh: () async {
                      context.read<RequestProvider>().startOpenRequestsStream();
                    },
                    child: filtered.isEmpty
                        ? const SingleChildScrollView(
                            physics: AlwaysScrollableScrollPhysics(),
                            child: EmptyState(
                              icon: Icons.list_alt_rounded,
                              title: 'No Requests Found',
                              message:
                                  'Adjust your status or urgency filters and try again.',
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            itemCount: filtered.length,
                            separatorBuilder: (context, index) =>
                                AppSpacing.gapMd,
                            itemBuilder: (context, index) {
                              final request = filtered[index];
                              return AppCard(
                                onTap: () {
                                  requestProvider.selectRequest(request);
                                  Navigator.of(
                                    context,
                                  ).pushNamed(AppRoutes.requestManage);
                                },
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 40.0,
                                          height: 40.0,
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
                                                    fontWeight: FontWeight.bold,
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
                                                overflow: TextOverflow.ellipsis,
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
                                        // Badge: pending responders count
                                        if (request.pendingResponderCount > 0)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              left: AppSpacing.sm,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.primary,
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              '${request.pendingResponderCount}',
                                              style: AppTypography.caption
                                                  .copyWith(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 11,
                                                  ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    AppSpacing.gapMd,
                                    const Divider(),
                                    AppSpacing.gapSm,
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        StatusChip.urgency(request.urgency),
                                        Text(
                                          'Units: ${request.unitsFulfilled} / ${request.unitsNeeded}',
                                          style: AppTypography.bodySm.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          DateHelper.timeAgo(request.createdAt),
                                          style: AppTypography.caption,
                                        ),
                                      ],
                                    ),

                                    AppSpacing.gapMd,
                                    RequestActivityStrip(request: request),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
