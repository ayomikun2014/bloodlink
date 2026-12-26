import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/auth/login_screen.dart
//
// Sign-in layout. Handles email/password validation, connects to AuthProvider,
// and routes the navigation flow to the target shell based on user role.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/validators.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:bloodlink/widgets/branded_loader.dart';

/// User sign-in screen.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit(BuildContext context) async {
    // ⚠️  This used to substitute the built-in admin credentials whenever BOTH
    //     fields were left empty — i.e. anyone who opened the app and tapped
    //     "Sign In" on a blank form was logged in as the system administrator.
    //     A convenience shortcut during development; an unauthenticated admin
    //     login in production. Blank input is now simply invalid input.
    if (!_formKey.currentState!.validate()) return;

    final authProvider = context.read<AuthProvider>();
    final success = await showBrandedLoader<bool>(
      context,
      task: () => authProvider.login(
        _emailController.text.trim(),
        _passwordController.text,
      ),
    );

    if (!context.mounted) return;

    if (success) {
      AppDialogs.showSuccessSnack(
        context,
        'Signed in successfully! Welcome back.',
      );
      // Direct navigation to AuthGate which routes user based on role
      Navigator.of(context).pushReplacementNamed(AppRoutes.authGate);
    } else {
      AppDialogs.showErrorSnack(
        context,
        authProvider.errorMessage ?? 'Login failed. Please try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppScaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400.0),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.water_drop_rounded,
                          color: AppColors.primary,
                          size: 64.0,
                        ),
                        AppSpacing.gapSm,
                        Text(
                          'Welcome back',
                          style: AppTypography.headingLg,
                          textAlign: TextAlign.center,
                        ),
                        Text(
                          'Sign in to continue to BloodLink',
                          style: AppTypography.bodyMd.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        AppSpacing.gapXl,
                        AppTextField(
                          label: 'Email Address',
                          hint: 'example@email.com',
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          validator: Validators.email,
                          prefixIcon: const Icon(Icons.email_outlined),
                        ),
                        AppSpacing.gapMd,
                        AppTextField(
                          label: 'Password',
                          hint: '••••••••',
                          controller: _passwordController,
                          obscureText: true,
                          textInputAction: TextInputAction.done,
                          validator: (value) => Validators.required(
                            value,
                            'Password is required',
                          ),
                          prefixIcon: const Icon(Icons.lock_outlined),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              Navigator.of(
                                context,
                              ).pushNamed(AppRoutes.forgotPassword);
                            },
                            child: const Text('Forgot password?'),
                          ),
                        ),
                        AppSpacing.gapMd,
                        AppButton(
                          label: 'Sign In',
                          onPressed: () => _submit(context),
                          // We use showBrandedLoader overlay instead of button loader
                          isLoading: false,
                        ),
                        AppSpacing.gapLg,
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              "New here? ",
                              style: AppTypography.bodySm.copyWith(
                                color: isDark
                                    ? AppColors.darkTextSecondary
                                    : AppColors.textSecondary,
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                Navigator.of(
                                  context,
                                ).pushNamed(AppRoutes.register);
                              },
                              child: Text(
                                'Create a donor account',
                                style: AppTypography.bodySm.copyWith(
                                  color: isDark
                                      ? AppColors.darkPrimary
                                      : AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
