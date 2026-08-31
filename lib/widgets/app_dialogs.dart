// ============================================================================
// lib/widgets/app_dialogs.dart
//
// Structured helper classes managing dialogs, overlays, sheets, and alerts.
// Aligned with themed styles for consistent action confirmations.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';

/// Central overlay controller managing dialog alerts, confirmations, and snackbars.
abstract final class AppDialogs {
  // ── Confirmations ─────────────────────────────────────────────────────────

  /// Shows a confirmation dialog.
  ///
  /// [isDestructive] highlights the confirmation action in red.
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    bool isDestructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;

        return AlertDialog(
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
          ),
          title: Text(
            title,
            style: AppTypography.headingSm.copyWith(
              color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
            ),
          ),
          content: Text(
            message,
            style: AppTypography.bodyMd.copyWith(
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: TextButton.styleFrom(
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
              child: Text(
                cancelLabel,
                style: AppTypography.label.copyWith(
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.textSecondary,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: isDestructive
                    ? AppColors.danger
                    : (isDark ? AppColors.darkPrimary : AppColors.primary),
                foregroundColor: isDestructive
                    ? Colors.white
                    : (isDark ? AppColors.textPrimary : Colors.white),
                minimumSize: const Size(100.0, 40.0),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

  // ── Info Alerts ───────────────────────────────────────────────────────────

  /// Shows a basic informational alert dialog.
  static Future<void> info(
    BuildContext context, {
    required String title,
    required String message,
    String okLabel = 'OK',
  }) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;

        return AlertDialog(
          title: Text(
            title,
            style: AppTypography.headingSm.copyWith(
              color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
            ),
          ),
          content: Text(
            message,
            style: AppTypography.bodyMd.copyWith(
              color: isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(okLabel),
            ),
          ],
        );
      },
    );
  }

  // ── Snackbars ─────────────────────────────────────────────────────────────

  /// Displays a floating success message banner at the top of the screen.
  static void showSuccessSnack(BuildContext context, String message) {
    _showPremiumNotification(
      context: context,
      message: message,
      isSuccess: true,
    );
  }

  /// Displays a floating danger error message banner at the top of the screen.
  static void showErrorSnack(BuildContext context, String message) {
    final friendlyMessage = _getFriendlyErrorMessage(message);
    _showPremiumNotification(
      context: context,
      message: friendlyMessage,
      isSuccess: false,
    );
  }

  /// Simplifies complex, raw, or technical errors into empathetic, clear, and
  /// user-friendly explanations.
  static String _getFriendlyErrorMessage(String rawMessage) {
    final lower = rawMessage.toLowerCase();
    
    if (lower.contains('user-not-found') ||
        lower.contains('wrong-password') ||
        lower.contains('invalid-credential') ||
        lower.contains('invalid-email')) {
      return 'Incorrect email or password. Please verify your details and try again.';
    }
    if (lower.contains('email-already-in-use')) {
      return 'An account with this email address already exists. Try logging in instead.';
    }
    if (lower.contains('weak-password')) {
      return 'Password is too weak. Please use at least 6 characters with letters and numbers.';
    }
    if (lower.contains('network') ||
        lower.contains('connection-failed') ||
        lower.contains('socketexception') ||
        lower.contains('timeout')) {
      return 'Connection problem. Please check your internet connection and try again.';
    }
    if (lower.contains('permission-denied')) {
      return 'Access denied. You do not have permission to perform this action.';
    }
    if (lower.contains('too-many-requests')) {
      return 'Too many login attempts. Please wait a few moments and try again.';
    }
    if (lower.contains('user-disabled')) {
      return 'This account has been disabled. Please contact system support.';
    }
    
    // Default safe fallback - stripped of brackets or complex codes
    return rawMessage
        .replaceAll(RegExp(r'\[.*?\]'), '') // strip bracketed error codes
        .trim();
  }

  static void _showPremiumNotification({
    required BuildContext context,
    required String message,
    required bool isSuccess,
  }) {
    final overlayState = Overlay.of(context);
    late OverlayEntry overlayEntry;

    overlayEntry = OverlayEntry(
      builder: (context) {
        return _PremiumOverlayNotificationWidget(
          message: message,
          isSuccess: isSuccess,
          onDismiss: () {
            if (overlayEntry.mounted) {
              overlayEntry.remove();
            }
          },
        );
      },
    );

    overlayState.insert(overlayEntry);
  }

  // ── Adaptive Detail Panels ────────────────────────────────────────────────

  /// Presents [child] in the way that feels native to the current viewport:
  ///
  ///  * On wide layouts (web / desktop / tablet, width >= 600) it opens a
  ///    centered [Dialog] with a close button — the correct pattern for a
  ///    mouse-driven admin panel.
  ///  * On narrow layouts (phones) it falls back to a draggable modal bottom
  ///    sheet with a grab handle.
  ///
  /// This keeps detail/action panels responsive from a single call site,
  /// instead of hard-coding a phone-style bottom sheet on the web admin.
  static Future<T?> showAdaptivePanel<T>(
    BuildContext context, {
    required Widget child,
    double maxWidth = 480.0,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final isWide = size.width >= 600;

    if (isWide) {
      return showDialog<T>(
        context: context,
        builder: (context) {
          return Dialog(
            backgroundColor: isDark ? AppColors.darkBackground : Colors.white,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth,
                maxHeight: size.height * 0.85,
              ),
              child: Stack(
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xl,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    child: child,
                  ),
                  Positioned(
                    top: AppSpacing.xs,
                    right: AppSpacing.xs,
                    child: IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.darkBackground : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 40.0,
                    height: 4.0,
                    margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey[700] : Colors.grey[300],
                      borderRadius: BorderRadius.circular(2.0),
                    ),
                  ),
                ),
                child,
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Bottom Sheets ─────────────────────────────────────────────────────────

  /// Opens a custom bottom modal sheet with rounded corners.
  static Future<T?> showAppBottomSheet<T>(
    BuildContext context, {
    required Widget child,
    String? title,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardTheme.color,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSpacing.gapSm,
              // Drag Handle
              Container(
                width: 40.0,
                height: 4.0,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outline,
                  borderRadius: BorderRadius.circular(2.0),
                ),
              ),
              if (title != null) ...[
                AppSpacing.gapMd,
                Text(title, style: AppTypography.headingMd),
              ],
              AppSpacing.gapMd,
              SafeArea(child: child),
            ],
          ),
        );
      },
    );
  }

