import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/donor/donor_profile_screen.dart
//
// Donor profile screen containing contact metrics, tier rewards, settings toggles,
// profile picture capture triggers, and logout confirmation modals.
// ============================================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_theme.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/donor_provider.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/widgets/app_avatar.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';

/// User profile dashboard for blood donors.
class DonorProfileScreen extends StatefulWidget {
  const DonorProfileScreen({super.key});

  @override
  State<DonorProfileScreen> createState() => _DonorProfileScreenState();
}

class _DonorProfileScreenState extends State<DonorProfileScreen> {
  bool _notificationsEnabled = true;

  Future<void> _pickAndUploadImage(BuildContext context) async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (image != null && context.mounted) {
      final authProvider = context.read<AuthProvider>();
      final donorProvider = context.read<DonorProvider>();

      final success = await donorProvider.updateProfilePhoto(
        authProvider.currentUser.uid,
        File(image.path),
      );

      if (!context.mounted) return;

      if (success) {
        AppDialogs.showSuccessSnack(
          context,
          'Profile photo updated successfully!',
        );
        // Refresh the cached UserModel in AuthProvider
        final updatedUser = await UserService().getUser(
          authProvider.currentUser.uid,
        );
        if (updatedUser != null && context.mounted) {
          authProvider.updateCachedUser(updatedUser);
        }
      } else {
        AppDialogs.showErrorSnack(
          context,
          donorProvider.errorMessage ??
              'Photo upload failed. Please try again.',
        );
      }
    }
  }

  Future<void> _logout(BuildContext context) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Log Out',
      message: 'Are you sure you want to log out of your account?',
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
          'Are you sure you want to permanently delete your account? This action is irreversible and will erase all your profile data and donation history.',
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
    final donorProvider = context.watch<DonorProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final donor = donorProvider.donor;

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
                  // Profile Header card
                  AppCard(
                    child: Column(
                      children: [
                        AppAvatar(
                          photoUrl: user.photoUrl,
                          name: user.fullName,
                          size: 96.0,
                          showEditBadge: true,
                          onTap: () => _pickAndUploadImage(context),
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
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (user.verificationStatus == 'pending')
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.orange),
                                ),
                                child: const Text(
                                  'Pending Verification',
                                  style: TextStyle(
                                    color: Colors.orange,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              )
                            else if (user.verificationStatus == 'scheduled')
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blue.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.blue),
                                ),
                                child: const Text(
                                  'Blood Test Scheduled',
                                  style: TextStyle(
                                    color: Colors.blue,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              )
                            else if (user.verificationStatus == 'verified')
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.green),
                                ),
                                child: const Text(
                                  'Verified Donor',
                                  style: TextStyle(
                                    color: Colors.green,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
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
                          onPressed: () {
                            Navigator.of(
                              context,
                            ).pushNamed(AppRoutes.editProfile);
                          },
                          isFullWidth: false,
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapLg,

                  // Profile info sections
                  AppSection(
                    title: 'Medical & Donor Details',
                    child: AppCard(
                      child: Column(
                        children: [
                          _ProfileInfoTile(
                            icon: Icons.person_outline,
                            label: 'Account Type',
                            value: user.role.displayName,
                          ),
                          const Divider(),
                          _ProfileInfoTile(
                            icon: Icons.phone_outlined,
                            label: 'Phone Number',
                            value: user.phone.isNotEmpty
                                ? user.phone
                                : 'Not set',
                          ),
                          const Divider(),
                          _ProfileInfoTile(
                            icon: Icons.water_drop_outlined,
                            label: 'Blood Type',
                            value: user.bloodGroup.isNotEmpty
                                ? user.bloodGroup
                                : 'Not set',
                          ),
                          const Divider(),
                          _ProfileInfoTile(
                            icon: Icons.scale_outlined,
                            label: 'Weight (kg)',
                            value: donor != null
                                ? '${donor.weightKg} kg'
                                : '--',
                          ),
                          const Divider(),
                          _ProfileInfoTile(
                            icon: Icons.location_on_outlined,
                            label: 'Address',
                            value: donor != null && donor.address.isNotEmpty
                                ? donor.address
                                : 'No address set',
                          ),
                        ],
                      ),
                    ),
                  ),
                  AppSpacing.gapLg,

                  // Profile Settings Section
                  AppSection(
                    title: 'App Settings',
                    child: AppCard(
                      child: Column(
                        children: [
                          SwitchListTile(
                            value: _notificationsEnabled,
                            activeThumbColor: isDark
                                ? AppColors.darkPrimary
                                : AppColors.primary,
                            onChanged: (val) {
                              setState(() => _notificationsEnabled = val);
                            },
                            title: const Text('Emergency Push Alerts'),
                            subtitle: Text(
                              'Receive notification warnings when compatible requests arise.',
                              style: AppTypography.bodySm.copyWith(
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.textSecondary,
                              ),
                            ),
                            contentPadding: EdgeInsets.zero,
                          ),
                          const Divider(),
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
                              'Permanently erase your account and donation history.',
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

/// Profile information listing block.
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
            width: 110.0,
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
