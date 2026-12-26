import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/nurse/create_request_screen.dart
//
// Form screen to raise a new blood request.
// Validates patient parameters, urgency level, and hospital settings.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:provider/provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/utils/validators.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/providers/matching_provider.dart';
import 'package:bloodlink/services/location_service.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:bloodlink/widgets/blood_group_selector.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/models/geo_point.dart';

/// Form screen to raise a blood request on behalf of a patient.
class CreateRequestScreen extends StatefulWidget {
  const CreateRequestScreen({super.key});

  @override
  State<CreateRequestScreen> createState() => _CreateRequestScreenState();
}

class _CreateRequestScreenState extends State<CreateRequestScreen> {
  final _formKey = GlobalKey<FormState>();

  final _patientController = TextEditingController();
  final _unitsController = TextEditingController();
  final _hospitalController = TextEditingController();
  final _reasonController = TextEditingController();

  String? _selectedBloodGroup;
  RequestUrgency _selectedUrgency = RequestUrgency.routine;
  GeoPoint? _hospitalLocation;
  bool _isFetchingLocation = false;
  String _locationStatus = 'Retrieving current location...';
  final _mapController = MapController();

  static const GeoPoint _defaultMapCentre = GeoPoint(9.0820, 8.6753); // Nigeria

  @override
  void initState() {
    super.initState();

    // Pre-populate hospital name and location from the logged-in staff
    // profile. If the staff account has no saved location (older accounts,
    // or GPS was unavailable at registration), fall back to a live GPS fix.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final staff = context.read<AuthProvider>().currentUser;
      if (staff.hospital != null && staff.hospital!.isNotEmpty) {
        _hospitalController.text = staff.hospital!;
      }
      if (staff.hospitalLocation != null) {
        setState(() {
          _hospitalLocation = staff.hospitalLocation;
          _locationStatus = 'Loaded from your saved hospital location';
        });
      } else {
        _fetchLocation();
      }
    });
  }

  Future<void> _fetchLocation() async {
    if (!mounted) return;
    setState(() {
      _isFetchingLocation = true;
      _locationStatus = 'Retrieving GPS Coordinates...';
    });
    try {
      final loc = await LocationService().getCurrentGeoPoint();
      if (mounted) {
        setState(() {
          _hospitalLocation = loc;
          _isFetchingLocation = false;
          _locationStatus = loc != null
              ? 'GPS Coordinates Loaded: (${loc.latitude.toStringAsFixed(5)}, ${loc.longitude.toStringAsFixed(5)})'
              : 'GPS Coordinates Unavailable (Falling back to hospital name)';
        });
        if (loc != null)
          _mapController.move(ll.LatLng(loc.latitude, loc.longitude), 15);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isFetchingLocation = false;
          _locationStatus =
              'GPS Coordinates Unavailable (Falling back to hospital name)';
        });
      }
    }
  }

  /// Lets staff correct the pin by tapping/dragging on the map — the GPS fix
  /// or saved location is a starting point, not always the exact spot.
  void _onMapTap(TapPosition _, ll.LatLng point) {
    setState(() {
      _hospitalLocation = GeoPoint(point.latitude, point.longitude);
      _locationStatus =
          'Edited on map: (${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)})';
    });
  }

  bool _isSubmitting = false;

  @override
  void dispose() {
    _patientController.dispose();
    _unitsController.dispose();
    _hospitalController.dispose();
    _reasonController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _submit(BuildContext context) async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;
    if (_selectedBloodGroup == null) {
      AppDialogs.showErrorSnack(context, 'Please select a blood group.');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final staff = context.read<AuthProvider>().currentUser;
      final requestProvider = context.read<RequestProvider>();

      final hospitalLocation =
          _hospitalLocation ?? await LocationService().getCurrentGeoPoint();

      final request = BloodRequestModel(
        id: '', // Firestore generates document ID automatically
        requesterId: staff.uid,
        requesterName: staff.hospital ?? staff.fullName,
        patientName: _patientController.text.trim().isEmpty
            ? 'Anonymous'
            : _patientController.text.trim(),
        bloodGroup: _selectedBloodGroup!,
        unitsNeeded: int.parse(_unitsController.text),
        urgency: _selectedUrgency,
        hospital: _hospitalController.text.trim(),
        location: hospitalLocation,
        reason: _reasonController.text.trim(),
        createdAt: DateTime.now(),
      );

      final requestId = await requestProvider.createRequest(request);

      if (!context.mounted) return;

      if (requestId != null) {
        // Automatically find and notify matching candidates
        try {
          final matchingProvider = context.read<MatchingProvider>();
          final requestWithId = BloodRequestModel(
            id: requestId,
            requesterId: request.requesterId,
            requesterName: request.requesterName,
            patientName: request.patientName,
            bloodGroup: request.bloodGroup,
            unitsNeeded: request.unitsNeeded,
            unitsFulfilled: request.unitsFulfilled,
            urgency: request.urgency,
            status: request.status,
            hospital: request.hospital,
            location: request.location,
            reason: request.reason,
            matchedDonorIds: request.matchedDonorIds,
            donorResponses: request.donorResponses,
            notifiedDonorIds: request.notifiedDonorIds,
            aiMatchSummary: request.aiMatchSummary,
            createdAt: request.createdAt,
            fulfilledAt: request.fulfilledAt,
          );
          await matchingProvider.findAndRankDonors(requestWithId);
          if (matchingProvider.rankedDonors.isNotEmpty) {
            await matchingProvider.notifyDonors(
              requestWithId,
              count: matchingProvider.rankedDonors.length,
            );
          }
        } catch (e) {
          debugPrint('Error triggering automatic matching notifications: $e');
        }

        // The mounted check above this block is stale: findAndRankDonors and
        // notifyDonors are both awaited since then, and matching can take
        // seconds (GPS fix + donor query + notification writes). If staff
        // navigated away in the meantime, using `context` here threw.
        if (!context.mounted) return;

        AppDialogs.showSuccessSnack(
          context,
          'Blood request raised successfully and matching donors notified.',
        );
        Navigator.of(context).pop();
      } else {
        AppDialogs.showErrorSnack(
          context,
          requestProvider.errorMessage ??
              'Could not create request. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final requestProvider = context.watch<RequestProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppScaffold(
      appBar: AppBar(title: const Text('Raise Blood Request')),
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
                      label: 'Patient Full Name (Optional)',
                      hint: 'Alice Smith',
                      controller: _patientController,
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                    AppSpacing.gapMd,

                    // Blood Group selection
                    BloodGroupSelector(
                      selected: _selectedBloodGroup,
                      onChanged: (group) {
                        setState(() => _selectedBloodGroup = group);
                      },
                    ),
                    AppSpacing.gapMd,

                    AppTextField(
                      label: 'Required Blood Units',
                      hint: '2',
                      controller: _unitsController,
                      keyboardType: TextInputType.number,
                      validator: (v) {
                        final req = Validators.required(
                          v,
                          'Units needed is required',
                        );
                        if (req != null) return req;
                        final count = int.tryParse(v!);
                        if (count == null || count <= 0) {
                          return 'Enter a valid count greater than 0';
                        }
                        return null;
                      },
                      prefixIcon: const Icon(Icons.water_drop_outlined),
                    ),
                    AppSpacing.gapMd,

                    AppDropdownField<RequestUrgency>(
                      label: 'Urgency level',
                      value: _selectedUrgency,
                      items: RequestUrgency.values
                          .map(
                            (u) => DropdownMenuItem(
                              value: u,
                              child: Text(u.displayName.toUpperCase()),
                            ),
                          )
                          .toList(),
                      onChanged: (urgency) {
                        if (urgency != null) {
                          setState(() => _selectedUrgency = urgency);
                        }
                      },
                    ),
                    AppSpacing.gapMd,

                    AppTextField(
                      label: 'Hospital Name',
                      hint: 'General Hospital, Ward B',
                      controller: _hospitalController,
                      validator: (v) =>
                          Validators.required(v, 'Hospital name is required'),
                      prefixIcon: const Icon(Icons.local_hospital_outlined),
                    ),
                    AppSpacing.gapMd,

                    AppTextField(
                      label: 'Clinical Reason',
                      hint: 'Post-surgical anaemia management',
                      controller: _reasonController,
                      validator: (v) =>
                          Validators.required(v, 'Clinical reason is required'),
                      maxLines: 2,
                      prefixIcon: const Icon(Icons.notes_outlined),
                    ),
                    AppSpacing.gapLg,
                    // Hospital location status + map
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.darkOutline
                            : AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
                        border: Border.all(
                          color: _hospitalLocation != null
                              ? AppColors.success.withValues(alpha: 0.3)
                              : AppColors.outline,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                _hospitalLocation != null
                                    ? Icons.gps_fixed
                                    : _isFetchingLocation
                                    ? Icons.gps_not_fixed
                                    : Icons.gps_off,
                                color: _hospitalLocation != null
                                    ? AppColors.success
                                    : AppColors.textSecondary,
                              ),
                              AppSpacing.gapMd,
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Current Location',
                                      style: AppTypography.bodySm.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      _locationStatus,
                                      style: AppTypography.caption.copyWith(
                                        color: _hospitalLocation != null
                                            ? AppColors.success
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!_isSubmitting && !_isFetchingLocation)
                                IconButton(
                                  tooltip: 'Reload current location',
                                  icon: const Icon(Icons.refresh, size: 20.0),
                                  onPressed: _fetchLocation,
                                )
                              else if (_isFetchingLocation)
                                const SizedBox(
                                  width: 20.0,
                                  height: 20.0,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.0,
                                  ),
                                ),
                            ],
                          ),
                          AppSpacing.gapSm,
                          Text(
                            'Tap the map to fine-tune the pin.',
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          AppSpacing.gapSm,
                          ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusMd,
                            ),
                            child: SizedBox(
                              height: 180,
                              child: FlutterMap(
                                mapController: _mapController,
                                options: MapOptions(
                                  initialCenter: ll.LatLng(
                                    (_hospitalLocation ?? _defaultMapCentre)
                                        .latitude,
                                    (_hospitalLocation ?? _defaultMapCentre)
                                        .longitude,
                                  ),
                                  initialZoom: _hospitalLocation != null
                                      ? 15
                                      : 5,
                                  onTap: _onMapTap,
                                ),
                                children: [
                                  TileLayer(
                                    urlTemplate:
                                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                    userAgentPackageName:
                                        'com.example.bloodlink',
                                  ),
                                  if (_hospitalLocation != null)
                                    MarkerLayer(
                                      markers: [
                                        Marker(
                                          point: ll.LatLng(
                                            _hospitalLocation!.latitude,
                                            _hospitalLocation!.longitude,
                                          ),
                                          width: 36,
                                          height: 36,
                                          child: const Icon(
                                            Icons.location_pin,
                                            color: AppColors.danger,
                                            size: 36,
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapLg,

                    AppButton(
                      label: 'Submit Request',
                      onPressed: () => _submit(context),
                      isLoading: _isSubmitting || requestProvider.isLoading,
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
