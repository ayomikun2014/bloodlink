import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/auth/forgot_password_screen.dart
//
// Forgot password screen. Collects user email address and sends reset link.
// Swaps the interface to a success block upon confirmation.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/validators.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';

/// Password recovery screen.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _emailSent = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit(BuildContext context) async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = context.read<AuthProvider>();
    final success = await authProvider.sendPasswordReset(
      _emailController.text.trim(),
    );

    if (!context.mounted) return;

    if (success) {
      AppDialogs.showSuccessSnack(
        context,
        'Password reset email sent successfully!',
      );
      setState(() {
        _emailSent = true;
      });
    } else {
      AppDialogs.showErrorSnack(
        context,
        authProvider.errorMessage ??
            'Failed to send password reset email. Please try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppScaffold(
      appBar: AppBar(title: const Text('Reset Password')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400.0),
              child: _emailSent
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          Icons.mark_email_read_outlined,
                          color: isDark
                              ? AppColors.darkPrimary
                              : AppColors.primary,
                          size: 72.0,
                        ),
                        AppSpacing.gapMd,
                        Text(
                          'Check your email',
                          style: AppTypography.headingMd,
                          textAlign: TextAlign.center,
                        ),
                        AppSpacing.gapSm,
                        Text(
                          "We've sent a password reset link to ${_emailController.text.trim()}. Please check your inbox.",
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyMd.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                        ),
                        AppSpacing.gapLg,
                        AppButton(
                          label: 'Back to Sign In',
                          onPressed: () {
                            Navigator.of(context).pop();
                          },
                        ),
                      ],
                    )
                  : Form(
                      key: _formKey,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Reset Password',
                            style: AppTypography.headingLg,
                            textAlign: TextAlign.center,
                          ),
                          AppSpacing.gapSm,
                          Text(
                            'Enter your email address below and we will send you a link to reset your password.',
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
                            validator: Validators.email,
                            prefixIcon: const Icon(Icons.email_outlined),
                          ),
                          AppSpacing.gapLg,
                          AppButton(
                            label: 'Send Reset Link',
                            onPressed: () => _submit(context),
                            isLoading: authProvider.isLoading,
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
