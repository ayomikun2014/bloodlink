// ============================================================================
// lib/providers/request_provider.dart
//
// Manages blood request data for both the donor view (requests they can help
// with) and the staff view (all open requests).
//
// Two streams run in parallel:
//   - _openRequests: all pending + matched requests (staff dashboard)
//   - _donorRequests: only requests the logged-in donor's blood can help with
//     (donor home screen)
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/services/request_service.dart';
import 'package:bloodlink/services/notification_service.dart';

/// Manages blood request state for both donor and staff UIs.
class RequestProvider extends ChangeNotifier {
  final RequestService _requestService;
  final NotificationService _notificationService;

  List<BloodRequestModel> _openRequests = [];
  List<BloodRequestModel> _donorRequests = [];
  List<BloodRequestModel> _myRequests = [];
  List<BloodRequestModel> _allRequests = [];
  BloodRequestModel? _selectedRequest;
  ViewState _state = ViewState.idle;
  String? _errorMessage;

  StreamSubscription<List<BloodRequestModel>>? _openSub;
  StreamSubscription<List<BloodRequestModel>>? _donorSub;
  StreamSubscription<List<BloodRequestModel>>? _mySub;
  StreamSubscription<List<BloodRequestModel>>? _allSub;

  RequestProvider(this._requestService, this._notificationService);

  // ── Getters ───────────────────────────────────────────────────────────────

  List<BloodRequestModel> get openRequests => _openRequests;
  List<BloodRequestModel> get donorRequests => _donorRequests;
  List<BloodRequestModel> get myRequests => _myRequests;
  List<BloodRequestModel> get allRequests => _allRequests;
  BloodRequestModel? get selectedRequest => _selectedRequest;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == ViewState.loading;

  /// Emergency requests only (for the alert banner on the donor home screen).
  List<BloodRequestModel> get emergencyRequests => _donorRequests
      .where((r) => r.urgency == RequestUrgency.emergency)
      .toList();

  int get openCount => _openRequests
      .where(
        (r) =>
            r.status == RequestStatus.pending ||
            r.status == RequestStatus.matched,
      )
      .length;
  int get emergencyCount => _openRequests
      .where(
        (r) =>
            r.isEmergency &&
            (r.status == RequestStatus.pending ||
                r.status == RequestStatus.matched),
      )
      .length;

  // ── Streams ───────────────────────────────────────────────────────────────

  /// Streams all open requests — for the staff dashboard.
  void startOpenRequestsStream() {
    _openSub?.cancel();
    _openSub = _requestService.streamOpenRequests().listen((requests) {
      _openRequests = requests;
      _refreshSelected(requests);
      _setState(ViewState.success);
    }, onError: (_) => _setError('Could not load open requests.'));
  }

  /// Streams all requests — for the admin dashboard.
  void startAllRequestsStream() {
    _allSub?.cancel();
    _allSub = _requestService.streamAllRequests().listen((requests) {
      _allRequests = requests;
      _refreshSelected(requests);
      _setState(ViewState.success);
    }, onError: (_) => _setError('Could not load all requests.'));
  }

  /// Streams requests that this donor's blood group can help with.
  ///
  /// [donorBloodGroup]: the logged-in donor's blood group.
  void startDonorRequestsStream(String donorBloodGroup) {
    _donorSub?.cancel();
    _donorSub = _requestService.streamRequestsForDonor(donorBloodGroup).listen((
      requests,
    ) {
      _donorRequests = requests;
      _refreshSelected(requests);
      notifyListeners();
    }, onError: (_) => _setError('Could not load matching requests.'));
  }

  /// Streams requests created by a specific staff member (their request history).
  void startMyRequestsStream(String staffUid) {
    _mySub?.cancel();
    _mySub = _requestService.streamRequestsByRequester(staffUid).listen((
      requests,
    ) {
      _myRequests = requests;
      _refreshSelected(requests);
      notifyListeners();
    }, onError: (_) => _setError('Could not load your requests.'));
  }

  /// Keeps [selectedRequest] pointing at the freshest copy of its document,
  /// so detail/manage screens live-update (responder list, statuses, units).
  void _refreshSelected(List<BloodRequestModel> fromList) {
    if (_selectedRequest == null) return;
    for (final r in fromList) {
      if (r.id == _selectedRequest!.id) {
        _selectedRequest = r;
        return;
      }
    }
  }

  void stopListening() {
    _openSub?.cancel();
    _donorSub?.cancel();
    _mySub?.cancel();
    _allSub?.cancel();
    _openRequests = [];
    _donorRequests = [];
    _myRequests = [];
    _allRequests = [];
    _setState(ViewState.idle);
  }

  /// Stops only the "my requests" stream (admin staff-activity view), leaving
  /// [openRequests]/[donorRequests] — which other admin screens depend on —
  /// untouched.
  void stopMyRequestsStream() {
    _mySub?.cancel();
    _myRequests = [];
  }

