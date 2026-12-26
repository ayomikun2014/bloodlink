// ============================================================================
// lib/views/admin/admin_requests_screen.dart
//
// Registry table listing all patient blood requests raised.
// Incorporates status controllers and progress indicators.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/providers/user_provider.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'package:bloodlink/widgets/status_chip.dart';
import 'package:bloodlink/widgets/app_avatar.dart';
import 'package:bloodlink/models/user_model.dart';

/// Registry of all patient requests raised.
class AdminRequestsScreen extends StatefulWidget {
  const AdminRequestsScreen({super.key});

  @override
  State<AdminRequestsScreen> createState() => _AdminRequestsScreenState();
}

class _AdminRequestsScreenState extends State<AdminRequestsScreen> {
  UserModel? _selectedStaff;

  Color _movementColor(String status) {
    switch (status) {
      case DonorResponse.statusArrived:
        return AppColors.success;
      case DonorResponse.statusOnMyWay:
        return AppColors.info;
      default:
        return Colors.orange;
    }
  }

  /// Consolidated live roster of every donor currently committed to an open
  /// request — who they are, their movement status, and which hospital
  /// they are donating at.
  Widget _buildReadyToDonateRoster(
    BuildContext context,
    List<BloodRequestModel> openRequests,
    bool isDark,
  ) {
    final users = context.watch<UserProvider>().users;
    final entries =
        <({BloodRequestModel request, String uid, DonorResponse response})>[];
    for (final r in openRequests) {
      for (final e in r.donorResponses.entries) {
        entries.add((request: r, uid: e.key, response: e.value));
      }
    }
    if (entries.isEmpty) return const SizedBox.shrink();
    entries.sort(
      (a, b) => b.response.updatedAt.compareTo(a.response.updatedAt),
    );

    String nameOf(String uid) {
      for (final u in users) {
        if (u.uid == uid) return '${u.fullName} (${u.bloodGroup})';
      }
      return 'Donor ${uid.length > 6 ? uid.substring(0, 6).toUpperCase() : uid}';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        0,
      ),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.volunteer_activism,
                  color: AppColors.primary,
                  size: 20.0,
                ),
                AppSpacing.gapSm,
                Text(
                  'Ready to Donate (${entries.length})',
                  style: AppTypography.bodyLg.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            AppSpacing.gapSm,
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 190.0),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: entries.length,
                separatorBuilder: (context, index) => AppSpacing.gapSm,
                itemBuilder: (context, index) {
                  final e = entries[index];
                  final color = _movementColor(e.response.status);
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Icon(Icons.circle, size: 10.0, color: color),
                      ),
                      AppSpacing.gapSm,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nameOf(e.uid),
                              style: AppTypography.bodySm.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${e.response.displayStatus} • ${e.request.hospital} • committed ${DateHelper.timeAgo(e.response.respondedAt)}',
                              style: AppTypography.caption.copyWith(
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<RequestProvider>().startAllRequestsStream();
      context.read<UserProvider>().startAllUsersStream();
    });
  }

  Future<void> _updateStatus(
    BuildContext context,
    String requestId,
    RequestStatus status,
  ) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Update Status',
      message:
          'Are you sure you want to change this request status to ${status.displayName}?',
      confirmLabel: 'Confirm Change',
      isDestructive: status == RequestStatus.cancelled,
    );

    if (confirmed == true && context.mounted) {
      final success = await context.read<RequestProvider>().updateStatus(
        requestId,
        status,
      );
      if (context.mounted) {
        if (success) {
          AppDialogs.showSuccessSnack(
            context,
            'Request status updated successfully.',
          );
        } else {
          final error = context.read<RequestProvider>().errorMessage;
          AppDialogs.showErrorSnack(
            context,
            error ?? 'Failed to change request status.',
          );
        }
      }
    }
  }

  Future<void> _showAppliedDonorsDialog(
    BuildContext context,
    BloodRequestModel request,
  ) async {
    final users = context.read<UserProvider>().users;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final responses = request.donorResponses.entries.toList();

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.volunteer_activism, color: AppColors.primary),
              AppSpacing.gapSm,
              Expanded(
                child: Text(
                  'Applied Donors (${responses.length})',
                  style: AppTypography.headingSm,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 450.0,
            child: responses.isEmpty
                ? const EmptyState(
                    icon: Icons.people_outline,
                    title: 'No Applications',
                    message: 'No donors have committed to this request yet.',
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: responses.length,
                    separatorBuilder: (context, index) => const Divider(),
                    itemBuilder: (context, index) {
                      final entry = responses[index];
                      final donorUid = entry.key;
                      final response = entry.value;

                      final donor = users.firstWhere(
                        (u) => u.uid == donorUid,
                        orElse: () => UserModel(
                          uid: donorUid,
                          fullName: 'Unknown Donor',
                          email: 'Unknown Email',
                          phone: 'Unknown Phone',
                          role: UserRole.donor,
                          bloodGroup: 'Unknown',
                          verificationStatus: '',
                          gender: Gender.male,
                          dateOfBirth: DateTime(1990),
                          isActive: true,
                          createdAt: DateTime.now(),
                        ),
                      );

                      final statusColor = _movementColor(response.status);

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xs,
                        ),
                        child: Row(
                          children: [
                            AppAvatar(
                              photoUrl: donor.photoUrl,
                              name: donor.fullName,
                              size: 40.0,
                            ),
                            AppSpacing.gapMd,
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${donor.fullName} (${donor.bloodGroup})',
                                    style: AppTypography.bodyMd.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    'Phone: ${donor.phone.isNotEmpty ? donor.phone : "Not set"}',
                                    style: AppTypography.caption.copyWith(
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                  Text(
                                    'Email: ${donor.email}',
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
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: statusColor),
                                  ),
                                  child: Text(
                                    response.displayStatus,
                                    style: TextStyle(
                                      color: statusColor,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                AppSpacing.gapXs,
                                Text(
                                  DateHelper.timeAgo(response.updatedAt),
                                  style: AppTypography.caption,
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final requestProvider = context.watch<RequestProvider>();
    final userProvider = context.watch<UserProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_selectedStaff == null) {
      final employees = userProvider.users
          .where((u) => u.role == UserRole.staff)
          .toList();

      return Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Request Registry by Requester',
                      style: AppTypography.headingSm,
                    ),
                    IconButton(
                      onPressed: () {
                        context
                            .read<RequestProvider>()
                            .startAllRequestsStream();
                        context.read<UserProvider>().startAllUsersStream();
                      },
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Refresh',
                    ),
                  ],
                ),
              ),
              const Divider(),
              _buildReadyToDonateRoster(
                context,
                requestProvider.allRequests
                    .where(
                      (r) =>
                          r.status == RequestStatus.pending ||
                          r.status == RequestStatus.matched,
                    )
                    .toList(),
                isDark,
              ),
              Expanded(
                child: employees.isEmpty
                    ? const EmptyState(
                        icon: Icons.people_outline,
                        title: 'No Staff Found',
                        message:
                            'Register staff members to track requests raised.',
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 260.0,
                              mainAxisSpacing: AppSpacing.md,
                              crossAxisSpacing: AppSpacing.md,
                              childAspectRatio: 1.1,
                            ),
                        itemCount: employees.length,
                        itemBuilder: (context, index) {
                          final emp = employees[index];
                          final count = requestProvider.allRequests
                              .where((r) => r.requesterId == emp.uid)
                              .length;

                          return AppCard(
                            onTap: () {
                              setState(() {
                                _selectedStaff = emp;
                              });
                            },
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AppAvatar(
                                  photoUrl: emp.photoUrl,
                                  name: emp.fullName,
                                  size: 48.0,
                                ),
                                AppSpacing.gapSm,
                                Text(
                                  emp.hospital ?? 'No Hospital Set',
                                  style: AppTypography.bodyMd.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'Staff: ${emp.fullName}',
                                  style: AppTypography.caption.copyWith(
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.textSecondary,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                AppSpacing.gapSm,
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        (isDark
                                                ? AppColors.darkPrimary
                                                : AppColors.primary)
                                            .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '$count Requests Raised',
                                    style: TextStyle(
                                      color: isDark
                                          ? AppColors.darkPrimary
                                          : AppColors.primary,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    }

    // Filter staff's requests
    final staffRequests = requestProvider.allRequests
        .where((r) => r.requesterId == _selectedStaff!.uid)
        .toList();

    final activeRequests = staffRequests
        .where(
          (r) =>
              r.status == RequestStatus.pending ||
              r.status == RequestStatus.matched,
        )
        .toList();

    final completedRequests = staffRequests
        .where(
          (r) =>
              r.status == RequestStatus.fulfilled ||
              r.status == RequestStatus.cancelled,
        )
        .toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _selectedStaff = null),
              ),
              AppSpacing.gapSm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Requests by ${_selectedStaff!.hospital ?? _selectedStaff!.fullName}',
                      style: AppTypography.bodyLg.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Staff: ${_selectedStaff!.fullName} • ${_selectedStaff!.email}',
                      style: AppTypography.caption.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(56.0),
            child: Container(
              margin: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              padding: const EdgeInsets.all(4.0),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurfaceVariant
                    : AppColors.surfaceVariant,
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                border: Border.all(
                  color: isDark
                      ? AppColors.darkOutline.withValues(alpha: 0.5)
                      : AppColors.outline.withValues(alpha: 0.5),
                  width: 1.0,
                ),
              ),
              child: TabBar(
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: isDark ? AppColors.darkPrimary : AppColors.primary,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  boxShadow: [
                    BoxShadow(
                      color:
                          (isDark ? AppColors.darkPrimary : AppColors.primary)
                              .withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                labelColor: AppColors.onPrimary,
                unselectedLabelColor: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.textSecondary,
                labelStyle: AppTypography.label.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                unselectedLabelStyle: AppTypography.label.copyWith(
                  fontWeight: FontWeight.normal,
                ),
                tabs: const [
                  Tab(
                    height: 38,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.pending_actions_outlined, size: 18),
                        SizedBox(width: AppSpacing.xs),
                        Text('Active / Matching'),
                      ],
                    ),
                  ),
                  Tab(
                    height: 38,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.task_alt_outlined, size: 18),
                        SizedBox(width: AppSpacing.xs),
                        Text('Completed / Cancelled'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: TabBarView(
          children: [
            _buildRequestsList(context, activeRequests, isDark),
            _buildRequestsList(context, completedRequests, isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildRequestsList(
    BuildContext context,
    List<BloodRequestModel> requests,
    bool isDark,
  ) {
    if (requests.isEmpty) {
      return const EmptyState(
        icon: Icons.list_alt_outlined,
        title: 'No Requests Found',
        message: 'No requests matched the tab filter.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: requests.length,
      separatorBuilder: (context, index) => AppSpacing.gapMd,
      itemBuilder: (context, index) {
        final request = requests[index];
        return AppCard(
          onTap: () => _showAppliedDonorsDialog(context, request),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                        style: AppTypography.label.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  AppSpacing.gapMd,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.hospital,
                          style: AppTypography.bodyLg.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Patient: ${request.patientName} • Reason: ${request.reason}',
                          style: AppTypography.bodySm.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              AppSpacing.gapMd,
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
              ClipRRect(
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                child: LinearProgressIndicator(
                  value: request.fulfilmentProgress,
                  backgroundColor: isDark
                      ? AppColors.darkOutline
                      : AppColors.outline,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.primary,
                  ),
                  minHeight: 6.0,
                ),
              ),
              if (request.status == RequestStatus.pending ||
                  request.status == RequestStatus.matched) ...[
                AppSpacing.gapMd,
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => _updateStatus(
                        context,
                        request.id,
                        RequestStatus.cancelled,
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      child: const Text('Cancel Request'),
                    ),
                    AppSpacing.gapSm,
                    AppButton(
                      label: 'Mark Fulfilled',
                      onPressed: () => _updateStatus(
                        context,
                        request.id,
                        RequestStatus.fulfilled,
                      ),
                      isFullWidth: false,
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
