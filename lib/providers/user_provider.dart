// ============================================================================
// lib/providers/user_provider.dart
//
// Manages profiles and details of other users for staff/admin views.
// Handles profile updates, search filtering, and toggling user active status.
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/services/user_service.dart';
import 'package:bloodlink/services/notification_service.dart';

/// Manages users list and user actions for staff/admin views.
class UserProvider extends ChangeNotifier {
  final UserService _userService;
  final NotificationService _notificationService;

  List<UserModel> _users = [];
  ViewState _state = ViewState.idle;
  String? _errorMessage;

  StreamSubscription<List<UserModel>>? _usersSub;

  UserProvider(this._userService, this._notificationService);

  // ── Getters ───────────────────────────────────────────────────────────────

  List<UserModel> get users => _users;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == ViewState.loading;

  // ── Streams ───────────────────────────────────────────────────────────────

  /// Streams all users in real-time.
  void startAllUsersStream() {
    _usersSub?.cancel();
    _setState(ViewState.loading);
    _usersSub = _userService.streamAllUsers().listen((users) {
      // Check for expired scheduled tests and automatically cancel them in Firestore
      final now = DateTime.now();
      for (final user in users) {
        if (user.verificationStatus == 'scheduled' &&
            user.scheduledTestDate != null &&
            user.scheduledTestDate!.isBefore(now)) {
          _userService.cancelScheduledTest(user.uid);
        }
      }

      _users = users;
      _setState(ViewState.success);
    }, onError: (_) => _setError('Could not load user profiles.'));
  }

  void stopListening() {
    _usersSub?.cancel();
    _users = [];
    _setState(ViewState.idle);
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  /// Deactivates or activates a user.
  Future<bool> toggleUserActive(String uid, bool isActive) async {
    _clearError();
    try {
      await _userService.setActive(uid, isActive);
      // Optimistic update
      final index = _users.indexWhere((u) => u.uid == uid);
      if (index != -1) {
        _users[index] = _users[index].copyWith(isActive: isActive);
        notifyListeners();
      }
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not change user status.');
      return false;
    }
  }

  /// Schedules a blood test for a donor, including where and how to take it.
  Future<bool> scheduleBloodTest(
    String uid, {
    required DateTime date,
    required String hospital,
    required String address,
    required bool isPaid,
    String? cost,
    String? notes,
  }) async {
    _clearError();
    try {
      await _userService.scheduleBloodTest(
        uid,
        date: date,
        hospital: hospital,
        address: address,
        isPaid: isPaid,
        cost: cost,
        notes: notes,
      );
      // Optimistic update
      final index = _users.indexWhere((u) => u.uid == uid);
      if (index != -1) {
        _users[index] = _users[index].copyWith(
          verificationStatus: 'scheduled',
          scheduledTestDate: date,
          scheduledTestHospital: hospital,
          scheduledTestAddress: address,
          scheduledTestIsPaid: isPaid,
          scheduledTestCost: cost,
          scheduledTestNotes: notes,
        );
        notifyListeners();
      }
      // Trigger notification
      try {
        await _notificationService.send(
          userId: uid,
          title: 'Blood Test Scheduled! 📅',
          body:
              'Your test is scheduled at $hospital on ${date.toLocal().toString().substring(0, 16)}.',
          type: NotificationType.eligibility,
          data: {
            'scheduledTestHospital': hospital,
            'scheduledTestDate': date.toIso8601String(),
          },
        );
      } catch (e) {
        debugPrint('Error triggering test scheduled notification: $e');
      }
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not schedule blood test.');
      return false;
    }
  }

  /// Approves and verifies a donor's profile.
  Future<bool> verifyUser(String uid) async {
    _clearError();
    try {
      await _userService.verifyUser(uid);
      // Optimistic update
      final index = _users.indexWhere((u) => u.uid == uid);
      if (index != -1) {
        _users[index] = _users[index].copyWith(
          verificationStatus: 'verified',
          isActive: true,
          clearScheduledTest: true,
        );
        notifyListeners();
      }
      // Trigger notification
      try {
        await _notificationService.send(
          userId: uid,
          title: 'Account Approved & Verified! 🎉',
          body:
              'Your profile has been approved. You are now an active verified donor.',
          type: NotificationType.eligibility,
        );
      } catch (e) {
        debugPrint('Error triggering user verified notification: $e');
      }

      // SMS #1 of 3: fires only here, once an admin actually approves the
      // account — not at registration.
      final approvedUser = index != -1 ? _users[index] : null;
      if (approvedUser != null && approvedUser.phone.isNotEmpty) {
        unawaited(
          _notificationService.sendSms(
            type: 'account_approved',
            phone: approvedUser.phone,
            fullName: approvedUser.fullName,
          ),
        );
      }

      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not verify user.');
      return false;
    }
  }

  /// Cancels a scheduled blood test and reverts status to pending.
  Future<bool> cancelScheduledTest(String uid) async {
    _clearError();
    try {
      await _userService.cancelScheduledTest(uid);
      // Optimistic update
      final index = _users.indexWhere((u) => u.uid == uid);
      if (index != -1) {
        _users[index] = _users[index].copyWith(
          verificationStatus: 'pending',
          clearScheduledTest: true,
        );
        notifyListeners();
      }
      // Trigger notification
      try {
        await _notificationService.send(
          userId: uid,
          title: 'Blood Test Cancelled ❌',
          body: 'Your scheduled blood test has been cancelled.',
          type: NotificationType.system,
        );
      } catch (e) {
        debugPrint('Error triggering cancel test notification: $e');
      }
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not cancel scheduled test.');
      return false;
    }
  }

  /// Performs a search filter over user profiles.
  Future<void> search(String query) async {
    if (query.isEmpty) {
      startAllUsersStream();
      return;
    }
    _clearError();
    _setState(ViewState.loading);
    try {
      _usersSub?.cancel();
      _users = await _userService.searchUsers(query);
      _setState(ViewState.success);
    } on AppException catch (e) {
      _setError(e.message);
    } catch (_) {
      _setError('Failed to search user profiles.');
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
    _usersSub?.cancel();
    super.dispose();
  }
}
