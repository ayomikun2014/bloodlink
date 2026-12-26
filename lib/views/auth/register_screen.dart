import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/auth/register_screen.dart
//
// Self-registration view with two entry points, switched by a pill toggle at
// the top of the screen:
//   - Donor: the original 4-step stepper (about, blood profile, verification,
//     location) with GPS geolocation capture.
//   - Hospital Staff: a single-page form gated by an admin-issued access code
//     (see Admin -> Staff -> Access Codes). Replaces the old flow where an
//     admin created every staff account by hand.
// ============================================================================

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/routing/app_routes.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/form_scroll.dart';
import 'package:bloodlink/core/utils/validators.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:bloodlink/widgets/branded_loader.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:bloodlink/services/location_service.dart';
import 'package:bloodlink/widgets/blood_group_selector.dart';
import 'package:image_picker/image_picker.dart';

/// Registration screen with a Donor / Hospital Staff tab toggle.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  /// 0 = Donor, 1 = Hospital Staff.
  int _selectedTab = 0;

  // ── Donor stepper state ──────────────────────────────────────────────────

  int _currentStep = 0;
  final _formKey1 = GlobalKey<FormState>();
  final _formKey2 = GlobalKey<FormState>();
  final _formKey3 = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String? _selectedBloodGroup;
  Gender _selectedGender = Gender.male;
  DateTime? _selectedDateOfBirth;
  final _weightController = TextEditingController();

  final _addressController = TextEditingController();
  bool _consentChecked = false;
  GeoPoint? _detectedLocation;
  bool _isDetectingLocation = false;

  File? _bloodTestFile;
  Uint8List? _bloodTestBytes;
  bool _hasBloodTest = false;

  // ── Staff form state ─────────────────────────────────────────────────────

  final _staffFormKey = GlobalKey<FormState>();
  final _staffNameController = TextEditingController();
  final _staffEmailController = TextEditingController();
  final _staffPhoneController = TextEditingController();
  final _staffPasswordController = TextEditingController();
  final _staffConfirmPasswordController = TextEditingController();
  final _staffHospitalController = TextEditingController();
  final _staffAccessCodeController = TextEditingController();
  final _staffLocationController = TextEditingController();

  String? _staffBloodGroup;
  Gender _staffGender = Gender.male;
  DateTime? _staffDateOfBirth;
  GeoPoint? _staffLocation;
  bool _isDetectingStaffLocation = false;

  // Keys for scrolling to whichever staff field failed validation. Declared in
  // the order the fields appear on screen — scrollToFirstError walks them in
  // that order so the user lands on the topmost problem. See _submitStaff.
  final _staffNameKey = GlobalKey();
  final _staffEmailKey = GlobalKey();
  final _staffPhoneKey = GlobalKey();
  final _staffHospitalKey = GlobalKey();
  final _staffPasswordKey = GlobalKey();
  final _staffConfirmPasswordKey = GlobalKey();
  final _staffBloodGroupKey = GlobalKey();
  final _staffDobKey = GlobalKey();
  final _staffAccessCodeKey = GlobalKey();

  /// Every validated staff field, top to bottom.
  List<GlobalKey> get _staffFieldOrder => [
    _staffNameKey,
    _staffEmailKey,
    _staffPhoneKey,
    _staffHospitalKey,
    _staffPasswordKey,
    _staffConfirmPasswordKey,
    _staffBloodGroupKey,
    _staffDobKey,
    _staffAccessCodeKey,
  ];

  /// Moves the viewport to the first staff field with a problem.
  ///
  /// Blood group and date of birth are plain state, not FormFields, so their
  /// "required" rules are checked here rather than discovered from a
  /// FormFieldState.
  void _scrollToFirstStaffError() {
    scrollToFirstError(
      _staffFieldOrder,
      extraTargets: {
        _staffBloodGroupKey: _staffBloodGroup == null,
        _staffDobKey: _staffDateOfBirth == null,
      },
    );
  }

  late final FocusNode _phoneFocusNode;
  late final FocusNode _staffPhoneFocusNode;

  @override
  void initState() {
    super.initState();
    _phoneFocusNode = FocusNode();
    _staffPhoneFocusNode = FocusNode();

    _phoneFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
    _staffPhoneFocusNode.addListener(() {
      if (mounted) setState(() {});
    });

    // Pre-fill the hospital location with the device's current GPS position —
    // still fully editable before submitting.
    _detectStaffLocation();
  }

  // ── Donor: blood test upload ─────────────────────────────────────────────

  Future<void> _pickBloodTestFile() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      setState(() {
        _bloodTestFile = File(picked.path);
        _bloodTestBytes = bytes;
      });
    }
  }

  // ── Donor: location detection ────────────────────────────────────────────

  Future<void> _detectLocation() async {
    setState(() => _isDetectingLocation = true);
    try {
      final locService = LocationService();
      final position = await locService.getCurrentPosition();
      if (position != null) {
        _detectedLocation = GeoPoint(position.latitude, position.longitude);

        final url = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?format=json&lat=${position.latitude}&lon=${position.longitude}',
        );
        final response = await http.get(
          url,
          headers: {'User-Agent': 'BloodLinkApp/1.0'},
        );

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final displayName = data['display_name'] as String?;
          if (displayName != null) {
            _addressController.text = displayName;
          } else {
            _addressController.text =
                'Lat: ${position.latitude.toStringAsFixed(4)}, Lng: ${position.longitude.toStringAsFixed(4)}';
          }
        } else {
          _addressController.text =
              'Lat: ${position.latitude.toStringAsFixed(4)}, Lng: ${position.longitude.toStringAsFixed(4)}';
        }
        if (mounted) {
          AppDialogs.showSuccessSnack(
            context,
            'Current location detected successfully.',
          );
        }
      } else {
        if (mounted) {
          AppDialogs.showErrorSnack(
            context,
            'Could not retrieve location. Please check that GPS is enabled and permission is granted.',
          );
        }
      }
    } catch (e, stack) {
      debugPrint('RegisterScreen._detectLocation exception: $e\n$stack');
      if (mounted) {
        AppDialogs.showErrorSnack(
          context,
          'An unexpected error occurred while fetching your location. Please type your address manually.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDetectingLocation = false);
      }
    }
  }

  // ── Staff: hospital location detection ───────────────────────────────────

  Future<void> _detectStaffLocation() async {
    setState(() => _isDetectingStaffLocation = true);
    try {
      final locService = LocationService();
      final position = await locService.getCurrentPosition();
      if (position != null) {
        _staffLocation = GeoPoint(position.latitude, position.longitude);

        final url = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?format=json&lat=${position.latitude}&lon=${position.longitude}',
        );
        final response = await http.get(
          url,
          headers: {'User-Agent': 'BloodLinkApp/1.0'},
        );

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final displayName = data['display_name'] as String?;
          _staffLocationController.text =
              displayName ??
              'Lat: ${position.latitude.toStringAsFixed(4)}, Lng: ${position.longitude.toStringAsFixed(4)}';
        } else {
          _staffLocationController.text =
              'Lat: ${position.latitude.toStringAsFixed(4)}, Lng: ${position.longitude.toStringAsFixed(4)}';
        }
      }
    } catch (e, stack) {
      debugPrint('RegisterScreen._detectStaffLocation exception: $e\n$stack');
    } finally {
      if (mounted) {
        setState(() => _isDetectingStaffLocation = false);
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _weightController.dispose();
    _addressController.dispose();
    _staffNameController.dispose();
    _staffEmailController.dispose();
    _staffPhoneController.dispose();
    _staffPasswordController.dispose();
    _staffConfirmPasswordController.dispose();
    _staffHospitalController.dispose();
    _staffAccessCodeController.dispose();
    _staffLocationController.dispose();
    _phoneFocusNode.dispose();
    _staffPhoneFocusNode.dispose();
    super.dispose();
  }

  // ── Donor: stepper navigation ────────────────────────────────────────────

  Future<void> _next() async {
    if (_currentStep == 0) {
      if (!_formKey1.currentState!.validate()) return;

      final authProvider = context.read<AuthProvider>();
      final normalizedPhone = Validators.normalizeNigerianPhone(
        _phoneController.text.trim(),
      );
      final email = _emailController.text.trim();

      // Check if email or phone is already taken using our premium branded loader
      final uniquenessResult = await showBrandedLoader<Map<String, bool>>(
        context,
        minDuration: const Duration(seconds: 1),
        task: () async {
          final phoneTaken = await authProvider.isPhoneRegistered(
            normalizedPhone,
          );
          final emailTaken = await authProvider.isEmailRegistered(email);
          return {'phoneTaken': phoneTaken, 'emailTaken': emailTaken};
        },
      );

      if (uniquenessResult['phoneTaken'] == true) {
        if (mounted) {
          AppDialogs.showErrorSnack(
            context,
            'This phone number is already registered. Please use another or sign in.',
          );
        }
        return;
      }

      if (uniquenessResult['emailTaken'] == true) {
        if (mounted) {
          AppDialogs.showErrorSnack(
            context,
            'This email address is already registered. Please use another or sign in.',
          );
        }
        return;
      }

      setState(() => _currentStep = 1);
    } else if (_currentStep == 1) {
      if (!_formKey2.currentState!.validate()) return;
      if (_selectedBloodGroup == null) {
        AppDialogs.showErrorSnack(context, 'Please select a blood group.');
        return;
      }
      if (_selectedDateOfBirth == null) {
        AppDialogs.showErrorSnack(context, 'Please select your Date of Birth.');
        return;
      }
      setState(() => _currentStep = 2);
    } else if (_currentStep == 2) {
      if (_hasBloodTest && _bloodTestFile == null) {
        AppDialogs.showErrorSnack(
          context,
          'Please select your blood test result photo.',
        );
        return;
      }
      setState(() => _currentStep = 3);
    }
  }

  void _previous() {
    if (_currentStep > 0) {
      setState(() => _currentStep -= 1);
    }
  }

  Future<void> _submit(BuildContext context) async {
    if (!_formKey3.currentState!.validate()) return;
    if (!_consentChecked) {
      AppDialogs.showErrorSnack(
        context,
        'You must consent to data processing to register.',
      );
      return;
    }

    final authProvider = context.read<AuthProvider>();
    final normalizedPhone = Validators.normalizeNigerianPhone(
      _phoneController.text.trim(),
    );
    final success = await showBrandedLoader<bool>(
      context,
      task: () => authProvider.registerDonor(
        fullName: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        phone: normalizedPhone,
        bloodGroup: _selectedBloodGroup!,
        gender: _selectedGender,
        dateOfBirth: _selectedDateOfBirth!,
        weightKg: double.parse(_weightController.text),
        address: _addressController.text.trim(),
        location: _detectedLocation,
        bloodTestFile: _bloodTestFile,
        bloodTestBytes: _bloodTestBytes,
      ),
    );

    if (!context.mounted) return;

    if (success) {
      AppDialogs.showSuccessSnack(
        context,
        'Account created successfully! Welcome to BloodLink.',
      );
      Navigator.of(context).pushReplacementNamed(AppRoutes.authGate);
    } else {
      AppDialogs.showErrorSnack(
        context,
        authProvider.errorMessage ?? 'Registration failed. Please try again.',
      );
    }
  }

  // ── Staff: submit ─────────────────────────────────────────────────────────

  Future<void> _submitStaff(BuildContext context) async {
    // The Register button sits below the fold on this form, so every early
    // return here also scrolls the offending field into view — otherwise the
    // tap looks like it simply did nothing.
    if (!_staffFormKey.currentState!.validate()) {
      _scrollToFirstStaffError();
      return;
    }
    if (_staffBloodGroup == null) {
      AppDialogs.showErrorSnack(context, 'Please select a blood group.');
      _scrollToFirstStaffError();
      return;
    }
    if (_staffDateOfBirth == null) {
      AppDialogs.showErrorSnack(context, 'Please select your Date of Birth.');
      _scrollToFirstStaffError();
      return;
    }

    final authProvider = context.read<AuthProvider>();
    final normalizedPhone = Validators.normalizeNigerianPhone(
      _staffPhoneController.text.trim(),
    );
    final email = _staffEmailController.text.trim();
    final accessCode = _staffAccessCodeController.text.trim();

    // Fail fast on a taken phone/email or a bad code, before creating an Auth
    // account for any of them.
    final precheck = await showBrandedLoader<Map<String, bool>>(
      context,
      minDuration: const Duration(seconds: 1),
      task: () async {
        final phoneTaken = await authProvider.isPhoneRegistered(
          normalizedPhone,
        );
        final emailTaken = await authProvider.isEmailRegistered(email);
        final codeValid = await authProvider.isAccessCodeValid(accessCode);
        return {
          'phoneTaken': phoneTaken,
          'emailTaken': emailTaken,
          'codeValid': codeValid,
        };
      },
    );

    if (precheck['phoneTaken'] == true) {
      if (!context.mounted) return;
      AppDialogs.showErrorSnack(
        context,
        'This phone number is already registered. Please use another or sign in.',
      );
      return;
    }

    if (precheck['emailTaken'] == true) {
      if (!context.mounted) return;
      AppDialogs.showErrorSnack(
        context,
        'This email address is already registered. Please use another or sign in.',
      );
      return;
    }

    if (precheck['codeValid'] != true) {
      if (!context.mounted) return;
      AppDialogs.showErrorSnack(
        context,
        'This access code is invalid or has been revoked. Please check with your hospital administrator.',
      );
      return;
    }

    if (!context.mounted) return;
    final success = await showBrandedLoader<bool>(
      context,
      task: () => authProvider.registerStaff(
        fullName: _staffNameController.text.trim(),
        email: email,
        password: _staffPasswordController.text,
        phone: normalizedPhone,
        bloodGroup: _staffBloodGroup!,
        gender: _staffGender,
        dateOfBirth: _staffDateOfBirth!,
        hospital: _staffHospitalController.text.trim(),
        hospitalLocation: _staffLocation,
        accessCode: accessCode,
      ),
    );

    if (!context.mounted) return;

    if (success) {
      AppDialogs.showSuccessSnack(
        context,
        'Staff account created successfully! Welcome to BloodLink.',
      );
      Navigator.of(context).pushReplacementNamed(AppRoutes.authGate);
    } else {
      AppDialogs.showErrorSnack(
        context,
        authProvider.errorMessage ?? 'Registration failed. Please try again.',
      );
    }
  }

  // ── Tab toggle ────────────────────────────────────────────────────────────

  Widget _buildTabToggle(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xxs),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceVariant : AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
      ),
      child: Row(
        children: [
          Expanded(
            child: _tabButton(
              label: 'Donor',
              icon: Icons.person_outline,
              index: 0,
              isDark: isDark,
            ),
          ),
          Expanded(
            child: _tabButton(
              label: 'Hospital Staff',
              icon: Icons.local_hospital_outlined,
              index: 1,
              isDark: isDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton({
    required String label,
    required IconData icon,
    required int index,
    required bool isDark,
  }) {
    final selected = _selectedTab == index;
    final unselectedColor = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;

    return GestureDetector(
      onTap: () => setState(() => _selectedTab = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: AppSpacing.iconSm,
              color: selected ? AppColors.onPrimary : unselectedColor,
            ),
            AppSpacing.gapXs,
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.bodyMd.copyWith(
                  color: selected ? AppColors.onPrimary : unselectedColor,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppScaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500.0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Column(
                children: [
                  AppSpacing.gapSm,
                  _buildTabToggle(isDark),
                  AppSpacing.gapMd,
                  Expanded(
                    child: _selectedTab == 0
                        ? _buildDonorStepper(authProvider)
                        : _buildStaffForm(authProvider, isDark),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Donor tab ─────────────────────────────────────────────────────────────

  Widget _buildDonorStepper(AuthProvider authProvider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isLast = _currentStep == 3;

    return Column(
      children: [
        _buildStepHeader(isDark),
        AppSpacing.gapLg,
        Expanded(
          child: SingleChildScrollView(
            child: KeyedSubtree(
              key: ValueKey<int>(_currentStep),
              child: _buildStepBody(_currentStep, isDark),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Row(
            children: [
              if (_currentStep > 0) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _previous,
                    child: const Text('Back'),
                  ),
                ),
                AppSpacing.gapMd,
              ],
              Expanded(
                child: AppButton(
                  label: isLast ? 'Create Account' : 'Continue',
                  onPressed: isLast ? () => _submit(context) : _next,
                  isLoading: isLast && authProvider.isLoading,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPhoneInfoBanner(bool isDark) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF143029) : AppColors.primarySurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2EC4B6)
              : AppColors.primary.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: isDark ? const Color(0xFF2EC4B6) : AppColors.primary,
          ),
          AppSpacing.gapSm,
          Expanded(
            child: Text(
              'Please enter a valid phone number to receive instant SMS alerts & welcome notifications.',
              style: AppTypography.caption.copyWith(
                color: isDark ? const Color(0xFF2EC4B6) : AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepHeader(bool isDark) {
    final steps = ['About', 'Blood', 'Verify', 'Location'];
    final activeColor = isDark ? AppColors.darkPrimary : AppColors.primary;
    final inactiveColor = isDark ? AppColors.darkOutline : AppColors.outline;
    final textColor = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: List.generate(steps.length * 2 - 1, (index) {
          if (index.isOdd) {
            final stepIdx = index ~/ 2;
            final isPassed = _currentStep > stepIdx;
            return Expanded(
              child: Container(
                height: 2,
                color: isPassed ? activeColor : inactiveColor,
              ),
            );
          }

          final stepIdx = index ~/ 2;
          final isCompleted = _currentStep > stepIdx;
          final isActive = _currentStep == stepIdx;

          return GestureDetector(
            onTap: isCompleted
                ? () => setState(() => _currentStep = stepIdx)
                : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isActive
                        ? activeColor
                        : (isCompleted
                              ? activeColor.withValues(alpha: 0.15)
                              : (isDark
                                    ? AppColors.darkSurface
                                    : AppColors.surface)),
                    border: Border.all(
                      color: isActive || isCompleted
                          ? activeColor
                          : inactiveColor,
                      width: isActive ? 2 : 1,
                    ),
                  ),
                  child: Center(
                    child: isCompleted
                        ? Icon(Icons.check, size: 16, color: activeColor)
                        : Text(
                            '${stepIdx + 1}',
                            style: AppTypography.label.copyWith(
                              color: isActive
                                  ? Colors.white
                                  : (isDark
                                        ? AppColors.darkTextPrimary
                                        : AppColors.textPrimary),
                              fontWeight: isActive
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              fontSize: 13,
                            ),
                          ),
                  ),
                ),
                AppSpacing.gapXs,
                Text(
                  steps[stepIdx],
                  style: AppTypography.caption.copyWith(
                    color: isActive
                        ? (isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.textPrimary)
                        : textColor,
                    fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStepBody(int step, bool isDark) {
    switch (step) {
      case 0:
        return Form(
          key: _formKey1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Full Name',
                hint: 'John Doe',
                controller: _nameController,
                validator: (v) => Validators.required(v, 'Name is required'),
                prefixIcon: const Icon(Icons.person_outline),
              ),
              AppSpacing.gapMd,
              AppTextField(
                label: 'Email Address',
                hint: 'example@email.com',
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                validator: Validators.email,
                prefixIcon: const Icon(Icons.email_outlined),
              ),
              AppSpacing.gapMd,
              if (_phoneFocusNode.hasFocus) _buildPhoneInfoBanner(isDark),
              AppTextField(
                focusNode: _phoneFocusNode,
                onTap: () => setState(() {}),
                label: 'Phone Number',
                hint: '8031234567',
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                validator: (v) => Validators.phone(v),
                prefixIcon: const Icon(Icons.phone_outlined),
                prefixText: '+234 ',
                maxLength: 11,
              ),
              AppSpacing.gapMd,
              AppTextField(
                label: 'Password',
                hint: '••••••••',
                controller: _passwordController,
                obscureText: true,
                validator: (v) => Validators.password(v),
                prefixIcon: const Icon(Icons.lock_outlined),
              ),
              AppSpacing.gapMd,
              AppTextField(
                label: 'Confirm Password',
                hint: '••••••••',
                controller: _confirmPasswordController,
                obscureText: true,
                validator: (v) {
                  if (v != _passwordController.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                },
                prefixIcon: const Icon(Icons.lock_outline),
              ),
            ],
          ),
        );
      case 1:
        return Form(
          key: _formKey2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BloodGroupSelector(
                selected: _selectedBloodGroup,
                onChanged: (group) {
                  setState(() => _selectedBloodGroup = group);
                },
              ),
              AppSpacing.gapMd,
              AppDropdownField<Gender>(
                label: 'Gender',
                value: _selectedGender,
                items: Gender.values
                    .map(
                      (g) => DropdownMenuItem(
                        value: g,
                        child: Text(g.name.toUpperCase()),
                      ),
                    )
                    .toList(),
                onChanged: (gender) {
                  if (gender != null) {
                    setState(() => _selectedGender = gender);
                  }
                },
              ),
              AppSpacing.gapMd,
              AppDateField(
                label: 'Date of Birth',
                selectedDate: _selectedDateOfBirth,
                lastDate: DateTime.now().subtract(
                  const Duration(days: 365 * 18),
                ),
                onDateSelected: (date) {
                  setState(() => _selectedDateOfBirth = date);
                },
              ),
              AppSpacing.gapMd,
              AppTextField(
                label: 'Weight (kg)',
                hint: '70',
                controller: _weightController,
                keyboardType: TextInputType.number,
                validator: (v) {
                  final req = Validators.required(v, 'Weight is required');
                  if (req != null) return req;
                  final val = double.tryParse(v!);
                  // Reads AppConstants rather than repeating the number.
                  // This said 45 while EligibilityService required 50, so
                  // anyone between 45–49 kg registered "successfully" and was
                  // then permanently ineligible with a contradictory message.
                  if (val == null || val < AppConstants.minDonorWeightKg) {
                    return 'Must weigh at least '
                        '${AppConstants.minDonorWeightKg.toInt()}kg to donate';
                  }
                  return null;
                },
                prefixIcon: const Icon(Icons.scale_outlined),
              ),
            ],
          ),
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Do you have your official blood test result?',
              style: AppTypography.label,
            ),
            AppSpacing.gapSm,
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Yes, upload now'),
                    selected: _hasBloodTest,
                    onSelected: (selected) {
                      setState(() => _hasBloodTest = true);
                    },
                  ),
                ),
                AppSpacing.gapMd,
                Expanded(
                  child: ChoiceChip(
                    label: const Text('No, schedule later'),
                    selected: !_hasBloodTest,
                    onSelected: (selected) {
                      setState(() {
                        _hasBloodTest = false;
                        _bloodTestFile = null;
                      });
                    },
                  ),
                ),
              ],
            ),
            AppSpacing.gapLg,
            if (_hasBloodTest) ...[
              if (_bloodTestFile != null) ...[
                Container(
                  height: 150,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(
                      color: isDark ? AppColors.darkOutline : AppColors.outline,
                    ),
                    image: DecorationImage(
                      image: FileImage(_bloodTestFile!),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                AppSpacing.gapMd,
              ],
              ElevatedButton.icon(
                onPressed: _pickBloodTestFile,
                icon: const Icon(Icons.file_upload),
                label: Text(
                  _bloodTestFile == null
                      ? 'Select Blood Test Photo'
                      : 'Change Selected Photo',
                ),
              ),
            ] else ...[
              Card(
                color: isDark ? AppColors.darkSurface : AppColors.surface,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, color: AppColors.primary),
                      AppSpacing.gapMd,
                      const Expanded(
                        child: Text(
                          'No worries! You can still submit now. An administrator will schedule a blood test for you, or you can upload the result later.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      case 3:
        return Form(
          key: _formKey3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Residential Address',
                hint: '123 Main St, City',
                controller: _addressController,
                validator: (v) => Validators.required(v, 'Address is required'),
                prefixIcon: const Icon(Icons.home_outlined),
                suffixIcon: _isDetectingLocation
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: Padding(
                          padding: EdgeInsets.all(12.0),
                          child: CircularProgressIndicator(strokeWidth: 2.0),
                        ),
                      )
                    : IconButton(
                        icon: const Icon(
                          Icons.my_location,
                          color: AppColors.primary,
                        ),
                        onPressed: _detectLocation,
                      ),
              ),
              AppSpacing.gapLg,
              CheckboxListTile(
                value: _consentChecked,
                onChanged: (val) {
                  setState(() => _consentChecked = val ?? false);
                },
                title: Text(
                  'I consent to letting BloodLink process my blood type and location info for emergency notifications.',
                  style: AppTypography.bodySm.copyWith(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.textSecondary,
                  ),
                ),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                activeColor: isDark ? AppColors.darkPrimary : AppColors.primary,
              ),
            ],
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  // ── Hospital Staff tab ────────────────────────────────────────────────────

  Widget _buildStaffForm(AuthProvider authProvider, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Form(
        key: _staffFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: isDark ? AppColors.darkSurface : AppColors.surface,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      color: AppColors.nurseAccent,
                    ),
                    AppSpacing.gapMd,
                    const Expanded(
                      child: Text(
                        'Your hospital administrator issues access codes to authorised staff. Ask them for yours before you continue.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AppSpacing.gapLg,
            AppTextField(
              key: _staffNameKey,
              label: 'Full Name',
              hint: 'Jane Doe',
              controller: _staffNameController,
              validator: (v) => Validators.required(v, 'Name is required'),
              prefixIcon: const Icon(Icons.person_outline),
            ),
            AppSpacing.gapMd,
            AppTextField(
              key: _staffEmailKey,
              label: 'Email Address',
              hint: 'staff@hospital.com',
              controller: _staffEmailController,
              keyboardType: TextInputType.emailAddress,
              validator: Validators.email,
              prefixIcon: const Icon(Icons.email_outlined),
            ),
            AppSpacing.gapMd,
            if (_staffPhoneFocusNode.hasFocus) _buildPhoneInfoBanner(isDark),
            AppTextField(
              key: _staffPhoneKey,
              focusNode: _staffPhoneFocusNode,
              onTap: () => setState(() {}),
              label: 'Phone Number',
              hint: '8031234567',
              controller: _staffPhoneController,
              keyboardType: TextInputType.phone,
              validator: (v) => Validators.phone(v),
              prefixIcon: const Icon(Icons.phone_outlined),
              prefixText: '+234 ',
              maxLength: 11,
            ),
            AppSpacing.gapMd,
            AppTextField(
              key: _staffHospitalKey,
              label: 'Hospital Name',
              hint: 'St. Jude General Hospital',
              controller: _staffHospitalController,
              validator: (v) =>
                  Validators.required(v, 'Hospital name is required'),
              prefixIcon: const Icon(Icons.local_hospital_outlined),
            ),
            AppSpacing.gapMd,
            AppTextField(
              label: 'Hospital Location',
              hint: 'Detecting current location…',
              controller: _staffLocationController,
              prefixIcon: const Icon(Icons.location_on_outlined),
              suffixIcon: _isDetectingStaffLocation
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: Padding(
                        padding: EdgeInsets.all(12.0),
                        child: CircularProgressIndicator(strokeWidth: 2.0),
                      ),
                    )
                  : IconButton(
                      icon: const Icon(
                        Icons.my_location,
                        color: AppColors.primary,
                      ),
                      onPressed: _detectStaffLocation,
                    ),
            ),
            AppSpacing.gapMd,
            AppTextField(
              key: _staffPasswordKey,
              label: 'Password',
              hint: '••••••••',
              controller: _staffPasswordController,
              obscureText: true,
              validator: (v) => Validators.password(v),
              prefixIcon: const Icon(Icons.lock_outlined),
            ),
            AppSpacing.gapMd,
            AppTextField(
              key: _staffConfirmPasswordKey,
              label: 'Confirm Password',
              hint: '••••••••',
              controller: _staffConfirmPasswordController,
              obscureText: true,
              validator: (v) {
                if (v != _staffPasswordController.text) {
                  return 'Passwords do not match';
                }
                return null;
              },
              prefixIcon: const Icon(Icons.lock_outline),
            ),
            AppSpacing.gapMd,
            AppDropdownField<String>(
              key: _staffBloodGroupKey,
              label: 'Blood Group',
              value: _staffBloodGroup,
              items: const ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']
                  .map((bg) => DropdownMenuItem(value: bg, child: Text(bg)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _staffBloodGroup = val);
              },
            ),
            AppSpacing.gapMd,
            AppDropdownField<Gender>(
              label: 'Gender',
              value: _staffGender,
              items: Gender.values
                  .map(
                    (g) => DropdownMenuItem(
                      value: g,
                      child: Text(g.name.toUpperCase()),
                    ),
                  )
                  .toList(),
              onChanged: (gender) {
                if (gender != null) setState(() => _staffGender = gender);
              },
            ),
            AppSpacing.gapMd,
            AppDateField(
              key: _staffDobKey,
              label: 'Date of Birth',
              selectedDate: _staffDateOfBirth,
              lastDate: DateTime.now().subtract(const Duration(days: 365 * 18)),
              onDateSelected: (date) {
                setState(() => _staffDateOfBirth = date);
              },
            ),
            AppSpacing.gapMd,
            AppTextField(
              key: _staffAccessCodeKey,
              label: 'Access Code',
              hint: 'e.g. AB12K9F3',
              controller: _staffAccessCodeController,
              validator: (v) =>
                  Validators.required(v, 'Access code is required'),
              prefixIcon: const Icon(Icons.vpn_key_outlined),
            ),
            AppSpacing.gapLg,
            AppButton(
              label: 'Register as Staff',
              onPressed: () => _submitStaff(context),
              isLoading: authProvider.isLoading,
            ),
          ],
        ),
      ),
    );
  }
}
