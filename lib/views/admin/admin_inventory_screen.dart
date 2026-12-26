// ============================================================================
// lib/views/admin/admin_inventory_screen.dart
//
// Fridge stock levels grid registry for system administrators.
// Houses sweeps, discards, and status updates actions.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/providers/inventory_provider.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/empty_state.dart';
import 'package:bloodlink/widgets/status_chip.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/models/donation_model.dart';
import 'package:bloodlink/models/blood_unit_model.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/services/donation_service.dart';
import 'package:bloodlink/services/eligibility_service.dart';
import 'package:bloodlink/providers/user_provider.dart';
import 'package:bloodlink/widgets/app_avatar.dart';

/// Admin table display for blood inventory.
class AdminInventoryScreen extends StatefulWidget {
  const AdminInventoryScreen({super.key});

  @override
  State<AdminInventoryScreen> createState() => _AdminInventoryScreenState();
}

class _AdminInventoryScreenState extends State<AdminInventoryScreen> {
  String? _filterGroup;
  UnitStatus? _filterStatus = UnitStatus.available;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  UserModel? _selectedStaff;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<UserProvider>().startAllUsersStream();
      _refreshListening();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshListening() {
    context.read<InventoryProvider>().startListening(
      filterStatus: _filterStatus,
      bloodGroup: _filterGroup,
    );
  }

