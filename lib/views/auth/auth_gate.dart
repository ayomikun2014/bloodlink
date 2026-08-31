// ============================================================================
// lib/views/auth/auth_gate.dart
//
// Evaluates authentication states, user role profiles, and active flags.
// Routes the user to the correct workspace shells or deactivation splash blocks.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/views/donor/donor_shell.dart';
import 'package:bloodlink/views/nurse/nurse_shell.dart';
import 'package:bloodlink/views/admin/admin_shell.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_loader.dart';

/// Central role router gate.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    // 1. Loading state validation
    if (authProvider.isLoading) {
      return const Scaffold(
        body: AppLoader(),
      );
    }

    // 2. Unauthenticated check — redirect to login immediately
    if (!authProvider.isLoggedIn) {
      // Schedule the navigation on the next frame so we don't navigate
      // during a build call, which would throw a setState-during-build error.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (authProvider.isLoggedIn) return; // user may have signed in by now
        if (kIsWeb) {
          Navigator.of(context).pushReplacementNamed(AppRoutes.adminLogin);
        } else {
          Navigator.of(context).pushReplacementNamed(AppRoutes.login);
        }
      });
      // Return a blank loading screen while the redirect is scheduled
      return const Scaffold(
        body: AppLoader(),
      );
    }

    final user = authProvider.currentUser;

    // 3. User Document Integrity Validation
    if (user.isEmpty) {
      return const Scaffold(
        body: AppLoader(),
      );
    }

    // 4. Deactivation Check
    if (!user.isActive) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.block_flipped,
                    color: AppColors.danger,
                    size: 64.0,
                  ),
                  AppSpacing.gapMd,
                  Text(
                    'Account Deactivated',
                    style: AppTypography.headingMd,
                  ),
                  AppSpacing.gapSm,
                  Text(
                    'Your account has been deactivated. Please contact support for assistance.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMd,
                  ),
                  AppSpacing.gapLg,
                  AppButton(
                    label: 'Log Out',
                    onPressed: () async {
                      await authProvider.logout();
                    },
                    isFullWidth: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // 5. Role Routing logic
    // We display mock success markers for each shell tree here.
    // In later prompts, we will return the actual shells.
    switch (user.role) {
      case UserRole.donor:
        return const DonorShell();
      case UserRole.staff:
        return const NurseShell();
      case UserRole.admin:
        return const AdminShell();
    }
  }
}