  /// Sets the currently selected request for the detail screen.
  void selectRequest(BloodRequestModel request) {
    _selectedRequest = request;
    notifyListeners();
  }

  void clearSelection() {
    _selectedRequest = null;
    notifyListeners();
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  /// Creates a new blood request.
  ///
  /// Returns the new request's Firestore ID on success, null on failure.
  Future<String?> createRequest(BloodRequestModel request) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      final id = await _requestService.createRequest(request);
      _setState(ViewState.success);
      return id;
    } on AppException catch (e) {
      _setError(e.message);
      return null;
    } catch (_) {
      _setError('Could not create request. Please try again.');
      return null;
    }
  }

  /// Records that a donor is responding to a request.
  ///
  /// Uses a Firestore transaction to safely handle concurrent responses.
  Future<bool> respondToRequest(
    String requestId,
    String donorId, {
    String? donorName,
  }) async {
    _clearError();
    try {
      await _requestService.respondToRequest(requestId, donorId);
      // Notify the staff member who raised this request so they can approve
      // the commitment. Was sendToRole(staff), which RLS silently dropped for
      // donor callers — see NotificationService.notifyRequestOwner.
      try {
        await _notificationService.notifyRequestOwner(
          requestId: requestId,
          title: 'Donor Committed! 🚶‍♂️',
          body: donorName != null
              ? '$donorName has committed to your blood request. Review and approve them.'
              : 'A donor has committed to your blood request. Review and approve them.',
          type: NotificationType.request,
          data: {'requestId': requestId, 'donorId': donorId},
        );
      } catch (e) {
        debugPrint('Error triggering donor committed notification: $e');
      }
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not record your response. Please try again.');
      return false;
    }
  }

  /// Updates the donor's movement status on a request they committed to
  /// ('committed' → 'onMyWay' → 'arrived').
  Future<bool> updateDonorResponseStatus(
    String requestId,
    String donorId,
    String status, {
    String? donorName,
  }) async {
    _clearError();
    try {
      await _requestService.updateDonorResponseStatus(
        requestId,
        donorId,
        status,
      );

      // Trigger movement notification to staff
      try {
        final name = donorName ?? 'A donor';
        final String title;
        final String body;
        if (status == 'onMyWay') {
          title = 'Donor On The Way! 🚗';
          body = '$name is on their way to the hospital.';
        } else if (status == 'arrived') {
          title = 'Donor Arrived! 📍';
          body = '$name has arrived at the hospital.';
        } else {
          title = 'Donor Updated Status';
          body = '$name updated status to $status.';
        }

        await _notificationService.notifyRequestOwner(
          requestId: requestId,
          title: title,
          body: body,
          type: NotificationType.reminder,
          data: {'requestId': requestId, 'donorId': donorId, 'status': status},
        );
      } catch (e) {
        debugPrint('Error triggering status update notification: $e');
      }

      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not update your status. Please try again.');
      return false;
    }
  }

  /// Cancels a request.
  Future<bool> cancelRequest(String requestId) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      await _requestService.cancelRequest(requestId);
      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not cancel request. Please try again.');
      return false;
    }
  }

  /// Updates request status (staff/admin only).
  Future<bool> updateStatus(String requestId, RequestStatus status) async {
    _clearError();
    try {
      await _requestService.updateStatus(requestId, status);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Status update failed.');
      return false;
    }
  }

  Future<bool> approveDonorResponse(
    String requestId,
    String donorId, {
    String? donorPhone,
    String? donorName,
  }) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      await _requestService.approveDonorResponse(requestId, donorId);
      // Trigger notification
      try {
        await _notificationService.send(
          userId: donorId,
          title: 'Donation Appointment Confirmed! ❤️',
          body: 'Your commitment was approved by our team. Thank you!',
          type: NotificationType.eligibility,
          data: {'requestId': requestId},
        );
      } catch (e) {
        debugPrint('Error triggering donor response approved notification: $e');
      }

      // SMS #3 of 3: staff approved this donor's commitment.
      if (donorPhone != null && donorPhone.isNotEmpty) {
        unawaited(
          _notificationService.sendSms(
            type: 'donor_approved',
            phone: donorPhone,
            fullName: donorName ?? '',
            hospital: _selectedRequest?.id == requestId
                ? _selectedRequest?.hospital
                : null,
          ),
        );
      }

      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not approve responder. Please try again.');
      return false;
    }
  }

  Future<bool> declineDonorResponse(String requestId, String donorId) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      await _requestService.declineDonorResponse(requestId, donorId);
      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not decline responder. Please try again.');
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
    _openSub?.cancel();
    _donorSub?.cancel();
    _mySub?.cancel();
    _allSub?.cancel();
    super.dispose();
  }
}
