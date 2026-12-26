// ============================================================================
// lib/views/admin/admin_profile_screen.dart
//
// Profile page for administrators. Enables viewing and editing admin details,
// uploading profile pictures, controlling application settings, and viewing
// real-time system metrics.
//
// Optimized for web viewports with elegant side-by-side panels, while
// remaining fully responsive on mobile devices.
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
import 'package:bloodlink/providers/user_provider.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/widgets/app_avatar.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:bloodlink/core/utils/validators.dart';

/// Screen representing the profile page of the administrator.
class AdminProfileScreen extends StatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  State<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends State<AdminProfileScreen> {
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
            final isDark = Theme.of(context).brightness == Brightness.dark;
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
                          validator: (val) => val == null || val.trim().isEmpty
                              ? 'Enter your name'
                              : null,
                        ),
                        AppSpacing.gapMd,
                        AppTextField(
                          controller: hospitalCtrl,
                          label: 'Hospital / Department Name',
                          prefixIcon: const Icon(Icons.local_hospital_outlined),
                          validator: (val) => val == null || val.trim().isEmpty
                              ? 'Enter hospital name'
                              : null,
                        ),
                        AppSpacing.gapMd,
                        AppTextField(
                          controller: phoneCtrl,
                          label: 'Phone Number',
                          prefixIcon: const Icon(Icons.phone_outlined),
                          keyboardType: TextInputType.phone,
                          prefixText: '+234 ',
                          hint: '8031234567',
                          maxLength: 11,
                          validator: (val) => Validators.phone(val),
                        ),
                        AppSpacing.gapMd,

                        // Gender Selector
                        Text(
                          'Gender',
                          style: AppTypography.label.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                        ),
                        AppSpacing.gapXs,
                        Row(
                          children: Gender.values.map((gender) {
                            return Padding(
                              padding: const EdgeInsets.only(
                                right: AppSpacing.md,
                              ),
                              child: Row(
                                children: [
                                  Radio<Gender>(
                                    value: gender,
                                    groupValue: selectedGender,
                                    activeColor: isDark
                                        ? AppColors.darkPrimary
                                        : AppColors.primary,
                                    onChanged: (val) {
                                      if (val != null) {
                                        setDialogState(
                                          () => selectedGender = val,
                                        );
                                      }
                                    },
                                  ),
                                  Text(gender.displayName),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                        AppSpacing.gapMd,

                        // Date of Birth
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Date of Birth',
                                  style: AppTypography.label.copyWith(
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.textSecondary,
                                  ),
                                ),
                                AppSpacing.gapXs,
                                Text(
                                  selectedDob == null
                                      ? 'Not Selected'
                                      : DateFormat.yMMMMd().format(
                                          selectedDob!,
                                        ),
                                  style: AppTypography.bodyLg.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            TextButton.icon(
                              onPressed: () async {
                                final now = DateTime.now();
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate:
                                      selectedDob ?? DateTime(1990, 1, 1),
                                  firstDate: DateTime(1930),
                                  lastDate: now,
                                );
                                if (picked != null) {
                                  setDialogState(() => selectedDob = picked);
                                }
                              },
                              icon: const Icon(Icons.calendar_month),
                              label: const Text('Pick Date'),
                              style: TextButton.styleFrom(
                                foregroundColor: isDark
                                    ? AppColors.darkPrimary
                                    : AppColors.primary,
                              ),
                            ),
                          ],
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
                    if (!formKey.currentState!.validate()) return;

                    AppDialogs.showLoadingDialog(
                      context,
                      message: 'Updating profile...',
                    );
                    try {
                      final normalizedPhone = Validators.normalizeNigerianPhone(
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
                        AppDialogs.hideLoadingDialog(context); // hide spinner
                        Navigator.of(context).pop(); // close dialog
                        AppDialogs.showSuccessSnack(
                          context,
                          'Profile details updated!',
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        AppDialogs.hideLoadingDialog(context);
                        AppDialogs.showErrorSnack(
                          context,
                          'Failed to update: $e',
                        );
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? AppColors.darkPrimary
                        : AppColors.primary,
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
      message: 'Are you sure you want to log out of the admin panel?',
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

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final themeProvider = context.watch<ThemeProvider>();
    final userProvider = context.watch<UserProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Filter real-time stats from UserProvider
    final totalDonors = userProvider.users
        .where((u) => u.role == UserRole.donor)
        .length;
    final totalStaff = userProvider.users
        .where((u) => u.role == UserRole.staff)
        .length;
    final pendingApprovals = userProvider.users
        .where(
          (u) => u.role == UserRole.donor && u.verificationStatus == 'pending',
        )
        .length;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            final authProvider = context.read<AuthProvider>();
            final userProvider = context.read<UserProvider>();
            await authProvider.refreshUser();
            userProvider.startAllUsersStream();
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWeb = constraints.maxWidth >= 800.0;
              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isWeb ? 1100.0 : 500.0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Web Header block (No double AppBar on mobile)
                        if (isWeb) ...[
                          Row(
                            children: [
                              Text(
                                'Administrator Profile',
                                style: AppTypography.headingSm,
                              ),
                              const Spacer(),
                              IconButton(
                                onPressed: () {
                                  context.read<AuthProvider>().refreshUser();
                                  context
                                      .read<UserProvider>()
                                      .startAllUsersStream();
                                },
                                icon: const Icon(Icons.refresh),
                                tooltip: 'Refresh Data',
                              ),
                            ],
                          ),
                          AppSpacing.gapLg,
                        ],

                        isWeb
                            ? _buildWebLayout(
                                context,
                                user,
                                themeProvider,
                                isDark,
                                totalDonors,
                                totalStaff,
                                pendingApprovals,
                              )
                            : _buildMobileLayout(
                                context,
                                user,
                                themeProvider,
                                isDark,
                                totalDonors,
                                totalStaff,
                                pendingApprovals,
                              ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildWebLayout(
    BuildContext context,
    UserModel user,
    ThemeProvider themeProvider,
    bool isDark,
    int totalDonors,
    int totalStaff,
    int pendingApprovals,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left Panel: Avatar Header & Quick Controls
        Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildProfileCard(context, user, isDark),
              AppSpacing.gapLg,
              _buildSettingsCard(context, themeProvider, isDark),
            ],
          ),
        ),
        AppSpacing.gapLg,
        // Right Panel: Live Stats Grid & Detailed Account Info
        Expanded(
          flex: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildStatsGrid(totalDonors, totalStaff, pendingApprovals),
              AppSpacing.gapLg,
              _buildAccountInfoCard(context, user, isDark),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    UserModel user,
    ThemeProvider themeProvider,
    bool isDark,
    int totalDonors,
    int totalStaff,
    int pendingApprovals,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildProfileCard(context, user, isDark),
        AppSpacing.gapLg,
        _buildStatsGrid(totalDonors, totalStaff, pendingApprovals),
        AppSpacing.gapLg,
        _buildAccountInfoCard(context, user, isDark),
        AppSpacing.gapLg,
        _buildSettingsCard(context, themeProvider, isDark),
      ],
    );
  }

  // ── Profile Main Card widget ──────────────────────────────────────────────
  Widget _buildProfileCard(BuildContext context, UserModel user, bool isDark) {
    return AppCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.red.withValues(alpha: 0.4),
                  width: 1,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield_outlined, color: Colors.red, size: 14),
                  AppSpacing.gapXs,
                  Text(
                    'System Administrator',
                    style: TextStyle(
                      color: Colors.red,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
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
    );
  }

  // ── Account Details Card widget ───────────────────────────────────────────
  Widget _buildAccountInfoCard(
    BuildContext context,
    UserModel user,
    bool isDark,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.badge_outlined, color: AppColors.primary),
              AppSpacing.gapSm,
              Text(
                'Account Information',
                style: AppTypography.bodyLg.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          AppSpacing.gapMd,
          _ProfileInfoTile(
            icon: Icons.admin_panel_settings_outlined,
            label: 'Account Type',
            value: user.role.displayName,
          ),
          const Divider(),
          _ProfileInfoTile(
            icon: Icons.local_hospital_outlined,
            label: 'Hospital Name',
            value: user.hospital != null && user.hospital!.isNotEmpty
                ? user.hospital!
                : 'Not set',
          ),
          const Divider(),
          _ProfileInfoTile(
            icon: Icons.phone_outlined,
            label: 'Phone Number',
            value: user.phone.isNotEmpty ? user.phone : 'Not set',
          ),
          const Divider(),
          _ProfileInfoTile(
            icon: Icons.face_outlined,
            label: 'Gender',
            value: user.gender.displayName,
          ),
          const Divider(),
          _ProfileInfoTile(
            icon: Icons.calendar_today_outlined,
            label: 'Date of Birth',
            value: DateFormat.yMMMMd().format(user.dateOfBirth),
          ),
          const Divider(),
          _ProfileInfoTile(
            icon: Icons.access_time,
            label: 'Account Created',
            value: DateFormat.yMMMMd().format(user.createdAt),
          ),
        ],
      ),
    );
  }

  // ── Metrics Row/Grid widget ────────────────────────────────────────────────
  Widget _buildStatsGrid(int donors, int staff, int pending) {
    return Row(
      children: [
        Expanded(
          child: _buildMetricCard(
            title: 'Registered Donors',
            value: '$donors',
            icon: Icons.favorite_rounded,
            color: Colors.red,
          ),
        ),
        AppSpacing.gapMd,
        Expanded(
          child: _buildMetricCard(
            title: 'Hospital Staff',
            value: '$staff',
            icon: Icons.local_hospital,
            color: Colors.blue,
          ),
        ),
        AppSpacing.gapMd,
        Expanded(
          child: _buildMetricCard(
            title: 'Pending Reviews',
            value: '$pending',
            icon: Icons.hourglass_top_rounded,
            color: Colors.amber,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: color.withValues(alpha: 0.25), width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24.0),
          ),
          AppSpacing.gapMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  style: AppTypography.headingSm.copyWith(
                    fontWeight: FontWeight.bold,
                    color: color,
                    height: 1.1,
                  ),
                ),
                AppSpacing.gapXxs,
                Text(
                  title,
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── App Settings & Logout Card widget ─────────────────────────────────────
  Widget _buildSettingsCard(
    BuildContext context,
    ThemeProvider themeProvider,
    bool isDark,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.settings_outlined, color: AppColors.primary),
              AppSpacing.gapSm,
              Text(
                'Control Center Settings',
                style: AppTypography.bodyLg.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          AppSpacing.gapMd,
          const Divider(),
          SwitchListTile(
            value: themeProvider.isDarkMode,
            activeThumbColor: isDark
                ? AppColors.darkPrimary
                : AppColors.primary,
            activeTrackColor:
                (isDark ? AppColors.darkPrimary : AppColors.primary).withValues(
                  alpha: 0.3,
                ),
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
            leading: const Icon(Icons.logout, color: AppColors.danger),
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
        ],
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
          Icon(icon, color: AppColors.primary, size: 22.0),
          AppSpacing.gapMd,
          SizedBox(
            width: 140.0,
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
