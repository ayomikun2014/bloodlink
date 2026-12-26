// ============================================================================
// lib/views/nurse/add_blood_unit_screen.dart
//
// Adds an anonymous or external blood unit directly to inventory.
// No donor link — no cooldown triggered, no donation record created.
// Use this for walk-in donors, external blood bank transfers, or any unit
// not from a registered BloodLink user.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/services/inventory_service.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/validators.dart';
import 'package:bloodlink/models/blood_unit_model.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_scaffold.dart';
import 'package:bloodlink/widgets/app_text_field.dart';

/// Screen to add an anonymous or external blood unit to inventory.
class AddBloodUnitScreen extends StatefulWidget {
  const AddBloodUnitScreen({super.key});

  @override
  State<AddBloodUnitScreen> createState() => _AddBloodUnitScreenState();
}

class _AddBloodUnitScreenState extends State<AddBloodUnitScreen> {
  final _formKey = GlobalKey<FormState>();
  final _volumeController = TextEditingController(text: '450');
  final _locationController = TextEditingController();
  final _notesController = TextEditingController();
  final _reserveReasonController = TextEditingController();
  final _donorNameController = TextEditingController();

  String _selectedBloodGroup = 'A+';
  bool _isReserved = false;
  bool _isSubmitting = false;

  static const _bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  @override
  void dispose() {
    _volumeController.dispose();
    _locationController.dispose();
    _notesController.dispose();
    _reserveReasonController.dispose();
    _donorNameController.dispose();
    super.dispose();
  }

  Future<void> _submit(BuildContext context) async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      final staff = context.read<AuthProvider>().currentUser;
      final unitId = const Uuid().v4();

      final bloodUnit = BloodUnitModel(
        id: unitId,
        bloodGroup: _selectedBloodGroup,
        volumeMl: int.parse(_volumeController.text.trim()),
        collectionDate: DateTime.now(),
        expiryDate: DateTime.now().add(const Duration(days: 42)),
        donorId: null, // anonymous / external — no registered donor
        donorName: _donorNameController.text.trim().isEmpty
            ? 'Anonymous / External'
            : _donorNameController.text.trim(),
        storageLocation: _locationController.text.trim(),
        status: _isReserved ? UnitStatus.reserved : UnitStatus.available,
        addedBy: staff.uid,
        reserveReason: _isReserved
            ? _reserveReasonController.text.trim()
            : null,
        createdAt: DateTime.now(),
      );

      // Goes through InventoryService so the unit lands in the same table every
      // other inventory screen reads, and so the write is audit-logged.
      //
      // ⚠️  This previously wrote straight to a TOP-LEVEL `blood_units`
      //     collection, while the rest of the app read from the nested
      //     `blood_system/app/blood_units` path — so units added here never
      //     showed up in the fridge. That bug does not survive the migration.
      await InventoryService().addUnit(bloodUnit);

      if (!context.mounted) return;

      AppDialogs.showSuccessSnack(
        context,
        'Blood unit added to inventory successfully.',
      );
      _resetForm();
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    } catch (e) {
      if (context.mounted) {
        AppDialogs.showErrorSnack(context, 'Failed to add blood unit: $e');
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _resetForm() {
    setState(() {
      _selectedBloodGroup = 'A+';
      _isReserved = false;
    });
    _volumeController.text = '450';
    _locationController.clear();
    _notesController.clear();
    _reserveReasonController.clear();
    _donorNameController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppScaffold(
      appBar: AppBar(
        title: const Text('Add Blood Unit'),
        leading: const BackButton(),
      ),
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
                    // Info banner
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.info.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
                        border: Border.all(
                          color: AppColors.info.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: isDark ? AppColors.info : AppColors.info,
                            size: 20,
                          ),
                          AppSpacing.gapSm,
                          Expanded(
                            child: Text(
                              'Use this for walk-in donors, external blood bank transfers, '
                              'or any unit not from a registered BloodLink donor. '
                              'No donor cooldown will be applied.',
                              style: AppTypography.bodySm.copyWith(
                                color: AppColors.info,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapLg,

                    // Blood Group Picker
                    Text(
                      'Blood Group',
                      style: AppTypography.label.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    AppSpacing.gapSm,
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: _bloodGroups.map((bg) {
                        final selected = _selectedBloodGroup == bg;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedBloodGroup = bg),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.primary
                                  : isDark
                                  ? AppColors.darkSurface
                                  : AppColors.surface,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusMd,
                              ),
                              border: Border.all(
                                color: selected
                                    ? AppColors.primary
                                    : isDark
                                    ? AppColors.darkOutline
                                    : AppColors.outline,
                              ),
                            ),
                            child: Text(
                              bg,
                              style: AppTypography.bodyMd.copyWith(
                                color: selected
                                    ? Colors.white
                                    : isDark
                                    ? AppColors.darkTextPrimary
                                    : AppColors.textPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    AppSpacing.gapLg,

                    // Optional donor name
                    AppTextField(
                      label: 'Donor Name (optional)',
                      hint: 'Leave blank for anonymous',
                      controller: _donorNameController,
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                    AppSpacing.gapMd,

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
                      label: 'Storage Location',
                      hint: 'Fridge A – Shelf 2',
                      controller: _locationController,
                      validator: (v) => Validators.required(
                        v,
                        'Storage location is required',
                      ),
                      prefixIcon: const Icon(Icons.location_on_outlined),
                    ),
                    AppSpacing.gapMd,

                    AppTextField(
                      label: 'Notes',
                      hint: 'Any relevant clinical notes...',
                      controller: _notesController,
                      maxLines: 2,
                      prefixIcon: const Icon(Icons.notes_outlined),
                    ),
                    AppSpacing.gapMd,

                    // Reserve toggle
                    Row(
                      children: [
                        Checkbox(
                          value: _isReserved,
                          activeColor: AppColors.primary,
                          onChanged: (v) =>
                              setState(() => _isReserved = v ?? false),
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
                                'Hold this unit for a specific patient or request.',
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
                        hint: 'e.g. Surgery for Jane Doe',
                        controller: _reserveReasonController,
                        prefixIcon: const Icon(Icons.bookmark_outline),
                        validator: (v) {
                          if (_isReserved && (v == null || v.trim().isEmpty)) {
                            return 'Please enter a reason for reservation.';
                          }
                          return null;
                        },
                      ),
                    ],

                    AppSpacing.gapLg,

                    AppButton(
                      label: 'Add to Inventory',
                      onPressed: () => _submit(context),
                      isLoading: _isSubmitting,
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
