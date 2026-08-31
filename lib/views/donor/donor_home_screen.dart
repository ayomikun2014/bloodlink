import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/donor/donor_home_screen.dart
//
// Donor dashboard view displaying stats, eligibility banners, availability,
// and matching requests needing prompt action.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/donor_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/providers/notification_provider.dart';
import 'package:bloodlink/views/donor/eligibility_card.dart';
import 'package:bloodlink/views/donor/request_card.dart';
import 'package:bloodlink/widgets/blood_group_badge.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';

/// Main homepage dashboard for blood donors.
class DonorHomeScreen extends StatelessWidget {
  const DonorHomeScreen({super.key});

  Future<void> _uploadScheduledTest(BuildContext context) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (picked != null && context.mounted) {
      final authProvider = context.read<AuthProvider>();
      AppDialogs.showLoadingDialog(context, message: 'Uploading test result...');

      final success = await authProvider.uploadBloodTestResult(
        File(picked.path),
      );

      if (!context.mounted) return;
      AppDialogs.hideLoadingDialog(context);

      if (success) {
        AppDialogs.showSuccessSnack(
          context,
          'Blood test uploaded successfully. Verification is now pending.',
        );
      } else {
        AppDialogs.showErrorSnack(
          context,
          authProvider.errorMessage ?? 'Upload failed. Please try again.',
        );
      }
    }
  }

  /// A single line of scheduled-test detail (icon + text) for the donor card.
  Widget _scheduledInfoLine(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16.0, color: Colors.blue),
          AppSpacing.gapSm,
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13.0, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final donorProvider = context.watch<DonorProvider>();
    final requestProvider = context.watch<RequestProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final donor = donorProvider.donor;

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
            const Text('BloodLink'),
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
            if (user.isNotEmpty) {
              await context.read<AuthProvider>().refreshUser();
              if (context.mounted) {
                final updatedUser = context.read<AuthProvider>().currentUser;
                context.read<DonorProvider>().startListening(updatedUser.uid);
                context.read<RequestProvider>().startDonorRequestsStream(
                  updatedUser.bloodGroup,
                );
              }
            }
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
                    // Welcome & Blood Type Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Welcome back,',
                                style: AppTypography.bodyLg.copyWith(
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.textSecondary,
                                ),
                              ),
                              Text(
                                user.fullName,
                                style: AppTypography.headingMd.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        AppSpacing.gapMd,
                        BloodGroupBadge(
                          bloodGroup: user.bloodGroup,
                          size: BloodBadgeSize.md,
                          showDroplet: true,
                        ),
                      ],
                    ),
                    AppSpacing.gapLg,

                    // Verification status banners
                    if (user.verificationStatus == 'pending') ...[
                      Builder(
                        builder: (context) {
                          final hasResult =
                              user.bloodTestUrl != null &&
                              user.bloodTestUrl!.isNotEmpty;
                          return Card(
                            color: isDark
                                ? const Color(0xFF3E2D1A)
                                : const Color(0xFFFDF4E7),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusLg,
                              ),
                              side: const BorderSide(
                                color: Colors.orange,
                                width: 1.0,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        hasResult
                                            ? Icons.pending_actions
                                            : Icons.upload_file,
                                        color: Colors.orange,
                                        size: 28.0,
                                      ),
                                      AppSpacing.gapMd,
                                      Expanded(
                                        child: Text(
                                          hasResult
                                              ? 'Verification Pending\nWe are reviewing your uploaded blood test result. Active & Available status is locked until verified.'
                                              : 'Blood Test Result Needed\nYou have not uploaded a blood test result yet. Upload it to speed up verification, or an admin may schedule a test for you. Active & Available is locked until verified.',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            height: 1.4,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (!hasResult) ...[
                                    AppSpacing.gapMd,
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.orange,
                                        foregroundColor: Colors.white,
                                        minimumSize: const Size.fromHeight(40),
                                      ),
                                      onPressed: () =>
                                          _uploadScheduledTest(context),
                                      icon: const Icon(Icons.upload_file),
                                      label: const Text(
                                        'Upload Blood Test Result',
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      AppSpacing.gapLg,
                    ] else if (user.verificationStatus == 'scheduled') ...[
                      Card(
                        color: isDark
                            ? const Color(0xFF1F2E3D)
                            : const Color(0xFFE8F4FD),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusLg,
                          ),
                          side: const BorderSide(
                            color: Colors.blue,
                            width: 1.0,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.event,
                                    color: Colors.blue,
                                    size: 28.0,
                                  ),
                                  AppSpacing.gapMd,
                                  Expanded(
                                    child: Text(
                                      'Blood Test Scheduled\nYour test is scheduled for ${user.scheduledTestDate != null ? DateFormat('yyyy-MM-dd HH:mm').format(user.scheduledTestDate!) : "soon"}.',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.4,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (user.scheduledTestHospital != null)
                                _scheduledInfoLine(
                                  Icons.local_hospital,
                                  'Center: ${user.scheduledTestHospital}',
                                ),
                              if (user.scheduledTestAddress != null)
                                _scheduledInfoLine(
                                  Icons.location_on,
                                  user.scheduledTestAddress!,
                                ),
                              if (user.scheduledTestIsPaid != null)
                                _scheduledInfoLine(
                                  Icons.payments,
                                  user.scheduledTestIsPaid!
                                      ? 'Cost: ${user.scheduledTestCost ?? "Paid"}'
                                      : 'Cost: Free',
                                ),
                              if (user.scheduledTestNotes != null &&
                                  user.scheduledTestNotes!.isNotEmpty)
                                _scheduledInfoLine(
                                  Icons.info_outline,
                                  user.scheduledTestNotes!,
                                ),
                              AppSpacing.gapMd,
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size.fromHeight(40),
                                ),
                                onPressed: () => _uploadScheduledTest(context),
                                icon: const Icon(Icons.upload_file),
                                label: const Text('Upload Test Result Photo'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      AppSpacing.gapLg,
                    ],

                    // Eligibility status panel
                    if (donor != null) ...[
                      EligibilityCard(
                        donor: donor,
                        verificationStatus: user.verificationStatus,
                      ),
                      AppSpacing.gapLg,
                    ],

                    // Availability Switch
                    if (donor != null)
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusLg,
                          ),
                          side: BorderSide(
                            color: isDark
                                ? AppColors.darkOutline
                                : AppColors.outline,
                          ),
                        ),
                        child: SwitchListTile(
                          value:
                              user.verificationStatus == 'verified' &&
                              donor.availableToDonate,
                          activeThumbColor: isDark
                              ? AppColors.darkPrimary
                              : AppColors.primary,
                          onChanged: user.verificationStatus == 'verified'
                              ? (val) async {
                                  await context
                                      .read<DonorProvider>()
                                      .setAvailability(user.uid, val);
                                }
                              : null,
                          title: Text(
                            'Active & Available',
                            style: AppTypography.bodyLg.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            donor.availableToDonate
                                ? 'Hospitals can contact you in emergencies.'
                                : 'You are currently hidden from matching lists.',
                            style: AppTypography.bodySm.copyWith(
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    AppSpacing.gapLg,

                    // Emergency banner alert
                    if (requestProvider.emergencyRequests.isNotEmpty) ...[
                      _EmergencyAlertBanner(
                        count: requestProvider.emergencyRequests.length,
                      ),
                      AppSpacing.gapLg,
                    ],

                    // Section: Matching requests
                    Text('Matching Requests', style: AppTypography.headingSm),
                    AppSpacing.gapMd,

                    if (requestProvider.donorRequests.isEmpty)
                      const EmptyState(
                        icon: Icons.done_all_rounded,
                        title: 'No Active Requests',
                        message:
                            'There are no matching blood requests right now. We will notify you if an emergency arises.',
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: requestProvider.donorRequests.length,
                        separatorBuilder: (context, index) => AppSpacing.gapMd,
                        itemBuilder: (context, index) {
                          final request = requestProvider.donorRequests[index];
                          return RequestCard(
                            request: request,
                            onTap: () {
                              requestProvider.selectRequest(request);
                              Navigator.of(
                                context,
                              ).pushNamed(AppRoutes.requestDetail);
                            },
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

/// Stylized critical alarm block shown when emergency requests are pending.
class _EmergencyAlertBanner extends StatelessWidget {
  final int count;

  const _EmergencyAlertBanner({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.dangerSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.flash_on, color: AppColors.danger, size: 28.0),
          AppSpacing.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CRITICAL ALERTS PENDING',
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.danger,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'There are $count emergency request${count == 1 ? '' : 's'} matching your blood type. Please check compatibility.',
                  style: AppTypography.bodySm.copyWith(
                    color: AppColors.danger.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
