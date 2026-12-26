// ============================================================================
// lib/views/admin/admin_donors_screen.dart
//
// Registry table listing all registered donors.
// Allows searching, details drawer views, and account status toggles.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/providers/user_provider.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'package:bloodlink/widgets/branded_loader.dart';
import 'package:bloodlink/widgets/web_image.dart';

/// Admin table display for all blood donors.
class AdminDonorsScreen extends StatefulWidget {
  const AdminDonorsScreen({super.key});

  @override
  State<AdminDonorsScreen> createState() => _AdminDonorsScreenState();
}

class _AdminDonorsScreenState extends State<AdminDonorsScreen> {
  final _searchController = TextEditingController();
  String _selectedStatusFilter = 'All';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<UserProvider>().startAllUsersStream();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Opens the uploaded blood test document in the browser / external viewer.
  /// Works on web (new tab) and mobile (external browser) via url_launcher.
  Future<void> _openTestResult(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Approves + activates a donor. Warns first when no blood test result has
  /// been uploaded. Returns true when the donor was successfully approved.
  Future<bool> _approveDonor(BuildContext context, UserModel donorUser) async {
    final hasResult =
        donorUser.bloodTestUrl != null && donorUser.bloodTestUrl!.isNotEmpty;

    final confirmed = await AppDialogs.confirm(
      context,
      title: hasResult ? 'Approve Donor' : 'Approve Without Blood Test?',
      message: hasResult
          ? 'Approve and activate ${donorUser.fullName}? They will be marked as a verified, active donor and can be matched to requests.'
          : '${donorUser.fullName} has NOT uploaded a blood test result. Approving without a verified test result is not recommended. Approve and activate anyway?',
      confirmLabel: hasResult ? 'Approve' : 'Approve Anyway',
      isDestructive: !hasResult,
    );

    if (confirmed != true || !context.mounted) return false;

    final provider = context.read<UserProvider>();
    final success = await provider.verifyUser(donorUser.uid);
    if (!context.mounted) return false;
    if (success) {
      AppDialogs.showSuccessSnack(
        context,
        '${donorUser.fullName} approved and activated.',
      );
    } else {
      AppDialogs.showErrorSnack(
        context,
        provider.errorMessage ?? 'Failed to approve donor.',
      );
    }
    return success;
  }

  Widget _statusBadge(String status) {
    Color bg = Colors.orange.withValues(alpha: 0.15);
    Color fg = Colors.orange;
    String text = 'Pending';
    if (status == 'scheduled') {
      bg = Colors.blue.withValues(alpha: 0.15);
      fg = Colors.blue;
      text = 'Scheduled';
    } else if (status == 'verified') {
      bg = Colors.green.withValues(alpha: 0.15);
      fg = Colors.green;
      text = 'Verified';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: fg),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
          Text(value, style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Future<void> _scheduleTestFlow(
    BuildContext panelContext,
    UserProvider provider,
    String uid,
  ) async {
    final formKey = GlobalKey<FormState>();
    final hospitalCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final costCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime? selectedDateTime;
    bool isPaid = false;
    bool submitting = false;

    await showDialog<void>(
      context: panelContext,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (sbContext, setDialogState) {
            Future<void> pickDateTime() async {
              final d = await showDatePicker(
                context: dialogContext,
                initialDate: DateTime.now().add(const Duration(days: 1)),
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 90)),
              );
              if (d == null) return;
              if (!dialogContext.mounted) return;
              final t = await showTimePicker(
                context: dialogContext,
                initialTime: const TimeOfDay(hour: 9, minute: 0),
              );
              if (t == null) return;
              setDialogState(() {
                selectedDateTime = DateTime(
                  d.year,
                  d.month,
                  d.day,
                  t.hour,
                  t.minute,
                );
              });
            }

            return AlertDialog(
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
              title: const Text('Schedule Blood Test'),
              content: SizedBox(
                width: 450,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppTextField(
                          label: 'Hospital / Test Center',
                          hint: 'e.g. City General Hospital',
                          controller: hospitalCtrl,
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Hospital name is required'
                              : null,
                        ),
                        AppSpacing.gapMd,
                        AppTextField(
                          label: 'Address',
                          hint: 'Full address of the test center',
                          controller: addressCtrl,
                          maxLines: 2,
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Address is required'
                              : null,
                        ),
                        AppSpacing.gapMd,
                        OutlinedButton.icon(
                          onPressed: pickDateTime,
                          icon: const Icon(Icons.calendar_month),
                          label: Text(
                            selectedDateTime == null
                                ? 'Select Date & Time'
                                : selectedDateTime!
                                      .toLocal()
                                      .toString()
                                      .substring(0, 16),
                          ),
                        ),
                        AppSpacing.gapSm,
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Paid test'),
                          subtitle: Text(
                            isPaid
                                ? 'The donor pays for this test'
                                : 'This test is free',
                          ),
                          value: isPaid,
                          activeThumbColor: AppColors.primary,
                          onChanged: (v) => setDialogState(() => isPaid = v),
                        ),
                        if (isPaid) ...[
                          AppSpacing.gapSm,
                          AppTextField(
                            label: 'Cost',
                            hint: r'e.g. ₦5,000',
                            controller: costCtrl,
                            validator: (v) =>
                                isPaid && (v == null || v.trim().isEmpty)
                                ? 'Enter the cost'
                                : null,
                          ),
                        ],
                        AppSpacing.gapMd,
                        AppTextField(
                          label: 'Additional Instructions (optional)',
                          hint: 'e.g. Fast for 8 hours, bring a valid ID',
                          controller: notesCtrl,
                          maxLines: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: submitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          if (selectedDateTime == null) {
                            AppDialogs.showErrorSnack(
                              sbContext,
                              'Please select a date and time.',
                            );
                            return;
                          }
                          setDialogState(() => submitting = true);
                          final success = await provider.scheduleBloodTest(
                            uid,
                            date: selectedDateTime!,
                            hospital: hospitalCtrl.text.trim(),
                            address: addressCtrl.text.trim(),
                            isPaid: isPaid,
                            cost: isPaid ? costCtrl.text.trim() : null,
                            notes: notesCtrl.text.trim().isEmpty
                                ? null
                                : notesCtrl.text.trim(),
                          );
                          if (!dialogContext.mounted) return;
                          if (success) {
                            Navigator.pop(dialogContext); // close schedule form
                            if (panelContext.mounted) {
                              AppDialogs.showSuccessSnack(
                                panelContext,
                                'Blood test scheduled successfully!',
                              );
                              Navigator.pop(panelContext); // close donor panel
                            }
                          } else {
                            setDialogState(() => submitting = false);
                            AppDialogs.showErrorSnack(
                              sbContext,
                              provider.errorMessage ??
                                  'Failed to schedule blood test.',
                            );
                          }
                        },
                  child: submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Schedule'),
                ),
              ],
            );
          },
        );
      },
    );

    hospitalCtrl.dispose();
    addressCtrl.dispose();
    costCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _showDonorDetails(
    BuildContext context,
    UserModel donorUser,
  ) async {
    // Presented as a centered dialog on the web admin (wide viewports) and as a
    // bottom sheet only on true mobile widths — see [AppDialogs.showAdaptivePanel].
    await AppDialogs.showAdaptivePanel(
      context,
      child: Consumer<UserProvider>(
        builder: (context, provider, _) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          // Find latest state of this user in provider to react to changes
          final currentDonor = provider.users.firstWhere(
            (u) => u.uid == donorUser.uid,
            orElse: () => donorUser,
          );

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Info
              Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: AppColors.bloodGroupColor(
                      currentDonor.bloodGroup,
                    ),
                    child: Text(
                      currentDonor.bloodGroup,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                      ),
                    ),
                  ),
                  AppSpacing.gapMd,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          currentDonor.fullName,
                          style: AppTypography.headingSm.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          currentDonor.email,
                          style: AppTypography.bodySm.copyWith(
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
              const Divider(height: AppSpacing.xl),

              // General info fields
              _detailRow('Phone Number', currentDonor.phone),
              _detailRow('Gender', currentDonor.gender.name.toUpperCase()),
              _detailRow(
                'Date of Birth',
                '${currentDonor.dateOfBirth.toLocal().toString().split(' ')[0]} (Age: ${currentDonor.age})',
              ),

              const Divider(height: AppSpacing.xl),

              // Verification Status block
              Text(
                'Verification Actions',
                style: AppTypography.bodyLg.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              AppSpacing.gapSm,

              Row(
                children: [
                  Text('Status: ', style: AppTypography.bodyMd),
                  _statusBadge(currentDonor.verificationStatus),
                ],
              ),
              AppSpacing.gapMd,

              // Blood test result — always tell the admin whether one exists.
              Text('Blood Test Result:', style: AppTypography.label),
              AppSpacing.gapSm,
              if (currentDonor.bloodTestUrl != null &&
                  currentDonor.bloodTestUrl!.isNotEmpty) ...[
                InkWell(
                  onTap: () => _openTestResult(currentDonor.bloodTestUrl!),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    child: buildWebImage(
                      currentDonor.bloodTestUrl!,
                      height: 200,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: Colors.orange),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.orange,
                      ),
                      AppSpacing.gapMd,
                      const Expanded(
                        child: Text(
                          'No blood test result uploaded.\nThis donor has not submitted a test document yet.',
                          style: TextStyle(fontSize: 13, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              AppSpacing.gapLg,

              // Actions depending on verificationStatus
              if (currentDonor.verificationStatus == 'pending') ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () async {
                    final ok = await _approveDonor(context, currentDonor);
                    if (ok && context.mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Approve & Verify Donor'),
                ),
                AppSpacing.gapMd,
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () =>
                      _scheduleTestFlow(context, provider, currentDonor.uid),
                  icon: const Icon(Icons.calendar_month),
                  label: const Text('Schedule Blood Test'),
                ),
              ] else if (currentDonor.verificationStatus == 'scheduled') ...[
                Card(
                  color: isDark
                      ? const Color(0xFF1F2E3D)
                      : const Color(0xFFE8F4FD),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Scheduled for: ${currentDonor.scheduledTestDate != null ? currentDonor.scheduledTestDate!.toLocal().toString().substring(0, 16) : "Date pending"}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                          ),
                        ),
                        if (currentDonor.scheduledTestHospital != null) ...[
                          AppSpacing.gapXs,
                          Text(
                            'Center: ${currentDonor.scheduledTestHospital}',
                            style: AppTypography.bodySm,
                          ),
                        ],
                        if (currentDonor.scheduledTestAddress != null) ...[
                          AppSpacing.gapXs,
                          Text(
                            'Address: ${currentDonor.scheduledTestAddress}',
                            style: AppTypography.bodySm,
                          ),
                        ],
                        if (currentDonor.scheduledTestIsPaid != null) ...[
                          AppSpacing.gapXs,
                          Text(
                            currentDonor.scheduledTestIsPaid!
                                ? 'Cost: ${currentDonor.scheduledTestCost ?? "Paid"}'
                                : 'Cost: Free',
                            style: AppTypography.bodySm.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                        if (currentDonor.scheduledTestNotes != null &&
                            currentDonor.scheduledTestNotes!.isNotEmpty) ...[
                          AppSpacing.gapXs,
                          Text(
                            'Instructions: ${currentDonor.scheduledTestNotes}',
                            style: AppTypography.bodySm,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                AppSpacing.gapMd,
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () async {
                    final ok = await _approveDonor(context, currentDonor);
                    if (ok && context.mounted) Navigator.pop(context);
                  },
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Verify Manually'),
                ),
                AppSpacing.gapMd,
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () =>
                      _scheduleTestFlow(context, provider, currentDonor.uid),
                  icon: const Icon(Icons.calendar_month),
                  label: const Text('Reschedule Blood Test'),
                ),
                AppSpacing.gapMd,
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () async {
                    final confirmed = await AppDialogs.confirm(
                      context,
                      title: 'Cancel Scheduled Test',
                      message:
                          'Are you sure you want to cancel and remove this scheduled blood test?',
                      confirmLabel: 'Cancel Test',
                    );
                    if (confirmed != true) return;
                    if (!context.mounted) return;

                    final ok = await showBrandedLoader<bool>(
                      context,
                      minDuration: const Duration(seconds: 2),
                      task: () =>
                          provider.cancelScheduledTest(currentDonor.uid),
                    );

                    if (ok && context.mounted) {
                      AppDialogs.showSuccessSnack(
                        context,
                        'Scheduled test cancelled and reverted to pending.',
                      );
                      Navigator.pop(context);
                    }
                  },
                  icon: const Icon(
                    Icons.cancel_outlined,
                    color: AppColors.danger,
                  ),
                  label: const Text('Cancel Scheduled Test'),
                ),
              ] else ...[
                Card(
                  color: const Color(0xFFE8F8EE),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle, color: Colors.green),
                        AppSpacing.gapMd,
                        const Expanded(
                          child: Text(
                            'Verified Donor\nThis user is certified, active, and available for emergency matching lists.',
                            style: TextStyle(
                              color: Colors.green,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const Divider(height: AppSpacing.xl),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () async {
                  final confirmed = await AppDialogs.confirm(
                    context,
                    title: 'Delete Donor Account',
                    message:
                        'Are you sure you want to permanently delete this donor account? This will erase their profile and donation records, and cannot be undone.',
                    confirmLabel: 'Delete Permanently',
                    isDestructive: true,
                  );
                  if (confirmed == true && context.mounted) {
                    AppDialogs.showLoadingDialog(
                      context,
                      message: 'Deleting donor account...',
                    );
                    try {
                      await UserService().deleteUser(currentDonor.uid);
                      if (context.mounted) {
                        AppDialogs.hideLoadingDialog(
                          context,
                        ); // 1. Hide loader first
                        Navigator.pop(context); // 2. Close details drawer
                        AppDialogs.showSuccessSnack(
                          context,
                          'Donor account deleted successfully.',
                        );
                        context
                            .read<UserProvider>()
                            .startAllUsersStream(); // Refresh donor list
                      }
                    } catch (e) {
                      if (context.mounted) {
                        AppDialogs.hideLoadingDialog(
                          context,
                        ); // Hide loader on error
                        AppDialogs.showErrorSnack(
                          context,
                          'Deletion failed: $e',
                        );
                      }
                    }
                  }
                },
                icon: const Icon(Icons.delete_forever_outlined),
                label: const Text('Delete Donor Account'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Filter to show only donors
    var donors = userProvider.users
        .where((u) => u.role == UserRole.donor)
        .toList();

    if (_selectedStatusFilter != 'All') {
      donors = donors
          .where((u) => u.verificationStatus == _selectedStatusFilter)
          .toList();
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header & Search Row
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Search Donors',
                      hint: 'Type donor name or email...',
                      controller: _searchController,
                      prefixIcon: const Icon(Icons.search_outlined),
                      onChanged: (val) {
                        context.read<UserProvider>().search(val.trim());
                      },
                    ),
                  ),
                  AppSpacing.gapMd,
                  SizedBox(
                    width: 160,
                    child: AppDropdownField<String>(
                      label: 'Filter Verification',
                      value: _selectedStatusFilter,
                      items: const [
                        DropdownMenuItem(value: 'All', child: Text('All')),
                        DropdownMenuItem(
                          value: 'pending',
                          child: Text('Pending'),
                        ),
                        DropdownMenuItem(
                          value: 'scheduled',
                          child: Text('Scheduled'),
                        ),
                        DropdownMenuItem(
                          value: 'verified',
                          child: Text('Verified'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedStatusFilter = val);
                        }
                      },
                    ),
                  ),
                  AppSpacing.gapMd,
                  IconButton(
                    onPressed: () {
                      _searchController.clear();
                      context.read<UserProvider>().startAllUsersStream();
                    },
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                  ),
                ],
              ),
              AppSpacing.gapLg,

              // List/Table of Donors
              Expanded(
                child: donors.isEmpty
                    ? const EmptyState(
                        icon: Icons.people_outline,
                        title: 'No Donors Found',
                        message:
                            'No blood donors match the current database filters.',
                      )
                    : ListView.separated(
                        itemCount: donors.length,
                        separatorBuilder: (context, index) => AppSpacing.gapMd,
                        itemBuilder: (context, index) {
                          final donorUser = donors[index];
                          return InkWell(
                            onTap: () => _showDonorDetails(context, donorUser),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusLg,
                            ),
                            child: AppCard(
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppColors.bloodGroupColor(
                                      donorUser.bloodGroup,
                                    ),
                                    child: Text(
                                      donorUser.bloodGroup,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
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
                                          donorUser.fullName,
                                          style: AppTypography.bodyLg.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        AppSpacing.gapXs,
                                        Text(
                                          'Email: ${donorUser.email} • Phone: ${donorUser.phone}',
                                          style: AppTypography.bodySm.copyWith(
                                            color: isDark
                                                ? AppColors.darkTextSecondary
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  AppSpacing.gapSm,
                                  if (donorUser.verificationStatus ==
                                      'verified')
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12.0,
                                        vertical: 8.0,
                                      ),
                                      child: Text(
                                        'Verified',
                                        style: AppTypography.label.copyWith(
                                          color: AppColors.success,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    )
                                  else
                                    TextButton(
                                      onPressed: () =>
                                          _approveDonor(context, donorUser),
                                      style: TextButton.styleFrom(
                                        foregroundColor: isDark
                                            ? AppColors.darkPrimary
                                            : AppColors.primary,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12.0,
                                          vertical: 8.0,
                                        ),
                                      ),
                                      child: Text(
                                        'Approve',
                                        style: AppTypography.label.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: isDark
                                              ? AppColors.darkPrimary
                                              : AppColors.primary,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
