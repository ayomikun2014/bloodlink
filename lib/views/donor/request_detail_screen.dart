import 'package:bloodlink/widgets/app_scaffold.dart';
// ============================================================================
// lib/views/donor/request_detail_screen.dart
//
// Deep detail panel for a single blood request.
// Displays patient parameters, hospital coordinates, and transactional commit actions.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:bloodlink/core/theme/app_colors.dart';
import 'package:bloodlink/core/theme/app_spacing.dart';
import 'package:bloodlink/core/theme/app_typography.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/providers/auth_provider.dart';
import 'package:bloodlink/providers/donor_provider.dart';
import 'package:bloodlink/providers/request_provider.dart';
import 'package:bloodlink/providers/notification_provider.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/widgets/app_button.dart';
import 'package:bloodlink/widgets/app_card.dart';
import 'package:bloodlink/widgets/app_dialogs.dart';
import 'package:bloodlink/widgets/blood_group_badge.dart';
import 'package:bloodlink/widgets/status_chip.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:bloodlink/services/location_service.dart';
import 'package:bloodlink/core/models/geo_point.dart';

/// Deep details page of a compatibility request.
class RequestDetailScreen extends StatelessWidget {
  const RequestDetailScreen({super.key});

  Future<void> _openMapDirections(
    BuildContext context,
    BloodRequestModel request,
    GeoPoint? donorLoc,
  ) async {
    try {
      final origin = donorLoc ?? await LocationService().getCurrentGeoPoint();
      final destination = request.location;

      Uri mapUrl;
      if (destination != null) {
        if (origin != null) {
          mapUrl = Uri.parse(
            'https://www.google.com/maps/dir/?api=1&origin=${origin.latitude},${origin.longitude}&destination=${destination.latitude},${destination.longitude}&travelmode=driving',
          );
        } else {
          mapUrl = Uri.parse(
            'https://www.google.com/maps/dir/?api=1&destination=${destination.latitude},${destination.longitude}&travelmode=driving',
          );
        }
      } else {
        mapUrl = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(request.hospital)}',
        );
      }

