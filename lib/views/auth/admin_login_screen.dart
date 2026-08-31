// ============================================================================
// lib/views/auth/admin_login_screen.dart
//
// Premium web-only admin login screen with split-panel layout.
// Left panel: cycling background images (web_onboarding) with Ken Burns effect.
// Right panel: glassmorphism login card with pre-filled admin credentials.
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/validators.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/branded_loader.dart';
import 'package:bloodlink/core/theme/app_theme.dart';
import 'package:bloodlink/widgets/app_background.dart';

/// Premium admin login screen for the web platform.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen>
    with TickerProviderStateMixin {
  // ── Form ──────────────────────────────────────────────────────────────────
  final _formKey = GlobalKey<FormState>();
  // Deliberately empty. These were pre-filled with the built-in administrator
  // email and password, which shipped working admin credentials to anyone who
  // opened the app.
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  // ── Image carousel ────────────────────────────────────────────────────────
  int _currentImageIndex = 0;
  late final Timer _carouselTimer;
  final List<String> _backgroundImages = [
    'assets/images/web_onboarding.webp',
    'assets/images/web_onboarding2.webp',
  ];

  // ── Animations ────────────────────────────────────────────────────────────
  late final AnimationController _slideController;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  late final AnimationController _pulseController;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseGlow;

  late final AnimationController _kenBurnsController;

  @override
  void initState() {
    super.initState();

    // Login card slide-in animation
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0.3, 0.0), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
        );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _slideController,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
      ),
    );

    // Logo pulse animation
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
    _pulseScale = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _pulseGlow = Tween<double>(begin: 4.0, end: 22.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Ken Burns zoom effect for background images
    _kenBurnsController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat(reverse: true);

    // Image carousel timer — switch image every 6 seconds
    _carouselTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted) {
        setState(() {
          _currentImageIndex =
              (_currentImageIndex + 1) % _backgroundImages.length;
        });
      }
    });

    // Start the slide-in animation
    _slideController.forward();
  }

  @override
  void dispose() {
    _carouselTimer.cancel();
    _slideController.dispose();
    _pulseController.dispose();
    _kenBurnsController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ── Login submit ──────────────────────────────────────────────────────────

  Future<void> _submit() async {
    // See login_screen._submit: the empty-fields fallback that signed the user
    // in as the built-in administrator has been removed.
    if (!_formKey.currentState!.validate()) return;
    if (!mounted) return;

    final authProvider = context.read<AuthProvider>();

    final success = await showBrandedLoader<bool>(
      context,
      task: () => authProvider.login(
        _emailController.text.trim(),
        _passwordController.text,
      ),
    );

    if (!mounted) return;

    if (success) {
      Navigator.of(context).pushReplacementNamed(AppRoutes.authGate);
    } else {
      AppDialogs.showErrorSnack(
        context,
        authProvider.errorMessage ?? 'Login failed. Please try again.',
      );
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  /// Below this width the 55/45 split becomes too cramped for the image
  /// carousel and the login card to both be legible — switch to a single
  /// centered card instead of squeezing both panels.
  static const double _splitLayoutBreakpoint = 800.0;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.light,
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= _splitLayoutBreakpoint;
            if (!isWide) {
              // Narrow viewport: no room for the image carousel — show only
              // the login card, full width, over a branded gradient backdrop.
              return Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.adminAccent, Color(0xFF0D0D1A)],
                  ),
                ),
                child: _buildLoginPanel(transparentBackdrop: true),
              );
            }
            return Row(
              children: [
                // ── LEFT PANEL: Image Carousel ────────────────────────────
                Expanded(flex: 55, child: _buildImagePanel()),
                // ── RIGHT PANEL: Login Form ────────────────────────────────
                Expanded(flex: 45, child: _buildLoginPanel()),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Left panel — background images ────────────────────────────────────────

  Widget _buildImagePanel() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Background image with Ken Burns effect
        AnimatedBuilder(
          animation: _kenBurnsController,
          builder: (context, child) {
            final scale = 1.0 + _kenBurnsController.value * 0.08;
            return Transform.scale(scale: scale, child: child);
          },
          child: AnimatedSwitcher(
            duration: const Duration(seconds: 2),
            child: Image.asset(
              _backgroundImages[_currentImageIndex],
              key: ValueKey<int>(_currentImageIndex),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
            ),
          ),
        ),

        // Dark gradient overlay — stronger on the right to blend with login panel
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Colors.black.withValues(alpha: 0.25),
                Colors.black.withValues(alpha: 0.75),
              ],
            ),
          ),
        ),

        // Bottom gradient for text legibility
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            height: 220,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.85),
                ],
              ),
            ),
          ),
        ),

        // Centered majestic academic project title and student info with shadows
        Positioned.fill(
          left: 48,
          right: 48,
          bottom: 160,
          child: Center(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      'DEVELOPMENT OF AN INTELLIGENT BLOOD BANK '
                      'MANAGEMENT SYSTEM WITH REAL-TIME NOTIFICATION '
                      'AND DONOR TRACKING',
                      textAlign: TextAlign.center,
                      style: AppTypography.displayLg.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 26.0,
                        height: 1.4,
                        letterSpacing: 0.5,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.85),
                            offset: const Offset(0, 4),
                            blurRadius: 18.0,
                          ),
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.6),
                            offset: const Offset(0, 1),
                            blurRadius: 4.0,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Prepared By',
                      textAlign: TextAlign.center,
                      style: AppTypography.label.copyWith(
                        color: AppColors.primary.withValues(alpha: 0.95),
                        fontSize: 11.5,
                        letterSpacing: 2.5,
                        fontWeight: FontWeight.bold,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.75),
                            offset: const Offset(0, 2),
                            blurRadius: 8.0,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'OYEBAMIJI ISLAMIYAH ABIODUN',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyLg.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18.0,
                        letterSpacing: 0.5,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.8),
                            offset: const Offset(0, 2),
                            blurRadius: 8.0,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Sw2024011',
                      textAlign: TextAlign.center,
                      style: AppTypography.caption.copyWith(
                        color: Colors.white70,
                        fontSize: 13.0,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w500,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.8),
                            offset: const Offset(0, 2),
                            blurRadius: 8.0,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Motivational tagline
        Positioned(
          bottom: 52,
          left: 52,
          right: 52,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Every drop counts.',
                  style: AppTypography.displayLg.copyWith(
                    color: Colors.white,
                    fontSize: 38,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Manage your blood bank operations with\nintelligence and precision.',
                  style: AppTypography.bodyLg.copyWith(
                    color: Colors.white70,
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Right panel — login form ──────────────────────────────────────────────

  Widget _buildLoginPanel({bool transparentBackdrop = false}) {
    return AppBackground(
      backgroundColor: transparentBackdrop ? Colors.transparent : null,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SlideTransition(
                position: _slideAnimation,
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 440),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                      vertical: AppSpacing.xxl,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                      border: Border.all(
                        color: AppColors.outline.withValues(alpha: 0.8),
                        width: 1.0,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Logo with pulse glow
                        Center(child: _buildAnimatedLogo()),
                        const SizedBox(height: 32),

                        // Titles
                        Text(
                          'BloodLink Admin',
                          style: AppTypography.displayLg.copyWith(
                            color: AppColors.textPrimary,
                            fontSize: 28,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'CONTROL DASHBOARD',
                          style: AppTypography.label.copyWith(
                            color: AppColors.adminAccent,
                            letterSpacing: 4.0,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 36),

                        // Form
                        _buildGlassCard(),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              // Footer
              Text(
                '© 2026 BloodLink — Intelligent Blood Bank Management',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textSecondary.withValues(alpha: 0.6),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Animated logo with pulse glow ─────────────────────────────────────────

  Widget _buildAnimatedLogo() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        return Transform.scale(
          scale: _pulseScale.value,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.adminAccent.withValues(alpha: 0.35),
                  blurRadius: _pulseGlow.value,
                  spreadRadius: _pulseGlow.value * 0.2,
                ),
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  blurRadius: _pulseGlow.value * 1.5,
                ),
              ],
            ),
            child: child,
          ),
        );
      },
      child: Image.asset('assets/images/logo.png', width: 84, height: 84),
    );
  }

  // ── Glassmorphism card ────────────────────────────────────────────────────

  Widget _buildGlassCard() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Email field
          _buildDarkField(
            label: 'Email Address',
            hint: 'admin@bloodlink.com',
            controller: _emailController,
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: Validators.email,
          ),
          const SizedBox(height: 24),

          // Password field
          _buildDarkField(
            label: 'Password',
            hint: '••••••••',
            controller: _passwordController,
            icon: Icons.lock_outlined,
            obscureText: true,
            validator: (v) => Validators.required(v, 'Password is required'),
          ),
          const SizedBox(height: 36),

          // Sign-in button
          SizedBox(
            height: AppSpacing.buttonHeight,
            child: ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.adminAccent,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.login_rounded, size: 20),
                  const SizedBox(width: 10),
                  Text(
                    'Sign In to Dashboard',
                    style: AppTypography.label.copyWith(
                      color: Colors.white,
                      fontSize: 15,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Login form text field ─────────────────────────────────────────────────
  //
  // This card is ALWAYS a white card by design (see _buildLoginPanel), so its
  // fields must ALWAYS use the high-contrast light-mode palette — never the
  // ambient app theme's brightness. Reading Theme.of(context).brightness here
  // previously caused fields to render near-white-on-white (invisible border,
  // label, and text) whenever the surrounding theme resolved to dark, while
  // the button and headings — which use hardcoded colors — stayed visible.
  // That produced exactly this bug: a blank gap where the form should be.

  Widget _buildDarkField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool obscureText = false,
    String? Function(String?)? validator,
  }) {
    const labelColor = AppColors.textSecondary;
    const textColor = AppColors.textPrimary;
    final hintColor = AppColors.textSecondary.withValues(alpha: 0.55);
    final iconColor = AppColors.textSecondary.withValues(alpha: 0.85);
    const fillColor = Color(0xFFF7F5F5); // slightly darker than the white
    // card so the field box itself is clearly visible, not just its border.
    const borderColor = Color(0xFFD8D4D4); // stronger than AppColors.outline
    // so the box reads clearly against the white card.

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.label.copyWith(color: labelColor, fontSize: 13),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          validator: validator,
          keyboardType: keyboardType,
          obscureText: obscureText && _obscurePassword,
          style: AppTypography.bodyMd.copyWith(color: textColor),
          cursorColor: AppColors.adminAccent,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppTypography.bodyMd.copyWith(color: hintColor),
            prefixIcon: Icon(icon, color: iconColor, size: 20),
            suffixIcon: obscureText
                ? IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: iconColor,
                      size: 20,
                    ),
                    onPressed: () {
                      setState(() => _obscurePassword = !_obscurePassword);
                    },
                  )
                : null,
            filled: true,
            fillColor: fillColor,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              borderSide: const BorderSide(
                color: AppColors.adminAccent,
                width: 1.5,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              borderSide: BorderSide(
                color: AppColors.danger.withValues(alpha: 0.7),
              ),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
            ),
            errorStyle: AppTypography.caption.copyWith(
              color: AppColors.primary,
            ),
          ),
        ),
      ],
    );
  }
}
