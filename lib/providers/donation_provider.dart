// ============================================================================
// lib/providers/donation_provider.dart
//
// Manages donation records for both the donor history screen and the
// staff "confirm donation" flow.
//
// The most important method here is recordDonation(), which triggers the
// 5-way atomic batch write in DonationService. Everything downstream
// (stock count, donor eligibility, request fulfilment) updates automatically
// because of Firestore real-time streams.
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/donation_model.dart';
import 'package:bloodlink/services/donation_service.dart';

/// Manages donation records for the donation history and confirmation flow.
class DonationProvider extends ChangeNotifier {
  final DonationService _donationService;

  List<DonationModel> _donations = [];
  ViewState _state = ViewState.idle;
  String? _errorMessage;

  /// The ID of the most recently recorded donation (used to navigate to
  /// the confirmation success screen).
  String? _lastDonationId;

  StreamSubscription<List<DonationModel>>? _donationsSub;

  DonationProvider(this._donationService);

  // ── Getters ───────────────────────────────────────────────────────────────

  List<DonationModel> get donations => _donations;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == ViewState.loading;
  String? get lastDonationId => _lastDonationId;

  int get totalDonations => _donations.length;

  /// The donor's most recent donation, if any.
  DonationModel? get latestDonation =>
      _donations.isEmpty ? null : _donations.first;

  // ── Streams ───────────────────────────────────────────────────────────────

  /// Streams donation history for a specific donor (donor history screen).
  void startDonorHistoryStream(String donorId) {
    _donationsSub?.cancel();
    _donationsSub = _donationService
        .streamDonationsByDonor(donorId)
        .listen(
      (donations) {
        _donations = donations;
        _setState(ViewState.success);
      },
      onError: (_) => _setError('Could not load donation history.'),
    );
  }

  /// Streams ALL donations (admin/staff panel).
  void startAllDonationsStream() {
    _donationsSub?.cancel();
    _donationsSub = _donationService.streamAllDonations().listen(
      (donations) {
        _donations = donations;
        _setState(ViewState.success);
      },
      onError: (_) => _setError('Could not load donation records.'),
    );
  }

  void stopListening() {
    _donationsSub?.cancel();
    _donations = [];
    _setState(ViewState.idle);
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  /// Records a completed donation via the 5-way atomic batch write.
  ///
  /// On success:
  ///   - The donation is saved to blood_donations
  ///   - A blood unit is created in blood_units
  ///   - The donor's lastDonationDate and totalDonations are updated
  ///   - Donor eligibility is recomputed (90-day cooldown restarts)
  ///   - If linked to a request, unitsFulfilled is incremented
  ///
  /// All five happen atomically — either all or nothing.
  ///
  /// Returns the new donation ID on success, null on failure.
  Future<String?> recordDonation({
    required DonationModel donation,
    required String storageLocation,
    UnitStatus status = UnitStatus.available,
    String? reserveReason,
  }) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      debugPrint('DonationProvider: Starting recordDonation for donor ${donation.donorId} with status ${status.value}');
      final id = await _donationService.recordDonation(
        donation: donation,
        storageLocation: storageLocation,
        status: status,
        reserveReason: reserveReason,
      );
      debugPrint('DonationProvider: recordDonation succeeded with ID: $id');
      _lastDonationId = id;
      _setState(ViewState.success);
      return id;
    } on AppException catch (e) {
      debugPrint('DonationProvider: AppException caught: ${e.message}');
      _setError(e.message);
      return null;
    } catch (e, stack) {
      debugPrint('DonationProvider: Generic error caught: $e\n$stack');
      _setError('Could not record donation: $e');
      return null;
    }
  }

  /// Returns donations within a date range — for analytics/reporting.
  Future<List<DonationModel>> getDonationsInRange(
    DateTime from,
    DateTime to,
  ) async {
    _clearError();
    try {
      return await _donationService.getDonationsInRange(from, to);
    } on AppException catch (e) {
      _setError(e.message);
      return [];
    } catch (_) {
      _setError('Could not load donation data.');
      return [];
    }
  }

  /// Returns total donations recorded this calendar month.
  Future<int> countThisMonth() async {
    try {
      return await _donationService.countDonationsThisMonth();
    } catch (_) {
      return 0; // Non-fatal — dashboard still renders with 0
    }
  }

  // ── State helpers ─────────────────────────────────────────────────────────

  void _setState(ViewState s) {
    _state = s;
    notifyListeners();
  }

  void _setError(String msg) {
    _errorMessage = msg;
    _state = ViewState.error;
    notifyListeners();
  }

  void _clearError() {
    _errorMessage = null;
  }

  @override
  void dispose() {
    _donationsSub?.cancel();
    super.dispose();
  }
}
