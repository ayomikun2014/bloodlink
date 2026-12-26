import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/nurse/staff_profile_screen.dart
//
// Profile page for clinical staff (nurses). Enables viewing and editing details,
// uploading profile pictures, and controlling application settings.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'dart:io';

import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_theme.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/widgets/app_avatar.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:bloodlink/core/utils/validators.dart';

class StaffProfileScreen extends StatefulWidget {
  const StaffProfileScreen({super.key});

  @override
  State<StaffProfileScreen> createState() => _StaffProfileScreenState();
}

class _StaffProfileScreenState extends State<StaffProfileScreen> {
  Future<void> _pickAndUploadImage(BuildContext context, String uid) async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (image != null && context.mounted) {
      final authProvider = context.read<AuthProvider>();
      AppDialogs.showLoadingDialog(context, message: 'Uploading photo...');
      try {
        final userService = UserService();
        await userService.updateProfilePhoto(uid, File(image.path));
        final updatedUser = await userService.getUser(uid);
        if (updatedUser != null && context.mounted) {
          authProvider.updateCachedUser(updatedUser);
          AppDialogs.showSuccessSnack(
            context,
            'Profile photo updated successfully!',
          );
        }
      } catch (e) {
        if (context.mounted) {
          AppDialogs.showErrorSnack(context, 'Failed to upload photo: $e');
        }
      } finally {
        if (context.mounted) {
          AppDialogs.hideLoadingDialog(context);
        }
      }
    }
  }

  Future<void> _showEditProfileDialog(BuildContext context) async {
    final authProvider = context.read<AuthProvider>();
    final user = authProvider.currentUser;

    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: user.fullName);
    final hospitalCtrl = TextEditingController(text: user.hospital ?? '');

    // Safely strip the '234' country prefix so only the core 10 digits load for editing
    var phoneText = user.phone;
    final cleanedPhone = phoneText.replaceAll(RegExp(r'[\s\-\(\)\+\.]'), '');
    if (cleanedPhone.startsWith('234') && cleanedPhone.length == 13) {
      phoneText = cleanedPhone.substring(3);
    } else if (cleanedPhone.startsWith('0')) {
      phoneText = cleanedPhone.substring(1);
    } else {
      phoneText = cleanedPhone;
    }
    final phoneCtrl = TextEditingController(text: phoneText);

    Gender selectedGender = user.gender;
    DateTime? selectedDob = user.dateOfBirth;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Profile Details'),
              content: SizedBox(
                width: 400.0,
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
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Please enter your full name.';
                            }
                            return null;
                          },
                        ),
                        AppSpacing.gapMd,
                        AppTextField(
                          controller: hospitalCtrl,
                          label: 'Hospital Name',
                          prefixIcon: const Icon(Icons.local_hospital_outlined),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Please enter your hospital name.';
                            }
                            return null;
                          },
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
                        Text('Gender', style: AppTypography.label),
                        AppSpacing.gapXs,
                        Row(
                          children: [
                            Radio<Gender>(
                              value: Gender.male,
                              groupValue: selectedGender,
                              activeColor: AppColors.primary,
                              onChanged: (val) {
                                if (val != null) {
                                  setDialogState(() => selectedGender = val);
                                }
                              },
                            ),
                            const Text('Male'),
                            AppSpacing.gapMd,
                            Radio<Gender>(
                              value: Gender.female,
                              groupValue: selectedGender,
                              activeColor: AppColors.primary,
                              onChanged: (val) {
                                if (val != null) {
                                  setDialogState(() => selectedGender = val);
                                }
                              },
                            ),
                            const Text('Female'),
                          ],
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
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (formKey.currentState!.validate()) {
                      AppDialogs.showLoadingDialog(
                        context,
                        message: 'Updating profile...',
                      );
                      try {
                        final normalizedPhone =
                            Validators.normalizeNigerianPhone(
                              phoneCtrl.text.trim(),
                            );
                        final updated = user.copyWith(
                          fullName: nameCtrl.text.trim(),
                          hospital: hospitalCtrl.text.trim(),
                          phone: normalizedPhone,
                          gender: selectedGender,
                          dateOfBirth: selectedDob,
                        );
                        await UserService().updateUser(updated);
                        authProvider.updateCachedUser(updated);
                        if (context.mounted) {
                          AppDialogs.hideLoadingDialog(
                            context,
                          ); // 1. Hide loader first
                          Navigator.of(context).pop(); // 2. Close edit dialog
                          AppDialogs.showSuccessSnack(
                            context,
                            'Profile updated successfully!',
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          AppDialogs.hideLoadingDialog(
                            context,
                          ); // Hide loader on error
                          AppDialogs.showErrorSnack(
                            context,
                            'Update failed: $e',
                          );
                        }
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Save'),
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

  Future<void> _logout(BuildContext context) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Log Out',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log Out',
    );

    if (confirmed == true && context.mounted) {
      await context.read<AuthProvider>().logout();
      if (context.mounted) {
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil(AppRoutes.authGate, (route) => false);
      }
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Delete Account Permanently',
      message:
          'Are you sure you want to permanently delete your staff account? This action is irreversible and will erase all your profile data and records.',
      confirmLabel: 'Delete Permanently',
      isDestructive: true,
    );

    if (confirmed == true && context.mounted) {
      AppDialogs.showLoadingDialog(context, message: 'Deleting account...');
      try {
        final uid = context.read<AuthProvider>().currentUser.uid;
        await UserService().deleteUser(uid);

        if (context.mounted) {
          await context.read<AuthProvider>().logout();

          if (context.mounted) {
            AppDialogs.hideLoadingDialog(context); // 1. Hide loader first
            AppDialogs.showSuccessSnack(
              context,
              'Your account has been permanently deleted.',
            );
            Navigator.of(
              context,
            ).pushNamedAndRemoveUntil(AppRoutes.authGate, (route) => false);
          }
        }
      } catch (e) {
        if (context.mounted) {
          AppDialogs.hideLoadingDialog(context); // Hide loader on error
          AppDialogs.showErrorSnack(context, 'Failed to delete account: $e');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final themeProvider = context.watch<ThemeProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('My Profile'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: Column(
                      children: [
                        AppAvatar(
                          photoUrl: user.photoUrl,
                          name: user.fullName,
                          size: 96.0,
                          showEditBadge: true,
                          onTap: () => _pickAndUploadImage(context, user.uid),
                        ),
                        AppSpacing.gapMd,
                        Text(
                          user.fullName,
                          style: AppTypography.headingSm.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        AppSpacing.gapXs,
                        Text(
                          user.role.displayName,
                          style: AppTypography.bodySm.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        AppSpacing.gapSm,
                        Text(
                          user.email,
                          style: AppTypography.bodySm.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        AppSpacing.gapLg,
                        AppButton(
                          label: 'Edit Profile Details',
                          onPressed: () => _showEditProfileDialog(context),
                          isFullWidth: false,
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapLg,

                  AppSection(
                    title: 'Account Information',
                    child: AppCard(
                      child: Column(
                        children: [
                          _ProfileInfoTile(
                            icon: Icons.admin_panel_settings_outlined,
                            label: 'Account Type',
                            value: user.role.displayName,
                          ),
                          const Divider(),
                          _ProfileInfoTile(
                            icon: Icons.local_hospital_outlined,
                            label: 'Hospital Name',
                            value:
                                user.hospital != null &&
                                    user.hospital!.isNotEmpty
                                ? user.hospital!
                                : 'Not set',
                          ),
                          const Divider(),
                          _ProfileInfoTile(
                            icon: Icons.person_outline,
                            label: 'Gender',
                            value: user.gender.displayName,
                          ),
                          const Divider(),
                          _ProfileInfoTile(
                            icon: Icons.calendar_today_outlined,
                            label: 'Date of Birth',
                            value: DateFormat(
                              'yyyy-MM-dd',
                            ).format(user.dateOfBirth),
                          ),
                          const Divider(),
                          _ProfileInfoTile(
                            icon: Icons.phone_outlined,
                            label: 'Phone Number',
                            value: user.phone.isNotEmpty
                                ? user.phone
                                : 'Not set',
                          ),
                        ],
                      ),
                    ),
                  ),
                  AppSpacing.gapLg,

                  AppSection(
                    title: 'App Settings',
                    child: AppCard(
                      child: Column(
                        children: [
                          SwitchListTile(
                            value: themeProvider.isDarkMode,
                            activeThumbColor: isDark
                                ? AppColors.darkPrimary
                                : AppColors.primary,
                            onChanged: (val) {
                              themeProvider.setThemeMode(
                                val ? ThemeMode.dark : ThemeMode.light,
                              );
                            },
                            title: const Text('Dark Color Theme'),
                            subtitle: Text(
                              'Adjust the interface display contrast scheme.',
                              style: AppTypography.bodySm.copyWith(
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.textSecondary,
                              ),
                            ),
                            contentPadding: EdgeInsets.zero,
                          ),
                          const Divider(),
                          ListTile(
                            leading: const Icon(
                              Icons.logout,
                              color: AppColors.danger,
                            ),
                            title: const Text(
                              'Log Out',
                              style: TextStyle(
                                color: AppColors.danger,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              'Sign out of your account on this device.',
                              style: AppTypography.bodySm.copyWith(
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.textSecondary,
                              ),
                            ),
                            contentPadding: EdgeInsets.zero,
                            onTap: () => _logout(context),
                          ),
                          const Divider(),
                          ListTile(
                            leading: const Icon(
                              Icons.delete_forever_outlined,
                              color: AppColors.danger,
                            ),
                            title: const Text(
                              'Delete Account',
                              style: TextStyle(
                                color: AppColors.danger,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              'Permanently erase your staff account and records.',
                              style: AppTypography.bodySm.copyWith(
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.textSecondary,
                              ),
                            ),
                            contentPadding: EdgeInsets.zero,
                            onTap: () => _deleteAccount(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileInfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _ProfileInfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primary, size: 24.0),
          AppSpacing.gapMd,
          SizedBox(
            width: 130.0,
            child: Text(
              label,
              style: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          AppSpacing.gapMd,
          Expanded(
            child: Text(
              value,
              style: AppTypography.bodyMd.copyWith(
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
