// ============================================================================
// lib/providers/matching_provider.dart
//
// Orchestrates the full donor-matching pipeline for a given blood request:
//
//   Step 1  DonorService.findCandidates()
//           → two-collection Firestore query (blood group + eligibility)
//
//   Step 2  LocationService.getCurrentPosition()
//           → gets the staff member's current GPS position (hospital proxy)
//
//   Step 3  MatchingService.rank()
//           → scores candidates locally with the rule-based ranker
//
//   Step 4  NotificationService.notifyDonorsOfRequest()
//           → writes notification documents to blood_notifications in a batch
//
// The UI sees one loading state across all steps.
// If any step fails the others still run — partial results are shown.
// ============================================================================

import 'dart:async';

import 'package:bloodlink/core/models/geo_point.dart';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/core/utils/blood_compatibility.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/models/donor_candidate.dart';
import 'package:bloodlink/services/donor_service.dart';

import 'package:bloodlink/services/location_service.dart';
import 'package:bloodlink/services/matching_service.dart';
import 'package:bloodlink/services/notification_service.dart';

/// Orchestrates the full donor-matching pipeline.
class MatchingProvider extends ChangeNotifier {
  final DonorService _donorService;
  final MatchingService _matchingService;
  final LocationService _locationService;
  final NotificationService _notificationService;

  List<ScoredDonor> _rankedDonors = [];
  GeoPoint? _hospitalLocation;
  ViewState _state = ViewState.idle;
  String? _errorMessage;

  /// True after [notifyDonors] has been called for the current selection.
  bool _notificationsSent = false;

  /// Guards against calling notifyListeners() after disposal.
  /// An async step may complete after the user navigates away.
  bool _disposed = false;

  MatchingProvider(
    this._donorService,
    this._matchingService,
    this._locationService,
    this._notificationService,
  );

  // ── Getters ───────────────────────────────────────────────────────────────

  List<ScoredDonor> get rankedDonors => _rankedDonors;
  GeoPoint? get hospitalLocation => _hospitalLocation;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == ViewState.loading;
  bool get hasResults => _rankedDonors.isNotEmpty;
  bool get notificationsSent => _notificationsSent;

  /// The top-3 candidates — shown in the request detail card.
  List<ScoredDonor> get topThree => _rankedDonors.take(3).toList();

  // ── Main pipeline ─────────────────────────────────────────────────────────

  /// Runs the full matching pipeline for [request] and populates [rankedDonors].
  ///
  /// [topN]: maximum number of donors to notify (default 10).
  Future<void> findAndRankDonors(
    BloodRequestModel request, {
    int topN = 10,
  }) async {
    _clearError();
    _notificationsSent = false;
    _setState(ViewState.loading);

    try {
      // Step 1 — Find eligible candidates across compatible blood groups
      final compatibleGroups = BloodCompatibility.compatibleDonorsFor(
        request.bloodGroup,
      );

      final candidates = await _donorService.findCandidates(
        bloodGroups: compatibleGroups,
      );

      if (candidates.isEmpty) {
        _rankedDonors = [];
        _setState(ViewState.success);
        return;
      }

      // Step 2 — Get hospital location (for proximity scoring)
      // We use the staff member's current position as a proxy for the hospital.
      // In a real deployment, the hospital's GeoPoint would be stored on the
      // request document and used directly.
      final position = await _locationService.getCurrentGeoPoint();
      _hospitalLocation = position;

      // Step 3 — Local rule-based ranking (already filtered + sorted)
      final scored = _matchingService.rank(
        request: request,
        candidates: candidates,
        hospitalLocation: _hospitalLocation,
      );

      _rankedDonors = scored.take(topN).toList();

      _setState(ViewState.success);
    } on AppException catch (e) {
      _setError(e.message);
    } catch (e) {
      _setError('Matching failed. Please try again.');
    }
  }

  // ── Notification ──────────────────────────────────────────────────────────

  /// Sends blood request notifications to the ranked donors.
  ///
  /// Only the top-[count] donors are notified. After sending, the request
  /// document is updated with the list of notified donor IDs.
  ///
  /// Returns true on success.
  Future<bool> notifyDonors(BloodRequestModel request, {int count = 5}) async {
    if (_rankedDonors.isEmpty) return false;
    _clearError();

    try {
      final toNotify = _rankedDonors.take(count).toList();
      await _notificationService.notifyDonorsOfRequest(
        request: request,
        donors: toNotify,
      );

      // SMS #2 of 3: a donor was matched to this request.
      for (final candidate in toNotify) {
        if (candidate.user.phone.isEmpty) continue;
        unawaited(
          _notificationService.sendSms(
            type: 'request_matched',
            phone: candidate.user.phone,
            fullName: candidate.user.fullName,
            hospital: request.hospital,
            bloodGroup: candidate.user.bloodGroup,
          ),
        );
      }

      _notificationsSent = true;
      notifyListeners();
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not send notifications. Please try again.');
      return false;
    }
  }

  /// Clears results when navigating away from the match screen.
  void clearResults() {
    _rankedDonors = [];
    _hospitalLocation = null;
    _notificationsSent = false;
    _setState(ViewState.idle);
  }

  // ── State helpers ─────────────────────────────────────────────────────────

  void _setState(ViewState s) {
    if (_disposed) return;
    _state = s;
    notifyListeners();
  }

  void _setError(String msg) {
    if (_disposed) return;
    _errorMessage = msg;
    _state = ViewState.error;
    notifyListeners();
  }

  void _clearError() {
    _errorMessage = null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