  // ── Loading Dialog Overlay ────────────────────────────────────────────────

  /// Displays a modal loading blocker window.
  static void showLoadingDialog(
    BuildContext context, {
    String message = 'Loading...',
  }) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                const CircularProgressIndicator(),
                AppSpacing.gapMd,
                Expanded(child: Text(message, style: AppTypography.bodyMd)),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Hides the current open modal loading blocker.
  static void hideLoadingDialog(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }
}

/// Custom top-floating premium overlay widget supporting slide/fade elastic entry
/// animations and automatic dismiss functionality.
class _PremiumOverlayNotificationWidget extends StatefulWidget {
  final String message;
  final bool isSuccess;
  final VoidCallback onDismiss;

  const _PremiumOverlayNotificationWidget({
    required this.message,
    required this.isSuccess,
    required this.onDismiss,
  });

  @override
  State<_PremiumOverlayNotificationWidget> createState() =>
      _PremiumOverlayNotificationWidgetState();
}

class _PremiumOverlayNotificationWidgetState
    extends State<_PremiumOverlayNotificationWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.0, -1.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
    ));

    _controller.forward();

    // Auto dismiss after 3.8 seconds
    Future.delayed(const Duration(milliseconds: 3800), () {
      if (mounted) {
        _dismiss();
      }
    });
  }

  void _dismiss() {
    if (!mounted) return;
    _controller.reverse().then((_) {
      widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Harmonious premium colors matching BloodLink aesthetics
    final bgColor = widget.isSuccess
        ? (isDark ? const Color(0xFF0F2D1F) : const Color(0xFFE8F5E9))
        : (isDark ? const Color(0xFF331010) : const Color(0xFFFFEBEE));
    final borderColor = widget.isSuccess
        ? (isDark ? const Color(0xFF1B5E20) : const Color(0xFFC8E6C9))
        : (isDark ? const Color(0xFFB71C1C) : const Color(0xFFFFCDD2));
    final iconColor = widget.isSuccess
        ? const Color(0xFF4CAF50)
        : const Color(0xFFF44336);
    final textColor = isDark ? Colors.white : const Color(0xFF263238);

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: SlideTransition(
            position: _slideAnimation,
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 420.0),
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(16.0),
                    border: Border.all(color: borderColor, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 16.0,
                        offset: const Offset(0.0, 8.0),
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 4.0,
                        offset: const Offset(0.0, 2.0),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 14.0,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.isSuccess
                            ? Icons.check_circle_rounded
                            : Icons.error_outline_rounded,
                        color: iconColor,
                        size: 24.0,
                      ),
                      const SizedBox(width: 14.0),
                      Expanded(
                        child: Text(
                          widget.message,
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 14.0,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                            height: 1.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8.0),
                      GestureDetector(
                        onTap: _dismiss,
                        child: Icon(
                          Icons.close_rounded,
                          color: textColor.withValues(alpha: 0.5),
                          size: 18.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
