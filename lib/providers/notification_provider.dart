// ============================================================================
// lib/providers/notification_provider.dart
//
// Manages the in-app notification inbox and unread badge count.
//
// Two separate streams are used:
//   - _notifications: full list for the NotificationScreen inbox
//   - _unreadCount: lightweight count query for the badge on the nav bar
//
// Using a count query for the badge avoids downloading all notification
// documents just to count them. This is an important optimisation when
// a donor has hundreds of old notifications.
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/notification_model.dart';
import 'package:bloodlink/services/notification_service.dart';

/// Manages in-app notification data and unread badge count.
class NotificationProvider extends ChangeNotifier {
  final NotificationService _notificationService;

  List<NotificationModel> _notifications = [];
  int _unreadCount = 0;
  ViewState _state = ViewState.idle;
  String? _errorMessage;

  StreamSubscription<List<NotificationModel>>? _notifSub;
  StreamSubscription<int>? _countSub;
  String? _currentUid;

  NotificationProvider(this._notificationService);

  // ── Getters ───────────────────────────────────────────────────────────────

  List<NotificationModel> get notifications => List.unmodifiable(_notifications);
  int get unreadCount => _unreadCount;
  bool get hasUnread => _unreadCount > 0;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == ViewState.loading;

  /// Unread count capped at 99 — the badge displays '99+' beyond this.
  int get badgeCount => _unreadCount.clamp(0, 99);

  // ── Streams ───────────────────────────────────────────────────────────────

  /// Starts listening to the notification inbox and unread count.
  ///
  /// Call once the user is confirmed signed-in.
  void startListening(String uid) {
    _currentUid = uid;
    // Stream 1: full notification list (for the inbox screen)
    _notifSub?.cancel();
    _notifSub = _notificationService.streamForUser(uid).listen(
      (notifications) {
        _notifications = notifications;
        _setState(ViewState.success);
      },
      onError: (_) => _setError('Could not load notifications.'),
    );

    // Stream 2: unread count (for the badge)
    _countSub?.cancel();
    _countSub = _notificationService.streamUnreadCount(uid).listen(
      (count) {
        _unreadCount = count;
        notifyListeners();
      },
      onError: (_) {}, // Badge failure is non-fatal
    );
  }

  void stopListening() {
    _notifSub?.cancel();
    _countSub?.cancel();
    _currentUid = null;
    _notifications = [];
    _unreadCount = 0;
    _setState(ViewState.idle);
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  /// Marks a single notification as read.
  Future<void> markAsRead(String notificationId) async {
    final uid = _currentUid;
    if (uid == null) return;
    try {
      await _notificationService.markAsRead(uid, notificationId);
      // Optimistic update — update the local list immediately
      final idx = _notifications.indexWhere((n) => n.id == notificationId);
      if (idx != -1 && !_notifications[idx].isRead) {
        _notifications[idx] = _notifications[idx].copyWith(isRead: true);
        _unreadCount = (_unreadCount - 1).clamp(0, 9999);
        notifyListeners();
      }
    } on AppException catch (e) {
      _setError(e.message);
    } catch (_) {
      // Non-fatal — the Firestore stream will correct state shortly
    }
  }

  /// Marks all of the user's unread notifications as read.
  Future<void> markAllAsRead(String uid) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      await _notificationService.markAllAsRead(uid);
      // Optimistic update
      _notifications = _notifications
          .map((n) => n.copyWith(isRead: true))
          .toList();
      _unreadCount = 0;
      _setState(ViewState.success);
    } on AppException catch (e) {
      _setError(e.message);
    } catch (_) {
      _setError('Could not mark all as read. Please try again.');
    }
  }

  /// Deletes all of the user's notifications.
  Future<void> clearAll(String uid) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      await _notificationService.clearAllNotifications(uid);
      // Optimistic update
      _notifications = [];
      _unreadCount = 0;
      _setState(ViewState.success);
    } on AppException catch (e) {
      _setError(e.message);
    } catch (_) {
      _setError('Could not clear notifications. Please try again.');
    }
  }

  /// Sends a notification to a single user (staff/admin only).
  Future<bool> sendNotification({
    required String userId,
    required String title,
    required String body,
    required NotificationType type,
    Map<String, dynamic>? data,
  }) async {
    _clearError();
    try {
      await _notificationService.send(
        userId: userId,
        title: title,
        body: body,
        type: type,
        data: data,
      );
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not send notification.');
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
    _notifSub?.cancel();
    _countSub?.cancel();
    super.dispose();
  }
}