      if (await canLaunchUrl(mapUrl)) {
        await launchUrl(mapUrl, mode: LaunchMode.externalApplication);
      } else {
        if (context.mounted) {
          AppDialogs.showErrorSnack(context, 'Could not open Google Maps.');
        }
      }
    } catch (e) {
      if (context.mounted) {
        AppDialogs.showErrorSnack(context, 'Error launching map: $e');
      }
    }
  }

  Future<void> _respond(
    BuildContext context,
    String requestId,
    String uid,
  ) async {
    final confirmed = await AppDialogs.confirm(
      context,
      title: 'Confirm Commitment',
      message:
          'By confirming, you agree to visit the hospital to donate blood. Are you sure you want to respond to this request?',
      confirmLabel: 'I Commit',
    );

    if (confirmed == true && context.mounted) {
      final requestProvider = context.read<RequestProvider>();
      final donorName = context.read<AuthProvider>().currentUser.fullName;
      final success = await requestProvider.respondToRequest(
        requestId,
        uid,
        donorName: donorName,
      );

      if (!context.mounted) return;

      if (success) {
        AppDialogs.showSuccessSnack(
          context,
          'Thank you! The hospital has been notified and will review your offer shortly.',
        );
      } else {
        AppDialogs.showErrorSnack(
          context,
          requestProvider.errorMessage ??
              'Could not record commitment. Please try again.',
        );
      }
    }
  }

  /// Updates the donor's live movement status so the hospital staff panel
  /// can track their progress in real time.
  Future<void> _updateMovement(
    BuildContext context,
    BloodRequestModel request,
    String uid,
    String status,
  ) async {
    final provider = context.read<RequestProvider>();
    final donorName = context.read<AuthProvider>().currentUser.fullName;
    final ok = await provider.updateDonorResponseStatus(
      request.id,
      uid,
      status,
      donorName: donorName,
    );
    if (!context.mounted) return;
    if (ok) {
      // Send real-time notification to the staff member who raised the request (requesterId)
      try {
        final title = status == DonorResponse.statusArrived
            ? 'Donor Arrived 📍'
            : 'Donor On The Way 🚗';
        final body = status == DonorResponse.statusArrived
            ? '$donorName has arrived at the hospital for request.'
            : '$donorName is now on the way to donate blood.';

        await context.read<NotificationProvider>().sendNotification(
          userId: request.requesterId,
          title: title,
          body: body,
          type: NotificationType.reminder,
          data: {
            'requestId': request.id,
            'donorId': uid,
            'status': status,
            'donorName': donorName,
          },
        );
      } catch (e) {
        debugPrint('Failed to send transit notification to staff: $e');
      }

      if (!context.mounted) return;
      AppDialogs.showSuccessSnack(
        context,
        status == DonorResponse.statusArrived
            ? 'Welcome! The staff has been informed of your arrival.'
            : 'Status updated - the hospital can now track your progress.',
      );
    } else {
      AppDialogs.showErrorSnack(
        context,
        provider.errorMessage ?? 'Could not update your status.',
      );
    }
  }

  /// Post-commitment panel: shows the donor's current movement status and the
  /// next status action ('committed' → 'onMyWay' → 'arrived').
  Widget _buildMovementPanel(
    BuildContext context,
    BloodRequestModel request,
    String uid,
    bool isDark,
  ) {
    final response = request.donorResponses[uid];
    final status = response?.status ?? DonorResponse.statusCommitted;
    final isApproved = status == DonorResponse.statusApproved;
    final isOnMyWay = status == DonorResponse.statusOnMyWay;
    final isArrived = status == DonorResponse.statusArrived;
    final isDeclined = status == DonorResponse.statusDeclined;

    if (isDeclined) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.danger.withValues(alpha: 0.15)
              : AppColors.dangerSurface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cancel, color: AppColors.danger),
            AppSpacing.gapSm,
            Expanded(
              child: Text(
                'Your application was declined by the hospital',
                style: AppTypography.bodyMd.copyWith(
                  color: isDark
                      ? AppColors.danger.withValues(alpha: 0.9)
                      : AppColors.danger,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isFulfilled = status == DonorResponse.statusFulfilled;

    // A donor may only set off once the hospital has approved their offer, so
    // 'committed' is a waiting state with no action — staff need to vet who
    // turns up. The action button appears at 'approved'.
    final canTravel = isApproved || isOnMyWay;

    final String label;
    IconData icon;
    if (isFulfilled) {
      label = 'Donation complete — thank you for saving a life';
      icon = Icons.favorite;
    } else if (isArrived) {
      label = 'You have arrived — the staff can see you';
      icon = Icons.where_to_vote;
    } else if (isOnMyWay) {
      label = 'You are on your way — the hospital is tracking your status';
      icon = Icons.directions_run;
    } else if (isApproved) {
      label = 'Approved by hospital! Tap below when you set off';
      icon = Icons.check_circle;
    } else {
      label = 'Committed — waiting for the hospital to approve your offer';
      icon = Icons.hourglass_top;
    }

    // Awaiting approval is a holding state, not a success — colouring it green
    // like the others made it read as "you're good to go".
    final isWaiting = !canTravel && !isArrived && !isFulfilled;
    final accent = isWaiting ? AppColors.warning : AppColors.success;
    final accentSurface = isWaiting
        ? AppColors.warningSurface
        : AppColors.successSurface;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: isDark ? accent.withValues(alpha: 0.15) : accentSurface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(color: accent.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: accent),
              AppSpacing.gapSm,
              Flexible(
                child: Text(
                  label,
                  style: AppTypography.bodyMd.copyWith(
                    color: isDark ? accent.withValues(alpha: 0.9) : accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (canTravel) ...[
          AppSpacing.gapMd,
          AppButton(
            label: isOnMyWay ? 'I Have Arrived' : "I'm On My Way",
            icon: isOnMyWay
                ? Icons.where_to_vote_outlined
                : Icons.directions_walk,
            onPressed: () => _updateMovement(
              context,
              request,
              uid,
              isOnMyWay
                  ? DonorResponse.statusArrived
                  : DonorResponse.statusOnMyWay,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final requestProvider = context.watch<RequestProvider>();
    final donorProvider = context.watch<DonorProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final request = requestProvider.selectedRequest;

    if (request == null) {
      return AppScaffold(
        appBar: AppBar(title: const Text('Request Details')),
        body: const Center(child: Text('No request selected.')),
      );
    }

    final hasResponded = request.matchedDonorIds.contains(user.uid);
    final inCooldown =
        donorProvider.donor?.lastDonationDate != null &&
        DateHelper.isInCooldown(donorProvider.donor!.lastDonationDate);
    final isEligible =
        (donorProvider.donor?.isEligible ?? false) && !inCooldown;

    final donorLoc = donorProvider.donor?.location;
    final hospitalLoc = request.location;
    double? distance;
    if (donorLoc != null && hospitalLoc != null) {
      distance = LocationService().distanceKm(donorLoc, hospitalLoc);
    }

    return AppScaffold(
      appBar: AppBar(title: const Text('Request Details')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Card 1: Main details
                        AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  BloodGroupBadge(
                                    bloodGroup: request.bloodGroup,
                                    size: BloodBadgeSize.md,
                                    showDroplet: true,
                                  ),
                                  AppSpacing.gapMd,
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          request.hospital,
                                          style: AppTypography.headingSm,
                                        ),
                                        Text(
                                          'Requested ${DateHelper.formatDateTime(request.createdAt)}',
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
                              AppSpacing.gapLg,
                              const Divider(),
                              AppSpacing.gapLg,
                              Text(
                                'TRANSTUSION REASON',
                                style: AppTypography.label.copyWith(
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.textSecondary,
                                ),
                              ),
                              Text(request.reason, style: AppTypography.bodyMd),
                              AppSpacing.gapLg,
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'URGENCY LEVEL',
                                        style: AppTypography.label.copyWith(
                                          color: isDark
                                              ? AppColors.darkTextSecondary
                                              : AppColors.textSecondary,
                                        ),
                                      ),
                                      AppSpacing.gapXs,
                                      StatusChip.urgency(request.urgency),
                                    ],
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        'UNITS REQUIRED',
                                        style: AppTypography.label.copyWith(
                                          color: isDark
                                              ? AppColors.darkTextSecondary
                                              : AppColors.textSecondary,
                                        ),
                                      ),
                                      AppSpacing.gapXs,
                                      Text(
                                        '${request.unitsFulfilled} / ${request.unitsNeeded} Fulfilled',
                                        style: AppTypography.bodyMd.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              AppSpacing.gapMd,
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

                        // Card 2: Compatibility check
                        AppSection(
                          title: 'Compatibility Check',
                          child: AppCard(
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.favorite_outline,
                                  color: AppColors.primary,
                                  size: 28.0,
                                ),
                                AppSpacing.gapMd,
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Target Blood Group: ${request.bloodGroup}',
                                        style: AppTypography.bodyMd.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        'Your blood group is ${user.bloodGroup}. You are compatible and able to save this patient.',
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
                        ),
                        AppSpacing.gapLg,

                        // Card 3: Map / Location visualizer
                        AppSection(
                          title: 'Location & Map',
                          child: GestureDetector(
                            onTap: () =>
                                _openMapDirections(context, request, donorLoc),
                            child: AppCard(
                              padding: EdgeInsets.zero,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (hospitalLoc != null)
                                    ClipRRect(
                                      borderRadius: const BorderRadius.only(
                                        topLeft: Radius.circular(
                                          AppSpacing.radiusLg,
                                        ),
                                        topRight: Radius.circular(
                                          AppSpacing.radiusLg,
                                        ),
                                      ),
                                      child: Image.network(
                                        'https://static-maps.yandex.ru/1.x/?ll=${hospitalLoc.longitude},${hospitalLoc.latitude}&z=14&l=map&size=450,150&pt=${hospitalLoc.longitude},${hospitalLoc.latitude},pm2rdl',
                                        height: 140.0,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                        errorBuilder:
                                            (context, error, stackTrace) {
                                              return Container(
                                                height: 140.0,
                                                color: isDark
                                                    ? AppColors.darkOutline
                                                    : AppColors.outline,
                                                child: const Center(
                                                  child: Icon(
                                                    Icons.map_outlined,
                                                    size: 48.0,
                                                    color:
                                                        AppColors.textSecondary,
                                                  ),
                                                ),
                                              );
                                            },
                                        loadingBuilder:
                                            (context, child, loadingProgress) {
                                              if (loadingProgress == null)
                                                return child;
                                              return Container(
                                                height: 140.0,
                                                color: isDark
                                                    ? AppColors.darkOutline
                                                    : AppColors.outline,
                                                child: const Center(
                                                  child:
                                                      CircularProgressIndicator(),
                                                ),
                                              );
                                            },
                                      ),
                                    )
                                  else
                                    Container(
                                      height: 140.0,
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? AppColors.darkOutline
                                            : AppColors.outline,
                                        borderRadius: const BorderRadius.only(
                                          topLeft: Radius.circular(
                                            AppSpacing.radiusLg,
                                          ),
                                          topRight: Radius.circular(
                                            AppSpacing.radiusLg,
                                          ),
                                        ),
                                      ),
                                      child: const Center(
                                        child: Icon(
                                          Icons.map_outlined,
                                          size: 48.0,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.all(
                                      AppSpacing.md,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.location_on_outlined,
                                              color: AppColors.primary,
                                            ),
                                            AppSpacing.gapSm,
                                            Expanded(
                                              child: Text(
                                                request.hospital,
                                                style: AppTypography.bodySm
                                                    .copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (distance != null) ...[
                                          AppSpacing.gapSm,
                                          Row(
                                            children: [
                                              const Icon(
                                                Icons.directions_car_outlined,
                                                color: AppColors.success,
                                                size: 18.0,
                                              ),
                                              AppSpacing.gapSm,
                                              Text(
                                                'Approximately ${distance.toStringAsFixed(1)} km away from you',
                                                style: AppTypography.caption
                                                    .copyWith(
                                                      color: AppColors.success,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ],
                                        AppSpacing.gapSm,
                                        Text(
                                          'Tap map to navigate using Google Maps',
                                          style: AppTypography.caption.copyWith(
                                            color: isDark
                                                ? AppColors.darkTextSecondary
                                                : AppColors.textSecondary,
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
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

                // Button commit actions
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: hasResponded
                      ? _buildMovementPanel(context, request, user.uid, isDark)
                      : (request.status == RequestStatus.fulfilled ||
                            request.status == RequestStatus.cancelled)
                      ? Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: request.status == RequestStatus.fulfilled
                                ? (isDark
                                      ? AppColors.success.withValues(
                                          alpha: 0.15,
                                        )
                                      : AppColors.successSurface)
                                : (isDark
                                      ? AppColors.darkOutline
                                      : AppColors.surfaceVariant),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusLg,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                request.status == RequestStatus.fulfilled
                                    ? Icons.check_circle_outline
                                    : Icons.cancel_outlined,
                                color: request.status == RequestStatus.fulfilled
                                    ? AppColors.success
                                    : AppColors.textSecondary,
                              ),
                              AppSpacing.gapSm,
                              Expanded(
                                child: Text(
                                  request.status == RequestStatus.fulfilled
                                      ? 'This blood request has been fulfilled. Thank you for your support!'
                                      : 'This blood request was cancelled by the hospital.',
                                  style: AppTypography.bodySm.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color:
                                        request.status ==
                                            RequestStatus.fulfilled
                                        ? AppColors.success
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : !isEligible
                      ? Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.darkOutline
                                : AppColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusLg,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.info_outline,
                                color: AppColors.textSecondary,
                              ),
                              AppSpacing.gapSm,
                              Expanded(
                                child: Text(
                                  inCooldown
                                      ? 'You are currently in recovery cooldown and cannot donate.'
                                      : 'You are temporarily deferred from donating.',
                                  style: AppTypography.bodySm.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : AppButton(
                          label: 'Respond to Request',
                          onPressed: () =>
                              _respond(context, request.id, user.uid),
                          isLoading: requestProvider.isLoading,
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
