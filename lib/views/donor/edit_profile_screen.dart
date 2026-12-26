import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/donor/edit_profile_screen.dart
//
// Form layout allowing donors to update their name, phone, weight, and address.
// Validates updates, triggers profile updates, and refreshes session cache state.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/utils/validators.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/donor_provider.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:bloodlink/services/location_service.dart';
import 'package:bloodlink/core/theme/app_colors.dart';

/// Form screen to update personal details.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _weightController;
  late TextEditingController _addressController;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().currentUser;
    final donor = context.read<DonorProvider>().donor;

    _nameController = TextEditingController(text: user.fullName);

    // Safely strip the '234' country prefix so the user only edits the core 10 digits
    var phoneText = user.phone;
    final cleaned = phoneText.replaceAll(RegExp(r'[\s\-\(\)\+\.]'), '');
    if (cleaned.startsWith('234') && cleaned.length == 13) {
      phoneText = cleaned.substring(3);
    } else if (cleaned.startsWith('0')) {
      phoneText = cleaned.substring(1);
    } else {
      phoneText = cleaned;
    }
    _phoneController = TextEditingController(text: phoneText);

    _weightController = TextEditingController(
      text: donor != null ? donor.weightKg.toStringAsFixed(1) : '',
    );
    _addressController = TextEditingController(text: donor?.address ?? '');
    _detectedLocation = donor?.location;
  }

  GeoPoint? _detectedLocation;
  bool _isDetectingLocation = false;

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
      debugPrint('EditProfileScreen._detectLocation exception: $e\n$stack');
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

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _weightController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _save(BuildContext context) async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    try {
      final authProvider = context.read<AuthProvider>();
      final donorProvider = context.read<DonorProvider>();

      final user = authProvider.currentUser;
      final donor = donorProvider.donor;

      if (donor == null) {
        throw Exception('Donor profile details not loaded.');
      }

      final normalizedPhone = Validators.normalizeNigerianPhone(
        _phoneController.text.trim(),
      );
      final updatedUser = user.copyWith(
        fullName: _nameController.text.trim(),
        phone: normalizedPhone,
      );

      final updatedDonor = donor.copyWith(
        weightKg: double.parse(_weightController.text),
        address: _addressController.text.trim(),
        location: _detectedLocation,
      );

      // 1. Update blood_users document
      await UserService().updateUser(updatedUser);

      // 2. Update blood_donors document and recalculate eligibility
      final success = await donorProvider.updateProfile(
        user: updatedUser,
        updatedDonor: updatedDonor,
      );

      if (!context.mounted) return;

      if (success) {
        // 3. Update AuthProvider cache so name/avatar updates in home immediately
        authProvider.updateCachedUser(updatedUser);
        AppDialogs.showSuccessSnack(
          context,
          'Profile details updated successfully.',
        );
        Navigator.of(context).pop();
      } else {
        AppDialogs.showErrorSnack(
          context,
          donorProvider.errorMessage ?? 'Failed to save profile changes.',
        );
      }
    } catch (e) {
      AppDialogs.showErrorSnack(context, e.toString());
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppTextField(
                      label: 'Full Name',
                      hint: 'John Doe',
                      controller: _nameController,
                      validator: (v) =>
                          Validators.required(v, 'Name is required'),
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                    AppSpacing.gapMd,
                    AppTextField(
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
                      label: 'Weight (kg)',
                      hint: '70.0',
                      controller: _weightController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (v) {
                        final req = Validators.required(
                          v,
                          'Weight is required',
                        );
                        if (req != null) return req;
                        final val = double.tryParse(v!);
                        // See register_screen: this must track
                        // AppConstants.minDonorWeightKg, not a literal, or the
                        // form and EligibilityService disagree.
                        if (val == null ||
                            val < AppConstants.minDonorWeightKg) {
                          return 'Weight must be at least '
                              '${AppConstants.minDonorWeightKg.toInt()} kg';
                        }
                        return null;
                      },
                      prefixIcon: const Icon(Icons.scale_outlined),
                    ),
                    AppSpacing.gapMd,
                    AppTextField(
                      label: 'Residential Address',
                      hint: '123 Main St, City',
                      controller: _addressController,
                      validator: (v) =>
                          Validators.required(v, 'Address is required'),
                      prefixIcon: const Icon(Icons.home_outlined),
                      suffixIcon: _isDetectingLocation
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: Padding(
                                padding: EdgeInsets.all(12.0),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.0,
                                ),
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
                    AppButton(
                      label: 'Save Changes',
                      onPressed: () => _save(context),
                      isLoading: _isSaving,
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
