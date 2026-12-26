import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/nurse/request_manage_screen.dart
//
// Manage screen displaying compatibility matches list (AI matching visualizer).
// Triggers donor push notifications and updates request statuses.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/models/donation_model.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/donation_provider.dart';
import 'package:bloodlink/providers/matching_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/services/donor_service.dart';
import 'package:bloodlink/services/eligibility_service.dart';
import 'package:bloodlink/services/location_service.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/app_loader.dart';
import 'package:bloodlink/widgets/app_text_field.dart';
import 'package:bloodlink/widgets/status_chip.dart';
import 'package:bloodlink/widgets/empty_state.dart';

/// Request manager and matching visualizer screen.
class RequestManageScreen extends StatefulWidget {
  const RequestManageScreen({super.key});

  @override
  State<RequestManageScreen> createState() => _RequestManageScreenState();
}

class _RequestManageScreenState extends State<RequestManageScreen> {
  /// Cached profile details of donors who responded to this request,
  /// keyed by uid. Fetched once per donor; the response STATUS itself
  /// streams live via the request document.
  final Map<String, UserModel> _responderUsers = {};
  final Map<String, DonorModel> _responderDonors = {};
  final Set<String> _loadingResponders = {};

  /// Fetches user + donor profile docs for any responder we haven't seen yet.
  void _ensureResponderDetails(Iterable<String> uids) {
    for (final uid in uids) {
      if (_responderUsers.containsKey(uid) ||
          _loadingResponders.contains(uid)) {
        continue;
      }
      _loadingResponders.add(uid);
      Future.wait<dynamic>([
            UserService().getUser(uid),
            DonorService(EligibilityService()).getDonor(uid),
          ])
          .then((results) {
            if (!mounted) return;
            setState(() {
              final user = results[0] as UserModel?;
              final donor = results[1] as DonorModel?;
              if (user != null) _responderUsers[uid] = user;
              if (donor != null) _responderDonors[uid] = donor;
              _loadingResponders.remove(uid);
            });
          })
          .catchError((_) {
            _loadingResponders.remove(uid);
          });
    }
  }

  /// Straight-line distance + a rough travel-time estimate (~30 km/h city
  /// average) from the donor's registered location to the hospital.
  String? _distanceEta(DonorModel? donor, GeoPoint? hospital) {
    if (donor?.location == null || hospital == null) return null;
    final km = LocationService().distanceKm(donor!.location!, hospital);
    final etaMin = (km / 30.0 * 60).round().clamp(1, 999);
    return '${km.toStringAsFixed(1)} km • ~$etaMin min to hospital';
  }

  Color _movementColor(String status) {
    switch (status) {
      case DonorResponse.statusFulfilled:
        return AppColors.success;
      case DonorResponse.statusArrived:
        return AppColors.success;
      case DonorResponse.statusOnMyWay:
        return AppColors.info;
      case DonorResponse.statusApproved:
        return AppColors.success;
      case DonorResponse.statusDeclined:
        return AppColors.danger;
      default:
        return Colors.orange;
    }
  }

  IconData _movementIcon(String status) {
    switch (status) {
      case DonorResponse.statusFulfilled:
        return Icons.bloodtype;
      case DonorResponse.statusArrived:
        return Icons.where_to_vote;
      case DonorResponse.statusOnMyWay:
        return Icons.directions_run;
      case DonorResponse.statusApproved:
        return Icons.check_circle;
      case DonorResponse.statusDeclined:
        return Icons.cancel;
      default:
        return Icons.volunteer_activism_outlined;
    }
  }

  Future<void> _callDonor(String phone) async {
    final uri = Uri.tryParse('tel:$phone');
    if (uri != null) await launchUrl(uri);
  }

  Future<void> _approveResponder(BuildContext context, String donorId) async {
    final request = context.read<RequestProvider>().selectedRequest;
    if (request == null) return;

    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Approve Donor Application',
      message:
          'Are you sure you want to approve this donor to come in? Blood is only recorded to inventory once they arrive and you mark the donation fulfilled.',
      confirmLabel: 'Approve',
    );

