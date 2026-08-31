// ============================================================================
// lib/providers/donor_provider.dart
//
// Manages the current donor's profile data (DonorModel).
// Works alongside AuthProvider — AuthProvider holds the UserModel,
// this provider holds the matching DonorModel.
//
// The donor profile screen, eligibility banner, and availability toggle
// all read from this provider.
// ============================================================================

import 'dart:async';
import 'dart:io';
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/services/donor_service.dart';
import 'package:bloodlink/services/eligibility_service.dart';
import 'package:bloodlink/services/user_service.dart';

/// Manages the logged-in donor's profile and eligibility.
class DonorProvider extends ChangeNotifier {
  final DonorService _donorService;
  final UserService _userService;
  final EligibilityService _eligibilityService;

  DonorModel? _donor;
  ViewState _state = ViewState.idle;
  String? _errorMessage;

  StreamSubscription<DonorModel?>? _donorSub;

  DonorProvider(
    this._donorService,
    this._userService,
    this._eligibilityService,
  );

  // ── Getters ───────────────────────────────────────────────────────────────

  DonorModel? get donor => _donor;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == ViewState.loading;

  bool get isEligible => _donor?.isEligible ?? false;
  bool get isAvailable => _donor?.availableToDonate ?? false;
  String? get ineligibilityReason => _donor?.ineligibilityReason;

  // ── Stream subscription ───────────────────────────────────────────────────

  /// Starts listening to the donor's Firestore document.
  ///
  /// Call this from the root widget once the user is confirmed as a donor.
  /// Cancel by calling [stopListening] on logout.
  void startListening(String uid) {
    _donorSub?.cancel();
    _donorSub = _donorService.streamDonor(uid).listen(
      (donor) {
        _donor = donor;
        _setState(ViewState.success);
      },
      onError: (e) => _setError('Could not load donor profile.'),
    );
  }

  /// Cancels the Firestore stream. Call on logout.
  void stopListening() {
    _donorSub?.cancel();
    _donor = null;
    _setState(ViewState.idle);
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  /// Toggles the donor's availability flag.
  ///
  /// This is the switch donors flip to say "I am willing to donate today."
  /// It does NOT affect eligibility — that is computed separately.
  Future<void> setAvailability(String uid, bool available) async {
    _clearError();
    try {
      await _donorService.setAvailability(uid, available);
      // Optimistic update — the stream will confirm shortly
      if (_donor != null) {
        _donor = _donor!.copyWith(availableToDonate: available);
        notifyListeners();
      }
    } on AppException catch (e) {
      _setError(e.message);
    } catch (_) {
      _setError('Could not update availability. Please try again.');
    }
  }

  /// Saves an updated donor profile and recomputes eligibility.
  Future<bool> updateProfile({
    required UserModel user,
    required DonorModel updatedDonor,
  }) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      // Recompute eligibility with the new profile values
      final eligibility = _eligibilityService.check(
        user: user,
        donor: updatedDonor,
      );

      final finalDonor = updatedDonor.copyWith(
        isEligible: eligibility.isEligible,
        ineligibilityReason: eligibility.reason,
        updatedAt: DateTime.now(),
      );

      await _donorService.updateDonor(finalDonor);
      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Profile update failed. Please try again.');
      return false;
    }
  }

  /// Updates the donor's GPS location and address.
  Future<void> updateLocation(
    String uid,
    GeoPoint location,
    String address,
  ) async {
    _clearError();
    try {
      await _donorService.updateLocation(uid, location, address);
    } on AppException catch (e) {
      _setError(e.message);
    } catch (_) {
      _setError('Location update failed.');
    }
  }

  /// Uploads a new profile photo and updates the user document.
  Future<bool> updateProfilePhoto(String uid, File image) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      await _userService.updateProfilePhoto(uid, image);
      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Photo upload failed. Please try again.');
      return false;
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
    _donorSub?.cancel();
    super.dispose();
  }
}
