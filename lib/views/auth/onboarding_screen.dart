// ============================================================================
// lib/views/auth/onboarding_screen.dart
//
// Establishes a 3-page introduction walkthrough highlighting features.
// Persists completion status using SharedPreferences.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/widgets/app_background.dart';
import 'package:bloodlink/widgets/app_button.dart';

/// Introductory feature walkthrough screen.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<_OnboardingPageData> _pages = [
    const _OnboardingPageData(
      imagePath: 'assets/images/onboarding_give_blood.png',
      title: 'Give blood. Save a life.',
      subtitle:
          'Your donation can save up to three lives. Join a community of lifesavers today.',
    ),
    const _OnboardingPageData(
      imagePath: 'assets/images/onboarding_cooldown.png',
      title: "We'll only ask when you can.",
      subtitle:
          "We track your 90-day recovery cooldown, ensuring we only alert you when you are fully eligible to donate safely.",
    ),
    const _OnboardingPageData(
      imagePath: 'assets/images/onboarding_emergency.png',
      title: 'Someone nearby may need you.',
      subtitle:
          'Receive real-time notifications when local hospitals face critical shortages matching your blood type.',
    ),
  ];

  Future<void> _completeOnboarding() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboarding_completed', true);
    } catch (_) {}

    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed(AppRoutes.login);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: TextButton(
                  onPressed: _completeOnboarding,
                  child: const Text('Skip'),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  onPageChanged: (index) {
                    setState(() {
                      _currentPage = index;
                    });
                  },
                  itemCount: _pages.length,
                  itemBuilder: (context, index) {
                    final data = _pages[index];
                    return Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Image.asset(
                            data.imagePath,
                            height: 200.0,
                            fit: BoxFit.contain,
                          ),
                          AppSpacing.gapXl,
                          Text(
                            data.title,
                            style: AppTypography.headingLg,
                            textAlign: TextAlign.center,
                          ),
                          AppSpacing.gapMd,
                          Text(
                            data.subtitle,
                            style: AppTypography.bodyLg.copyWith(
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _pages.length,
                  (index) => Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4.0),
                    width: _currentPage == index ? 24.0 : 8.0,
                    height: 8.0,
                    decoration: BoxDecoration(
                      color: _currentPage == index
                          ? (isDark ? AppColors.darkPrimary : AppColors.primary)
                          : (isDark
                                ? AppColors.darkOutline
                                : AppColors.outline),
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                  ),
                ),
              ),
              AppSpacing.gapLg,
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: AppButton(
                  label: _currentPage == _pages.length - 1
                      ? 'Get Started'
                      : 'Next',
                  onPressed: () {
                    if (_currentPage < _pages.length - 1) {
                      _pageController.nextPage(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeIn,
                      );
                    } else {
                      _completeOnboarding();
                    }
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

class _OnboardingPageData {
  final String imagePath;
  final String title;
  final String subtitle;

  const _OnboardingPageData({
    required this.imagePath,
    required this.title,
    required this.subtitle,
  });
}
