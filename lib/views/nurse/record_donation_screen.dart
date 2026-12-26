import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/nurse/record_donation_screen.dart
//
// Form screen to record a blood donation.
// Triggers the 5-way atomic batch write via DonationProvider.
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/validators.dart';
import 'package:bloodlink/models/donation_model.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/donation_provider.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_text_field.dart';

/// Form screen to record a completed blood donation.
class RecordDonationScreen extends StatefulWidget {
  final bool isFullScreen;

  const RecordDonationScreen({super.key, this.isFullScreen = false});

  @override
  State<RecordDonationScreen> createState() => _RecordDonationScreenState();
}

class _RecordDonationScreenState extends State<RecordDonationScreen> {
  final _formKey = GlobalKey<FormState>();

  List<UserModel> _donors = [];
  UserModel? _selectedDonor;
  bool _isLoadingDonors = true;
  bool _isSubmitting = false;
  bool _isReserved = false;

  /// Live subscription so donors registered/approved after this screen was
  /// first built still show up in the search (the shell keeps this screen
  /// alive in an IndexedStack, so a one-shot fetch would go stale).
  StreamSubscription<List<UserModel>>? _donorsSub;

  final _volumeController = TextEditingController(text: '450');
  final _locationController = TextEditingController();
  final _notesController = TextEditingController();
  final _reserveReasonController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _donorsSub = UserService()
        .streamByRole(UserRole.donor)
        .listen(
          (donors) {
            if (!mounted) return;
            setState(() {
              _donors = donors;
              _isLoadingDonors = false;
            });
          },
          onError: (_) {
            if (mounted) setState(() => _isLoadingDonors = false);
          },
        );
  }

  @override
  void dispose() {
    _donorsSub?.cancel();
    _volumeController.dispose();
    _locationController.dispose();
    _notesController.dispose();
    _reserveReasonController.dispose();
    super.dispose();
  }

  Future<void> _submit(BuildContext context) async {
    if (_selectedDonor == null) {
      AppDialogs.showErrorSnack(context, 'Please select a donor.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_isSubmitting) return;

    setState(() => _isSubmitting = true);

    try {
      final staff = context.read<AuthProvider>().currentUser;
      final donationProvider = context.read<DonationProvider>();

      final donation = DonationModel(
        id: '', // DonationService generates the id inside the transaction
        donorId: _selectedDonor!.uid,
        donorName: _selectedDonor!.fullName,
        bloodGroup: _selectedDonor!.bloodGroup,
        volumeMl: int.parse(_volumeController.text),
        donationDate: DateTime.now(),
        location: _locationController.text.trim(),
        verifiedBy: staff.uid,
        status: DonationStatus.completed,
        notes: _notesController.text.trim(),
        createdAt: DateTime.now(),
      );

      final successId = await donationProvider.recordDonation(
        donation: donation,
        storageLocation: _locationController.text.trim(),
        status: _isReserved ? UnitStatus.reserved : UnitStatus.available,
        reserveReason: _isReserved
            ? _reserveReasonController.text.trim()
            : null,
      );

      if (!context.mounted) return;

      if (successId != null) {
        AppDialogs.showSuccessSnack(
          context,
          'Donation recorded and blood unit catalogued.',
        );
        _resetForm();
        if (context.mounted &&
            widget.isFullScreen &&
            Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      } else {
        AppDialogs.showErrorSnack(
          context,
          donationProvider.errorMessage ??
              'Could not record donation. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _resetForm() {
    setState(() {
      _selectedDonor = null;
      _isReserved = false;
    });
    _volumeController.text = '450';
    _locationController.clear();
    _notesController.clear();
    _reserveReasonController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final donationProvider = context.watch<DonationProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: widget.isFullScreen,
        title: const Text('Record Donation'),
      ),
      body: SafeArea(
        child: Center(
          child: _isLoadingDonors
              ? const CircularProgressIndicator()
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 450.0),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Autocomplete Search Box for Donors
                          Autocomplete<UserModel>(
                            displayStringForOption: (user) =>
                                '${user.fullName} (${user.bloodGroup})',
                            optionsBuilder: (textEditingValue) {
                              if (textEditingValue.text.isEmpty) {
                                return const Iterable<UserModel>.empty();
                              }
                              return _donors.where((user) {
                                return user.fullName.toLowerCase().contains(
                                      textEditingValue.text.toLowerCase(),
                                    ) ||
                                    user.email.toLowerCase().contains(
                                      textEditingValue.text.toLowerCase(),
                                    );
                              });
                            },
                            fieldViewBuilder:
                                (
                                  context,
                                  textController,
                                  focusNode,
                                  onFieldSubmitted,
                                ) {
                                  return AppTextField(
                                    label: 'Search Donor (Name/Email)',
                                    hint: 'Type donor name...',
                                    controller: textController,
                                    focusNode: focusNode,
                                    prefixIcon: const Icon(
                                      Icons.search_outlined,
                                    ),
                                    validator: (v) {
                                      if (_selectedDonor == null) {
                                        return 'Donor selection is required';
                                      }
                                      return null;
                                    },
                                  );
                                },
                            onSelected: (user) {
                              setState(() => _selectedDonor = user);
                            },
                          ),
                          AppSpacing.gapLg,

                          // Selected Donor Card
                          if (_selectedDonor != null) ...[
                            AppCard(
                              color: isDark
                                  ? AppColors.darkPrimary.withValues(alpha: 0.1)
                                  : AppColors.primary.withValues(alpha: 0.05),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: AppColors.primary,
                                    child: Text(
                                      _selectedDonor!.bloodGroup,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  AppSpacing.gapMd,
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _selectedDonor!.fullName,
                                          style: AppTypography.bodyLg.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          _selectedDonor!.email,
                                          style: AppTypography.bodySm,
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.clear_rounded,
                                      size: 20.0,
                                    ),
                                    onPressed: () {
                                      setState(() => _selectedDonor = null);
                                    },
                                  ),
                                ],
                              ),
                            ),
                            AppSpacing.gapLg,
                          ],

                          AppTextField(
                            label: 'Collected Volume (mL)',
                            hint: '450',
                            controller: _volumeController,
                            keyboardType: TextInputType.number,
                            validator: (v) {
                              final req = Validators.required(
                                v,
                                'Volume is required',
                              );
                              if (req != null) return req;
                              final vol = int.tryParse(v!);
                              if (vol == null || vol < 200 || vol > 600) {
                                return 'Enter a valid volume between 200 and 600 mL';
                              }
                              return null;
                            },
                            prefixIcon: const Icon(Icons.scale_outlined),
                          ),
                          AppSpacing.gapMd,

                          AppTextField(
                            label: 'Collection Location Site',
                            hint: 'City Central Blood Bank',
                            controller: _locationController,
                            validator: (v) =>
                                Validators.required(v, 'Location is required'),
                            prefixIcon: const Icon(Icons.location_on_outlined),
                          ),
                          AppSpacing.gapMd,

                          AppTextField(
                            label: 'Clinical Notes',
                            hint:
                                'Donor tolerated whole blood collection well.',
                            controller: _notesController,
                            maxLines: 2,
                            prefixIcon: const Icon(Icons.notes_outlined),
                          ),
                          AppSpacing.gapMd,

                          Row(
                            children: [
                              Checkbox(
                                value: _isReserved,
                                activeColor: AppColors.primary,
                                onChanged: (value) {
                                  setState(() {
                                    _isReserved = value ?? false;
                                  });
                                },
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Mark as Reserved',
                                      style: AppTypography.bodyMd.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      'Hold this unit for a specific patient or emergency request.',
                                      style: AppTypography.bodySm.copyWith(
                                        color: isDark
                                            ? AppColors.darkTextSecondary
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (_isReserved) ...[
                            AppSpacing.gapMd,
                            AppTextField(
                              label: 'Reservation Reason',
                              hint:
                                  'e.g. Surgery for Jane Doe, Patient ID #1234',
                              controller: _reserveReasonController,
                              prefixIcon: const Icon(Icons.bookmark_outline),
                              validator: (val) {
                                if (_isReserved &&
                                    (val == null || val.trim().isEmpty)) {
                                  return 'Please enter a reason for reservation.';
                                }
                                return null;
                              },
                            ),
                          ],
                          AppSpacing.gapLg,

                          AppButton(
                            label: 'Record Donation',
                            onPressed: () => _submit(context),
                            isLoading:
                                _isSubmitting || donationProvider.isLoading,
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
