// ============================================================================
// lib/views/admin/admin_staff_screen.dart
//
// Single view for administrators:
//   - Active Access Code Banner at the top (single active code with copy and
//     revoke/generate new actions).
//   - Staff Directory below (registry of staff/admin accounts with edit & role actions).
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/providers/access_code_provider.dart';
import 'package:bloodlink/providers/user_provider.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/widgets/app_avatar.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:intl/intl.dart';
import 'package:bloodlink/core/utils/validators.dart';

/// Staff directory + top access code banner for administrators.
class AdminStaffScreen extends StatefulWidget {
  const AdminStaffScreen({super.key});

  @override
  State<AdminStaffScreen> createState() => _AdminStaffScreenState();
}

class _AdminStaffScreenState extends State<AdminStaffScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<UserProvider>().startAllUsersStream();
      context.read<AccessCodeProvider>().startListening();
    });
  }

  // ── Staff directory actions ──────────────────────────────────────────────

  // NOTE: the one-tap "Promote to Admin" / "Demote to Staff" shortcut that used
  // to live here (and its _toggleRole handler) has been removed. Granting
  // full administrator rights should not be a single unlabelled tap sitting
  // next to "Tap to edit record" in a list row. Role changes are still possible
  // for admins, but only from the edit dialog, where the change is explicit and
  // saved deliberately alongside the rest of the record.

  Future<void> _showEditStaffDialog(
    BuildContext context,
    UserModel employee,
  ) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: employee.fullName);
    final hospitalCtrl = TextEditingController(text: employee.hospital ?? '');

    // Safely strip the '234' country prefix so only the core 10 digits load for editing
    var phoneText = employee.phone;
    final cleanedPhone = phoneText.replaceAll(RegExp(r'[\s\-\(\)\+\.]'), '');
    if (cleanedPhone.startsWith('234') && cleanedPhone.length == 13) {
      phoneText = cleanedPhone.substring(3);
    } else if (cleanedPhone.startsWith('0')) {
      phoneText = cleanedPhone.substring(1);
    } else {
      phoneText = cleanedPhone;
    }
    final phoneCtrl = TextEditingController(text: phoneText);

    UserRole selectedRole = employee.role;
    Gender selectedGender = employee.gender;
    DateTime? selectedDob = employee.dateOfBirth;
    bool isActive = employee.isActive;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.badge_outlined, color: AppColors.primary),
                  AppSpacing.gapSm,
                  const Expanded(child: Text('Edit Staff Record')),
                ],
              ),
              content: SizedBox(
                width: 420.0,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppTextField(
                          controller: nameCtrl,
                          label: 'Full Name',
                          prefixIcon: const Icon(Icons.person_outline),
                          validator: (val) => val == null || val.trim().isEmpty
                              ? 'Name is required'
                              : null,
                        ),
                        AppSpacing.gapMd,
                        AppTextField(
                          controller: hospitalCtrl,
                          label: 'Hospital Name',
                          prefixIcon: const Icon(Icons.local_hospital_outlined),
                          validator: (val) => val == null || val.trim().isEmpty
                              ? 'Hospital name is required'
                              : null,
                        ),
                        AppSpacing.gapMd,
                        AppTextField(
                          controller: phoneCtrl,
                          label: 'Phone Number',
                          keyboardType: TextInputType.phone,
                          prefixIcon: const Icon(Icons.phone_outlined),
                          prefixText: '+234 ',
                          hint: '8031234567',
                          maxLength: 11,
                          validator: (val) => Validators.phone(val),
                        ),
                        AppSpacing.gapMd,
                        Text('Role', style: AppTypography.label),
                        AppSpacing.gapXs,
                        DropdownButtonFormField<UserRole>(
                          initialValue: selectedRole,
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 0,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusSm,
                              ),
                            ),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: UserRole.staff,
                              child: Text('Staff'),
                            ),
                            DropdownMenuItem(
                              value: UserRole.admin,
                              child: Text('Administrator'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => selectedRole = val);
                            }
                          },
                        ),
                        AppSpacing.gapMd,
                        Text('Gender', style: AppTypography.label),
                        AppSpacing.gapXs,
                        DropdownButtonFormField<Gender>(
                          initialValue: selectedGender,
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 0,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusSm,
                              ),
                            ),
                          ),
                          items: Gender.values
                              .map(
                                (g) => DropdownMenuItem(
                                  value: g,
                                  child: Text(g.displayName),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => selectedGender = val);
                            }
                          },
                        ),
                        AppSpacing.gapMd,
                        Text('Date of Birth', style: AppTypography.label),
                        AppSpacing.gapXs,
                        OutlinedButton.icon(
                          onPressed: () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: selectedDob ?? DateTime(1990),
                              firstDate: DateTime(1900),
                              lastDate: DateTime.now(),
                            );
                            if (date != null) {
                              setDialogState(() => selectedDob = date);
                            }
                          },
                          icon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 16.0,
                          ),
                          label: Text(
                            selectedDob != null
                                ? DateFormat('yyyy-MM-dd').format(selectedDob!)
                                : 'Select Date',
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48.0),
                            alignment: Alignment.centerLeft,
                          ),
                        ),
                        AppSpacing.gapMd,
                        SwitchListTile(
                          value: isActive,
                          activeThumbColor: isDark
                              ? AppColors.darkPrimary
                              : AppColors.primary,
                          onChanged: (val) {
                            setDialogState(() => isActive = val);
                          },
                          title: const Text('Account Status Active'),
                          contentPadding: EdgeInsets.zero,
                        ),
                        const Divider(),
                        AppSpacing.gapSm,
                        ElevatedButton.icon(
                          onPressed: () async {
                            final confirmed = await AppDialogs.confirm(
                              context,
                              title: 'Delete Staff Account',
                              message:
                                  'Are you sure you want to permanently delete this employee account? This will erase their profile and cannot be undone.',
                              confirmLabel: 'Delete Permanently',
                              isDestructive: true,
                            );
                            if (confirmed == true && context.mounted) {
                              AppDialogs.showLoadingDialog(
                                context,
                                message: 'Deleting staff account...',
                              );
                              try {
                                await UserService().deleteUser(employee.uid);
                                if (context.mounted) {
                                  AppDialogs.hideLoadingDialog(context);
                                  Navigator.pop(context);
                                  AppDialogs.showSuccessSnack(
                                    context,
                                    'Staff account deleted.',
                                  );
                                  context
                                      .read<UserProvider>()
                                      .startAllUsersStream();
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  AppDialogs.hideLoadingDialog(context);
                                  AppDialogs.showErrorSnack(
                                    context,
                                    'Deletion failed: $e',
                                  );
                                }
                              }
                            }
                          },
                          icon: const Icon(Icons.delete_forever_outlined),
                          label: const Text('Delete Staff User'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.danger,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 40.0),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (formKey.currentState?.validate() ?? false) {
                      // Must match every other write path. This screen alone
                      // produced '+234...' while Validators.normalizeNigerianPhone
                      // (used by registration and every other profile editor)
                      // produces '234...'. The two formats are different strings,
                      // so the unique phone index stopped catching duplicates and
                      // isPhoneRegistered() could not find these numbers at all.
                      final phoneInput = phoneCtrl.text.trim();
                      final formattedPhone = phoneInput.isEmpty
                          ? ''
                          : Validators.normalizeNigerianPhone(phoneInput);

                      final updated = employee.copyWith(
                        fullName: nameCtrl.text.trim(),
                        hospital: hospitalCtrl.text.trim(),
                        phone: formattedPhone,
                        role: selectedRole,
                        gender: selectedGender,
                        dateOfBirth: selectedDob,
                        isActive: isActive,
                      );

                      AppDialogs.showLoadingDialog(
                        context,
                        message: 'Saving changes...',
                      );
                      try {
                        // adminUpdateUser, not updateUser: this dialog edits
                        // role and isActive, which updateUser deliberately
                        // strips. The database still verifies the caller is an
                        // admin before allowing those columns through.
                        await UserService().adminUpdateUser(updated);
                        if (context.mounted) {
                          AppDialogs.hideLoadingDialog(context);
                          Navigator.pop(context);
                          AppDialogs.showSuccessSnack(
                            context,
                            'Staff record updated.',
                          );
                          context.read<UserProvider>().startAllUsersStream();
                        }
                      } catch (e) {
                        if (context.mounted) {
                          AppDialogs.hideLoadingDialog(context);
                          AppDialogs.showErrorSnack(context, 'Save failed: $e');
                        }
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? AppColors.darkPrimary
                        : AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Save Changes'),
                ),
              ],
            );
          },
        );
      },
    );

    // The dialog is closed — release its controllers (matches the pattern in
    // admin_donors_screen._showScheduleTestDialog).
    nameCtrl.dispose();
    hospitalCtrl.dispose();
    phoneCtrl.dispose();
  }

  // ── Access code actions ──────────────────────────────────────────────────

  Future<void> _generateNewCode(BuildContext context) async {
    final provider = context.read<AccessCodeProvider>();

    // Automatically revoke any previously active codes so there is strictly 1 active code at a time
    final activeCodes = provider.codes.where((c) => c.isActive).toList();
    for (final oldCode in activeCodes) {
      await provider.revokeCode(oldCode.id);
    }

    final generated = await provider.generateCode(
      label: 'Staff Registration Code',
    );
    if (!context.mounted) return;

    if (generated != null) {
      await showDialog(
        context: context,
        builder: (dialogContext) {
          final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
          return AlertDialog(
            title: const Text('Access Code Generated'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Share this active code with hospital staff so they can self-register from the "Hospital Staff" tab on the registration screen.',
                ),
                AppSpacing.gapMd,
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceVariant
                        : AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(
                      color: isDark
                          ? AppColors.darkPrimary.withValues(alpha: 0.4)
                          : AppColors.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: SelectableText(
                    generated,
                    textAlign: TextAlign.center,
                    style: AppTypography.headingSm.copyWith(
                      color: isDark ? AppColors.darkPrimary : AppColors.primary,
                      letterSpacing: 4.0,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: generated));
                  AppDialogs.showSuccessSnack(
                    dialogContext,
                    'Code copied to clipboard.',
                  );
                },
                child: const Text('Copy Code'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark
                      ? AppColors.darkPrimary
                      : AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Done'),
              ),
            ],
          );
        },
      );
    } else if (provider.errorMessage != null) {
      AppDialogs.showErrorSnack(context, provider.errorMessage!);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final userProvider = context.watch<UserProvider>();
    final codeProvider = context.watch<AccessCodeProvider>();

    final currentAdmin = context.read<AuthProvider>().currentUser;
    final staff = userProvider.users
        .where(
          (u) =>
              (u.role == UserRole.staff || u.role == UserRole.admin) &&
              u.uid != currentAdmin.uid,
        )
        .toList();

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Page Header
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Text(
                'Clinical & Administrative Staff',
                style: AppTypography.headingSm,
              ),
            ),

            // Top Access Code Banner Container
            _buildAccessCodeBanner(context, isDark, codeProvider),

            AppSpacing.gapMd,

            // Section Header for Staff Directory
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Staff Directory (${staff.length})',
                    style: AppTypography.bodyLg.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    onPressed: () =>
                        context.read<UserProvider>().startAllUsersStream(),
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh Staff',
                  ),
                ],
              ),
            ),
            AppSpacing.gapXs,

            // Staff List
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: staff.isEmpty
                    ? const EmptyState(
                        icon: Icons.badge_outlined,
                        title: 'No Available Staff',
                        message:
                            'There are no available staff or administrator accounts catalogued at this time. Share the access code above to let staff register.',
                      )
                    : ListView.separated(
                        itemCount: staff.length,
                        separatorBuilder: (context, index) => AppSpacing.gapMd,
                        itemBuilder: (context, index) {
                          final employee = staff[index];
                          return _buildStaffTile(context, isDark, employee);
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccessCodeBanner(
    BuildContext context,
    bool isDark,
    AccessCodeProvider codeProvider,
  ) {
    final activeCode = codeProvider.codes.where((c) => c.isActive).firstOrNull;
    final subtitleColor = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: AppCard(
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: activeCode != null
                    ? (isDark
                          ? const Color(0xFF143029)
                          : AppColors.primarySurface)
                    : (isDark
                          ? AppColors.darkSurfaceVariant
                          : AppColors.surfaceVariant),
                shape: BoxShape.circle,
              ),
              child: Icon(
                activeCode != null
                    ? Icons.vpn_key_rounded
                    : Icons.key_off_outlined,
                color: activeCode != null
                    ? (isDark ? const Color(0xFF2EC4B6) : AppColors.primary)
                    : subtitleColor,
                size: 20.0,
              ),
            ),
            AppSpacing.gapMd,
            Expanded(
              child: activeCode != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Staff Registration Code: ',
                              style: AppTypography.bodySm.copyWith(
                                color: subtitleColor,
                              ),
                            ),
                            SelectableText(
                              activeCode.code,
                              style: AppTypography.bodyLg.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 2.0,
                                color: isDark
                                    ? AppColors.darkPrimary
                                    : AppColors.primary,
                              ),
                            ),
                            AppSpacing.gapXs,
                            InkWell(
                              onTap: () {
                                Clipboard.setData(
                                  ClipboardData(text: activeCode.code),
                                );
                                AppDialogs.showSuccessSnack(
                                  context,
                                  'Access code copied to clipboard.',
                                );
                              },
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusSm,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.xxs),
                                child: Icon(
                                  Icons.copy_outlined,
                                  size: 16.0,
                                  color: isDark
                                      ? AppColors.darkPrimary
                                      : AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        AppSpacing.gapXxs,
                        Text(
                          '${activeCode.usesCount} staff registered • Created ${DateHelper.timeAgo(activeCode.createdAt)}',
                          style: AppTypography.caption.copyWith(
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'No Active Access Code',
                          style: AppTypography.bodyLg.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Generate a code so hospital staff can self-register.',
                          style: AppTypography.caption.copyWith(
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    ),
            ),
            AppSpacing.gapMd,
            if (activeCode != null) ...[
              OutlinedButton.icon(
                onPressed: () async {
                  final confirmed = await AppDialogs.confirm(
                    context,
                    title: 'Revoke & Generate New Code',
                    message:
                        'Revoking "${activeCode.code}" will prevent new registrations with it. A new access code will be generated.',
                    confirmLabel: 'Revoke & Generate New',
                    isDestructive: true,
                  );
                  if (confirmed == true && context.mounted) {
                    await _generateNewCode(context);
                  }
                },
                icon: const Icon(Icons.refresh_rounded, size: 16.0),
                label: const Text('Revoke & Generate New'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                  minimumSize: const Size(0, 40),
                ),
              ),
            ] else ...[
              ElevatedButton.icon(
                onPressed: () => _generateNewCode(context),
                icon: const Icon(Icons.add, size: 18.0),
                label: const Text('Generate Code'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark
                      ? AppColors.darkPrimary
                      : AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStaffTile(
    BuildContext context,
    bool isDark,
    UserModel employee,
  ) {
    return AppCard(
      onTap: () => _showEditStaffDialog(context, employee),
      child: Row(
        children: [
          AppAvatar(
            photoUrl: employee.photoUrl,
            name: employee.fullName,
            size: 48.0,
          ),
          AppSpacing.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  employee.hospital ?? 'No Hospital Set',
                  style: AppTypography.bodyLg.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Staff Name: ${employee.fullName}',
                  style: AppTypography.bodySm.copyWith(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                ),
                Text(
                  'Email: ${employee.email} • Role: ${employee.role.displayName}',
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
          Text(
            'Tap to edit record',
            style: AppTypography.caption.copyWith(
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