  Future<void> _discard(
    BuildContext context,
    String unitId, {
    bool isExpired = false,
  }) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: isExpired ? 'Remove Expired Blood Unit' : 'Discard Blood Unit',
      message: isExpired
          ? 'Are you sure you want to remove this expired blood unit from the fridge? It will be marked as discarded.'
          : 'Are you sure you want to mark this blood unit as discarded? This action cannot be undone.',
      confirmLabel: isExpired ? 'Remove' : 'Discard',
      isDestructive: true,
    );

    if (confirmed == true && context.mounted) {
      final success = await context.read<InventoryProvider>().updateUnitStatus(
        unitId,
        UnitStatus.discarded,
      );
      if (context.mounted) {
        if (success) {
          AppDialogs.showSuccessSnack(
            context,
            isExpired
                ? 'Expired unit removed from fridge.'
                : 'Blood unit marked as discarded.',
          );
          _refreshListening();
        } else {
          final error = context.read<InventoryProvider>().errorMessage;
          AppDialogs.showErrorSnack(context, error ?? 'Action failed.');
        }
      }
    }
  }

  Future<void> _markAsUsed(BuildContext context, String unitId) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Mark Blood Unit as Used',
      message:
          'Are you sure you want to mark this blood unit as used (transfused)? This action cannot be undone.',
      confirmLabel: 'Mark Used',
    );

    if (confirmed == true && context.mounted) {
      final success = await context.read<InventoryProvider>().updateUnitStatus(
        unitId,
        UnitStatus.used,
      );
      if (context.mounted) {
        if (success) {
          AppDialogs.showSuccessSnack(context, 'Blood unit marked as used.');
          _refreshListening();
        } else {
          final error = context.read<InventoryProvider>().errorMessage;
          AppDialogs.showErrorSnack(context, error ?? 'Action failed.');
        }
      }
    }
  }

  Future<void> _makeAvailable(BuildContext context, String unitId) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Make Blood Unit Available',
      message:
          'Are you sure you want to release this blood unit and make it available for general use?',
      confirmLabel: 'Release',
    );

    if (confirmed == true && context.mounted) {
      final success = await context.read<InventoryProvider>().updateUnitStatus(
        unitId,
        UnitStatus.available,
      );
      if (context.mounted) {
        if (success) {
          AppDialogs.showSuccessSnack(context, 'Blood unit is now available.');
          _refreshListening();
        } else {
          final error = context.read<InventoryProvider>().errorMessage;
          AppDialogs.showErrorSnack(context, error ?? 'Action failed.');
        }
      }
    }
  }

  Future<void> _runMaintenance(BuildContext context) async {
    final count = await context.read<InventoryProvider>().markExpiredUnits();
    if (context.mounted) {
      AppDialogs.showSuccessSnack(
        context,
        count > 0
            ? 'Maintenance completed. $count expired units updated.'
            : 'Maintenance completed. No newly expired units found.',
      );
      _refreshListening();
    }
  }

  Future<void> _showUnitDetails(
    BuildContext context,
    BloodUnitModel unit,
  ) async {
    // Show a loading dialog while we fetch donor and donation details
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    UserModel? donor;
    DonationModel? donation;

    try {
      if (unit.donorId != null && unit.donorId!.isNotEmpty) {
        donor = await UserService().getUser(unit.donorId!);
      }
      if (unit.donationId != null) {
        donation = await DonationService(
          EligibilityService(),
        ).getDonation(unit.donationId!);
      }
    } catch (_) {}

    if (context.mounted) {
      Navigator.of(context).pop(); // Close the loading dialog
    }

    if (!context.mounted) return;

    // Show the actual details dialog
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Row(
            children: [
              Container(
                width: 36.0,
                height: 36.0,
                decoration: BoxDecoration(
                  color: AppColors.bloodGroupColor(unit.bloodGroup),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    unit.bloodGroup,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14.0,
                    ),
                  ),
                ),
              ),
              AppSpacing.gapMd,
              const Expanded(child: Text('Blood Unit Details')),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _detailItem('Bag ID', unit.id.toUpperCase()),
                _detailItem('Volume', '${unit.volumeMl} mL'),
                _detailItem('Status', unit.status.displayName),
                _detailItem(
                  'Collection Date',
                  DateHelper.formatDate(unit.collectionDate),
                ),
                _detailItem(
                  'Expiry Date',
                  DateHelper.formatDate(unit.expiryDate),
                ),
                _detailItem('Location Shelf', unit.storageLocation),
                if (unit.status == UnitStatus.reserved &&
                    unit.reserveReason != null) ...[
                  _detailItem('Reservation Reason', unit.reserveReason!),
                ],
                const Divider(),
                const SizedBox(height: 8),
                Text(
                  'Donor Details',
                  style: AppTypography.label.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                _detailItem('Name', donor?.fullName ?? 'Unknown Donor'),
                _detailItem('Email', donor?.email ?? 'Unknown Email'),
                _detailItem('Phone', donor?.phone ?? 'Unknown Phone'),
                const Divider(),
                const SizedBox(height: 8),
                Text(
                  'Donation Notes',
                  style: AppTypography.label.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  donation?.notes == null || donation!.notes!.isEmpty
                      ? 'No clinical notes recorded.'
                      : donation.notes!,
                  style: AppTypography.bodyMd,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _detailItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: RichText(
        text: TextSpan(
          style: AppTypography.bodyMd.copyWith(
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkTextPrimary
                : AppColors.textPrimary,
          ),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inventoryProvider = context.watch<InventoryProvider>();
    final userProvider = context.watch<UserProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_selectedStaff == null) {
      final employees = userProvider.users
          .where((u) => u.role == UserRole.staff)
          .toList();

      return Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Inventory Registry by Creator',
                      style: AppTypography.headingSm,
                    ),
                    IconButton(
                      onPressed: () {
                        context.read<UserProvider>().startAllUsersStream();
                        _refreshListening();
                      },
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Refresh',
                    ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: employees.isEmpty
                    ? const EmptyState(
                        icon: Icons.people_outline,
                        title: 'No Staff Found',
                        message:
                            'Register staff members to track inventory actions.',
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 260.0,
                              mainAxisSpacing: AppSpacing.md,
                              crossAxisSpacing: AppSpacing.md,
                              childAspectRatio: 1.1,
                            ),
                        itemCount: employees.length,
                        itemBuilder: (context, index) {
                          final emp = employees[index];
                          final count = inventoryProvider.units
                              .where((u) => u.addedBy == emp.uid)
                              .length;

                          return AppCard(
                            onTap: () {
                              setState(() {
                                _selectedStaff = emp;
                              });
                            },
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AppAvatar(
                                  photoUrl: emp.photoUrl,
                                  name: emp.fullName,
                                  size: 48.0,
                                ),
                                AppSpacing.gapSm,
                                Text(
                                  emp.hospital ?? 'No Hospital Set',
                                  style: AppTypography.bodyMd.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'Staff: ${emp.fullName}',
                                  style: AppTypography.caption.copyWith(
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.textSecondary,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                AppSpacing.gapSm,
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        (isDark
                                                ? AppColors.darkPrimary
                                                : AppColors.primary)
                                            .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '$count Units Added',
                                    style: TextStyle(
                                      color: isDark
                                          ? AppColors.darkPrimary
                                          : AppColors.primary,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    }

    final filteredUnits = inventoryProvider.units.where((unit) {
      if (unit.addedBy != _selectedStaff!.uid) return false;
      if (_searchQuery.isNotEmpty &&
          !unit.id.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.lg,
                0,
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => setState(() => _selectedStaff = null),
                  ),
                  AppSpacing.gapSm,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Inventory by ${_selectedStaff!.hospital ?? _selectedStaff!.fullName}',
                          style: AppTypography.headingSm,
                        ),
                        Text(
                          'Staff: ${_selectedStaff!.fullName} • ${_selectedStaff!.email}',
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
            ),
            const Divider(),
            // Search & Filters section
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    label: 'Search Inventory',
                    hint: 'Enter Bag ID...',
                    controller: _searchController,
                    prefixIcon: const Icon(Icons.search_outlined),
                    onChanged: (val) {
                      setState(() {
                        _searchQuery = val.trim();
                      });
                    },
                  ),
                  AppSpacing.gapMd,
                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              DropdownButton<String?>(
                                value: _filterGroup,
                                underline: const SizedBox(),
                                icon: const Icon(
                                  Icons.arrow_drop_down,
                                  size: 20,
                                ),
                                style: AppTypography.bodySm.copyWith(
                                  color: isDark
                                      ? AppColors.darkTextPrimary
                                      : AppColors.textPrimary,
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: null,
                                    child: Text('All Blood Groups'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'A+',
                                    child: Text('A+'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'A-',
                                    child: Text('A-'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'B+',
                                    child: Text('B+'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'B-',
                                    child: Text('B-'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'O+',
                                    child: Text('O+'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'O-',
                                    child: Text('O-'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'AB+',
                                    child: Text('AB+'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'AB-',
                                    child: Text('AB-'),
                                  ),
                                ],
                                onChanged: (val) {
                                  setState(() => _filterGroup = val);
                                  _refreshListening();
                                },
                              ),
                              AppSpacing.gapMd,
                              DropdownButton<UnitStatus?>(
                                value: _filterStatus,
                                underline: const SizedBox(),
                                icon: const Icon(
                                  Icons.arrow_drop_down,
                                  size: 20,
                                ),
                                style: AppTypography.bodySm.copyWith(
                                  color: isDark
                                      ? AppColors.darkTextPrimary
                                      : AppColors.textPrimary,
                                ),
                                items: [
                                  const DropdownMenuItem(
                                    value: null,
                                    child: Text('All Statuses'),
                                  ),
                                  ...UnitStatus.values.map(
                                    (status) => DropdownMenuItem(
                                      value: status,
                                      child: Text(status.displayName),
                                    ),
                                  ),
                                ],
                                onChanged: (val) {
                                  setState(() => _filterStatus = val);
                                  _refreshListening();
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      AppSpacing.gapMd,
                      AppButton(
                        label: 'Run Maintenance Sweep',
                        onPressed: () => _runMaintenance(context),
                        isFullWidth: false,
                        variant: AppButtonVariant.secondary,
                      ),
                      AppSpacing.gapMd,
                      IconButton(
                        onPressed: () => _refreshListening(),
                        icon: const Icon(Icons.refresh),
                        tooltip: 'Refresh',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(),

            // List of Inventory units
            Expanded(
              child: filteredUnits.isEmpty
                  ? const EmptyState(
                      icon: Icons.kitchen_outlined,
                      title: 'No Available Blood Units',
                      message:
                          'There are no available blood units catalogued under the selected filter criteria.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      itemCount: filteredUnits.length,
                      separatorBuilder: (context, index) => AppSpacing.gapMd,
                      itemBuilder: (context, index) {
                        final unit = filteredUnits[index];
                        final expired = DateHelper.isExpired(unit.expiryDate);

                        return AppCard(
                          onTap: () => _showUnitDetails(context, unit),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 44.0,
                                    height: 44.0,
                                    decoration: BoxDecoration(
                                      color: AppColors.bloodGroupColor(
                                        unit.bloodGroup,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text(
                                        unit.bloodGroup,
                                        style: AppTypography.label.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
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
                                          'Bag ID: ${unit.id.substring(0, 8).toUpperCase()}',
                                          style: AppTypography.bodyMd.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        AppSpacing.gapXs,
                                        Text(
                                          'Expiry: ${DateHelper.formatDate(unit.expiryDate)}',
                                          style: AppTypography.bodySm.copyWith(
                                            color: expired
                                                ? AppColors.danger
                                                : (isDark
                                                      ? AppColors
                                                            .darkTextSecondary
                                                      : AppColors
                                                            .textSecondary),
                                            fontWeight: expired
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                          ),
                                        ),
                                        if (unit.status ==
                                            UnitStatus.expired) ...[
                                          AppSpacing.gapXs,
                                          Text(
                                            '⚠️ Expired - Please remove from fridge',
                                            style: AppTypography.bodySm
                                                .copyWith(
                                                  color: AppColors.danger,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  AppSpacing.gapSm,
                                  StatusChip.unitStatus(unit.status),
                                ],
                              ),
                              if (unit.status == UnitStatus.available ||
                                  unit.status == UnitStatus.reserved ||
                                  unit.status == UnitStatus.expired) ...[
                                AppSpacing.gapMd,
                                const Divider(height: 1),
                                AppSpacing.gapMd,
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    if (unit.status == UnitStatus.reserved) ...[
                                      ElevatedButton.icon(
                                        onPressed: () =>
                                            _makeAvailable(context, unit.id),
                                        icon: const Icon(
                                          Icons.lock_open_outlined,
                                          size: 16.0,
                                        ),
                                        label: const Text('Make Available'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: isDark
                                              ? AppColors.darkPrimary
                                                    .withValues(alpha: 0.15)
                                              : AppColors.primary.withValues(
                                                  alpha: 0.1,
                                                ),
                                          foregroundColor: isDark
                                              ? AppColors.darkPrimary
                                              : AppColors.primary,
                                          elevation: 0,
                                          minimumSize: const Size(0, 36.0),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                          ),
                                        ),
                                      ),
                                      AppSpacing.gapMd,
                                      OutlinedButton.icon(
                                        onPressed: () => _discard(
                                          context,
                                          unit.id,
                                          isExpired: false,
                                        ),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16.0,
                                        ),
                                        label: const Text('Discard'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.danger,
                                          side: const BorderSide(
                                            color: AppColors.danger,
                                          ),
                                          minimumSize: const Size(0, 36.0),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (unit.status ==
                                        UnitStatus.available) ...[
                                      ElevatedButton.icon(
                                        onPressed: () =>
                                            _markAsUsed(context, unit.id),
                                        icon: const Icon(
                                          Icons.volunteer_activism_outlined,
                                          size: 16.0,
                                        ),
                                        label: const Text('Use'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: isDark
                                              ? AppColors.darkPrimary
                                                    .withValues(alpha: 0.15)
                                              : AppColors.primary.withValues(
                                                  alpha: 0.1,
                                                ),
                                          foregroundColor: isDark
                                              ? AppColors.darkPrimary
                                              : AppColors.primary,
                                          elevation: 0,
                                          minimumSize: const Size(0, 36.0),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                          ),
                                        ),
                                      ),
                                      AppSpacing.gapMd,
                                      OutlinedButton.icon(
                                        onPressed: () => _discard(
                                          context,
                                          unit.id,
                                          isExpired: false,
                                        ),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16.0,
                                        ),
                                        label: const Text('Discard'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.danger,
                                          side: const BorderSide(
                                            color: AppColors.danger,
                                          ),
                                          minimumSize: const Size(0, 36.0),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (unit.status == UnitStatus.expired) ...[
                                      ElevatedButton.icon(
                                        onPressed: () => _discard(
                                          context,
                                          unit.id,
                                          isExpired: true,
                                        ),
                                        icon: const Icon(
                                          Icons.delete_sweep_outlined,
                                          size: 16.0,
                                        ),
                                        label: const Text('Remove'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.danger
                                              .withValues(alpha: 0.1),
                                          foregroundColor: AppColors.danger,
                                          elevation: 0,
                                          minimumSize: const Size(0, 36.0),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