    if (confirmed == true && context.mounted) {
      final provider = context.read<RequestProvider>();
      final donorUser = _responderUsers[donorId];
      final success = await provider.approveDonorResponse(
        request.id,
        donorId,
        donorPhone: donorUser?.phone,
        donorName: donorUser?.fullName,
      );
      if (context.mounted) {
        if (success) {
          AppDialogs.showSuccessSnack(context, 'Donor approved.');
        } else {
          AppDialogs.showErrorSnack(
            context,
            provider.errorMessage ?? 'Failed to approve donor.',
          );
        }
      }
    }
  }

  /// Confirms the donor actually donated: collects the physical details of
  /// the unit and records it via DonationService.recordDonation — the ONE
  /// place that writes to inventory (blood_units), updates the donor's
  /// eligibility, and increments the request's unitsFulfilled, all atomically.
  Future<void> _markResponderFulfilled(
    BuildContext context,
    String donorId,
  ) async {
    final request = context.read<RequestProvider>().selectedRequest;
    final staff = context.read<AuthProvider>().currentUser;
    final donor = _responderUsers[donorId];
    if (request == null || donor == null) return;

    final volumeController = TextEditingController(text: '450');
    final locationController = TextEditingController(text: request.hospital);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm Donation & Save to Inventory'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${donor.fullName} • ${donor.bloodGroup}'),
            AppSpacing.gapMd,
            AppTextField(
              label: 'Collected Volume (mL)',
              controller: volumeController,
              keyboardType: TextInputType.number,
            ),
            AppSpacing.gapMd,
            AppTextField(
              label: 'Storage Location',
              controller: locationController,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Save & Fulfil'),
          ),
        ],
      ),
    );

    // Read the fields out and dispose the controllers immediately — the dialog
    // is gone by now, and every path below this point returns, so disposing
    // here is the only place that covers all of them without a try/finally.
    final volumeText = volumeController.text.trim();
    final locationText = locationController.text.trim();
    volumeController.dispose();
    locationController.dispose();

    if (confirmed != true || !context.mounted) return;

    final volume = int.tryParse(volumeText);
    if (volume == null || volume < 200 || volume > 600) {
      AppDialogs.showErrorSnack(
        context,
        'Enter a valid volume between 200 and 600 mL.',
      );
      return;
    }

    final donationProvider = context.read<DonationProvider>();
    final donation = DonationModel(
      id: '',
      donorId: donorId,
      donorName: donor.fullName,
      bloodGroup: donor.bloodGroup,
      volumeMl: volume,
      donationDate: DateTime.now(),
      location: locationText.isEmpty ? request.hospital : locationText,
      verifiedBy: staff.uid,
      status: DonationStatus.completed,
      requestId: request.id,
      createdAt: DateTime.now(),
    );

    final donationId = await donationProvider.recordDonation(
      donation: donation,
      storageLocation: donation.location,
    );

    if (!context.mounted) return;
    if (donationId != null) {
      AppDialogs.showSuccessSnack(
        context,
        'Donation recorded — blood unit saved to inventory.',
      );
    } else {
      AppDialogs.showErrorSnack(
        context,
        donationProvider.errorMessage ??
            'Could not record the donation. Please try again.',
      );
    }
  }

  Future<void> _declineResponder(BuildContext context, String donorId) async {
    final request = context.read<RequestProvider>().selectedRequest;
    if (request == null) return;

    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Decline Donor Application',
      message: 'Are you sure you want to decline this donor application?',
      confirmLabel: 'Decline',
      isDestructive: true,
    );

    if (confirmed == true && context.mounted) {
      final provider = context.read<RequestProvider>();
      final success = await provider.declineDonorResponse(request.id, donorId);
      if (context.mounted) {
        if (success) {
          AppDialogs.showSuccessSnack(context, 'Donor application declined.');
        } else {
          AppDialogs.showErrorSnack(
            context,
            provider.errorMessage ?? 'Failed to decline donor.',
          );
        }
      }
    }
  }

  /// Releases a donor who was approved (or set off) but never arrived —
  /// otherwise there was no way to free them up and let staff move on to
  /// another candidate. Reuses decline_donor_response: it's a no-op only once
  /// blood was already collected ('fulfilled'), so it's still safe here.
  Future<void> _releaseNoShowResponder(
    BuildContext context,
    String donorId,
  ) async {
    final request = context.read<RequestProvider>().selectedRequest;
    if (request == null) return;

    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Mark as No-Show',
      message:
          'This donor never arrived. Releasing them declines their response so you can follow up with someone else.',
      confirmLabel: 'Release Donor',
      isDestructive: true,
    );

    if (confirmed == true && context.mounted) {
      final provider = context.read<RequestProvider>();
      final success = await provider.declineDonorResponse(request.id, donorId);
      if (context.mounted) {
        if (success) {
          AppDialogs.showSuccessSnack(context, 'Donor released as a no-show.');
        } else {
          AppDialogs.showErrorSnack(
            context,
            provider.errorMessage ?? 'Failed to release donor.',
          );
        }
      }
    }
  }

  /// One live card per responding donor: identity, contact, movement status,
  /// commitment time, and distance/ETA to the hospital.
  Widget _buildResponderCard(
    String uid,
    DonorResponse response,
    GeoPoint? hospitalLocation,
    bool isDark,
  ) {
    final user = _responderUsers[uid];
    final donor = _responderDonors[uid];
    final color = _movementColor(response.status);
    final distanceEta = _distanceEta(donor, hospitalLocation);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 22.0,
                  backgroundColor: AppColors.bloodGroupColor(
                    user?.bloodGroup ?? '',
                  ),
                  child: Text(
                    user?.bloodGroup ?? '…',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                AppSpacing.gapMd,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.fullName ?? 'Loading donor…',
                        style: AppTypography.bodyMd.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (user != null)
                        Text(
                          '${user.phone} • ${user.email}',
                          style: AppTypography.caption.copyWith(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      AppSpacing.gapXs,
                      if (distanceEta != null)
                        Row(
                          children: [
                            const Icon(
                              Icons.near_me_outlined,
                              size: 14.0,
                              color: AppColors.info,
                            ),
                            AppSpacing.gapXs,
                            Expanded(
                              child: Text(
                                distanceEta,
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.info,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      Text(
                        'Committed ${DateHelper.timeAgo(response.respondedAt)}'
                        '${response.status != DonorResponse.statusCommitted ? ' • ${response.displayStatus} ${DateHelper.timeAgo(response.updatedAt)}' : ''}',
                        style: AppTypography.caption.copyWith(
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapSm,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusXl,
                        ),
                        border: Border.all(color: color),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _movementIcon(response.status),
                            size: 14.0,
                            color: color,
                          ),
                          AppSpacing.gapXs,
                          Text(
                            response.displayStatus,
                            style: AppTypography.caption.copyWith(
                              color: color,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (user != null && user.phone.isNotEmpty)
                      IconButton(
                        icon: const Icon(
                          Icons.phone_outlined,
                          color: AppColors.success,
                          size: 20.0,
                        ),
                        tooltip: 'Call donor',
                        onPressed: () => _callDonor(user.phone),
                      ),
                  ],
                ),
              ],
            ),
            // Commit stage: staff screens the application — approve or decline.
            // Nothing about inventory happens here.
            if (response.status == DonorResponse.statusCommitted) ...[
              const Divider(height: 24.0),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () => _declineResponder(context, uid),
                      icon: const Icon(
                        Icons.cancel_outlined,
                        color: AppColors.danger,
                        size: 18.0,
                      ),
                      label: const Text('Decline'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _approveResponder(context, uid),
                      icon: const Icon(Icons.check_circle_outline, size: 18.0),
                      label: const Text('Approve'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusMd,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            // Arrived stage: the donor is physically at the hospital — this is
            // the only point staff can confirm the donation and save the unit
            // to inventory.
            if (response.status == DonorResponse.statusArrived) ...[
              const Divider(height: 24.0),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton.icon(
                  onPressed: () => _markResponderFulfilled(context, uid),
                  icon: const Icon(Icons.bloodtype_outlined, size: 18.0),
                  label: const Text('Mark Fulfilled'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                  ),
                ),
              ),
            ],
            // Approved or en route but not yet arrived: nothing to fulfil yet,
            // but staff need a way out if the donor simply never shows up.
            if (response.status == DonorResponse.statusApproved ||
                response.status == DonorResponse.statusOnMyWay) ...[
              const Divider(height: 24.0),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _releaseNoShowResponder(context, uid),
                  icon: const Icon(
                    Icons.person_off_outlined,
                    color: AppColors.danger,
                    size: 18.0,
                  ),
                  label: const Text('Mark as No-Show'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Make sure the live request stream is running. RequestProvider mirrors
      // every update onto selectedRequest (see _refreshSelected), which is what
      // makes the responder list on this screen update instantly rather than
      // only when it is reopened. NurseShell normally starts this, but if that
      // stream errored or this screen was reached directly, restarting it here
      // is what keeps the screen live.
      context.read<RequestProvider>().startOpenRequestsStream();

      final request = context.read<RequestProvider>().selectedRequest;
      if (request != null) {
        context.read<MatchingProvider>().findAndRankDonors(request);
      }
    });
  }

  /// Pull-to-refresh: re-subscribes the realtime stream and re-runs matching.
  ///
  /// The screen is already live, so this is a manual "something looks stale"
  /// escape hatch — most useful after the device has been offline, when the
  /// realtime socket has dropped and silently stopped delivering updates.
  Future<void> _refreshRequest() async {
    final requestProvider = context.read<RequestProvider>();
    requestProvider.startOpenRequestsStream();

    final request = requestProvider.selectedRequest;
    if (request == null || !mounted) return;

    // Re-fetch the responder profiles too — cached per uid, so drop the cache
    // first or the refresh would keep showing stale names/phones.
    setState(() {
      _responderUsers.clear();
      _responderDonors.clear();
      _loadingResponders.clear();
    });

    await context.read<MatchingProvider>().findAndRankDonors(request);
  }

  @override
  void deactivate() {
    final matchingProvider = context.read<MatchingProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      matchingProvider.clearResults();
    });
    super.deactivate();
  }

  Future<void> _notifyDonors(BuildContext context) async {
    final request = context.read<RequestProvider>().selectedRequest;
    if (request == null) return;

    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Notify Donors',
      message:
          'This will send emergency push notifications to the top matched compatible donors. Proceed?',
      confirmLabel: 'Notify Now',
    );

    if (confirmed == true && context.mounted) {
      final success = await context.read<MatchingProvider>().notifyDonors(
        request,
      );
      if (context.mounted) {
        if (success) {
          AppDialogs.showSuccessSnack(
            context,
            'Notifications sent to matched candidates.',
          );
        } else {
          final error = context.read<MatchingProvider>().errorMessage;
          AppDialogs.showErrorSnack(
            context,
            error ?? 'Notification dispatch failed.',
          );
        }
      }
    }
  }

  Future<void> _updateStatus(BuildContext context, RequestStatus status) async {
    final request = context.read<RequestProvider>().selectedRequest;
    if (request == null) return;

    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Update Status',
      message:
          'Are you sure you want to mark this request as ${status.displayName}?',
      confirmLabel: 'Confirm Change',
      isDestructive: status == RequestStatus.cancelled,
    );

    if (confirmed == true && context.mounted) {
      final success = await context.read<RequestProvider>().updateStatus(
        request.id,
        status,
      );
      if (context.mounted) {
        if (success) {
          AppDialogs.showSuccessSnack(
            context,
            'Request status updated successfully.',
          );
          Navigator.of(context).pop();
        } else {
          final error = context.read<RequestProvider>().errorMessage;
          AppDialogs.showErrorSnack(context, error ?? 'Status update failed.');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = context.watch<RequestProvider>().selectedRequest;
    final matchingProvider = context.watch<MatchingProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (request == null) {
      return AppScaffold(
        appBar: AppBar(title: const Text('Manage Request')),
        body: const Center(child: Text('No request selected.')),
      );
    }

    // Fetch profile details for any newly responding donors (the response
    // status itself streams live via the request document).
    _ensureResponderDetails(request.donorResponses.keys);

    return AppScaffold(
      appBar: AppBar(title: const Text('Manage Request')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refreshRequest,
                    child: SingleChildScrollView(
                      // AlwaysScrollable so pull-to-refresh still works when the
                      // content is shorter than the viewport.
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Patient & Hospital Info Card
                          AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Expanded gives the ellipsis a bounded
                                    // width to clip against. Without it, a Text
                                    // with maxLines/overflow set is still sized
                                    // to its own intrinsic (full) width inside a
                                    // Row, so a long hospital name pushed past
                                    // the chip instead of truncating — that was
                                    // the 110px RenderFlex overflow.
                                    Expanded(
                                      child: Text(
                                        request.hospital,
                                        style: AppTypography.headingSm,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    StatusChip.urgency(request.urgency),
                                  ],
                                ),
                                AppSpacing.gapSm,
                                Text(
                                  'Patient: ${request.patientName}',
                                  style: AppTypography.bodyMd.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'Required Group: ${request.bloodGroup}',
                                  style: AppTypography.bodySm.copyWith(
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.textSecondary,
                                  ),
                                ),
                                Text(
                                  'Transfusion Reason: ${request.reason}',
                                  style: AppTypography.bodySm.copyWith(
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.textSecondary,
                                  ),
                                ),
                                AppSpacing.gapLg,
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Status: ${request.status.displayName}',
                                      style: AppTypography.bodySm.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      'Fulfilled: ${request.unitsFulfilled} / ${request.unitsNeeded}',
                                      style: AppTypography.bodySm.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                AppSpacing.gapSm,
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusSm,
                                  ),
                                  child: LinearProgressIndicator(
                                    value: request.fulfilmentProgress,
                                    backgroundColor: isDark
                                        ? AppColors.darkOutline
                                        : AppColors.outline,
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                          AppColors.primary,
                                        ),
                                    minHeight: 6.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AppSpacing.gapLg,

                          // Status action controls
                          if (request.status == RequestStatus.pending ||
                              request.status == RequestStatus.matched) ...[
                            AppSection(
                              title: 'Clinical Controls',
                              child: Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => _updateStatus(
                                        context,
                                        RequestStatus.cancelled,
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.danger,
                                        side: const BorderSide(
                                          color: AppColors.danger,
                                        ),
                                      ),
                                      child: const Text('Cancel Request'),
                                    ),
                                  ),
                                  AppSpacing.gapMd,
                                  Expanded(
                                    child: AppButton(
                                      label: 'Mark Fulfilled',
                                      onPressed: () => _updateStatus(
                                        context,
                                        RequestStatus.fulfilled,
                                      ),
                                      variant: AppButtonVariant.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            AppSpacing.gapLg,
                          ],

                          // Live responder tracking — who is coming, their
                          // movement status, and how far they are.
                          AppSection(
                            title:
                                'Responding Donors (${request.donorResponses.length})',
                            child: request.donorResponses.isEmpty
                                ? AppCard(
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.hourglass_empty,
                                          color: AppColors.textSecondary,
                                        ),
                                        AppSpacing.gapMd,
                                        Expanded(
                                          child: Text(
                                            'No donors have committed yet. Use the match analyzer below to notify compatible candidates.',
                                            style: AppTypography.bodySm
                                                .copyWith(
                                                  color: isDark
                                                      ? AppColors
                                                            .darkTextSecondary
                                                      : AppColors.textSecondary,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children:
                                        (request.donorResponses.entries.toList()
                                              ..sort(
                                                (a, b) => a.value.respondedAt
                                                    .compareTo(
                                                      b.value.respondedAt,
                                                    ),
                                              ))
                                            .map(
                                              (e) => _buildResponderCard(
                                                e.key,
                                                e.value,
                                                // Prefer the location stamped on
                                                // the request at creation; fall
                                                // back to the staff's current GPS.
                                                request.location ??
                                                    matchingProvider
                                                        .hospitalLocation,
                                                isDark,
                                              ),
                                            )
                                            .toList(),
                                  ),
                          ),
                          AppSpacing.gapLg,

                          // Donor match visualizer
                          AppSection(
                            title: 'Donor Match Analyzer',
                            child: matchingProvider.isLoading
                                ? const SizedBox(
                                    height: 200.0,
                                    child: Center(
                                      child: AppLoader(
                                        message:
                                            'Analyzing candidate matches...',
                                      ),
                                    ),
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (matchingProvider.rankedDonors.isEmpty)
                                        const EmptyState(
                                          icon: Icons.group_off_outlined,
                                          title: 'No Compatible Candidates',
                                          message:
                                              'There are no active eligible donors matching compatibility requirements.',
                                        )
                                      else ...[
                                        // Notify action kept at the top so staff
                                        // don't have to scroll past a long
                                        // candidate list to reach it.
                                        if (request.status ==
                                                RequestStatus.pending ||
                                            request.status ==
                                                RequestStatus.matched) ...[
                                          AppButton(
                                            label:
                                                matchingProvider
                                                    .notificationsSent
                                                ? 'Re-notify Candidates'
                                                : 'Notify Matched Candidates',
                                            onPressed: () =>
                                                _notifyDonors(context),
                                            isLoading:
                                                matchingProvider.isLoading,
                                            icon: Icons.send_outlined,
                                          ),
                                          AppSpacing.gapLg,
                                        ],
                                        ListView.separated(
                                          shrinkWrap: true,
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          itemCount: matchingProvider
                                              .rankedDonors
                                              .length,
                                          separatorBuilder: (context, index) =>
                                              AppSpacing.gapMd,
                                          itemBuilder: (context, index) {
                                            final scored = matchingProvider
                                                .rankedDonors[index];
                                            return AppCard(
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal:
                                                              AppSpacing.sm,
                                                          vertical:
                                                              AppSpacing.xs,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: AppColors.primary
                                                          .withValues(
                                                            alpha: 0.1,
                                                          ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            AppSpacing.radiusSm,
                                                          ),
                                                    ),
                                                    child: Column(
                                                      children: [
                                                        Text(
                                                          'Score',
                                                          style: AppTypography
                                                              .label
                                                              .copyWith(
                                                                color: AppColors
                                                                    .primary,
                                                              ),
                                                        ),
                                                        Text(
                                                          '${scored.score}',
                                                          style: AppTypography
                                                              .bodyLg
                                                              .copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                color: AppColors
                                                                    .primary,
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  AppSpacing.gapMd,
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          scored.user.fullName,
                                                          style: AppTypography
                                                              .bodyMd
                                                              .copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                        ),
                                                        Text(
                                                          'Blood: ${scored.bloodGroup} • ${scored.donor.address}',
                                                          style: AppTypography
                                                              .bodySm
                                                              .copyWith(
                                                                color: isDark
                                                                    ? AppColors
                                                                          .darkTextSecondary
                                                                    : AppColors
                                                                          .textSecondary,
                                                              ),
                                                        ),
                                                        AppSpacing.gapXs,
                                                        Text(
                                                          scored.reason,
                                                          style: AppTypography
                                                              .caption
                                                              .copyWith(
                                                                color: AppColors
                                                                    .primary,
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
