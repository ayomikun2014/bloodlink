// ============================================================================
// lib/services/notification_service.dart
//
// In-app notifications (blood_notifications table) + FCM setup + local banners.
//
// ── HOW A PHONE ACTUALLY BUZZES NOW ─────────────────────────────────────────
//   Inserting a row into blood_notifications does TWO things:
//
//     1. It appears in the recipient's in-app inbox, via the realtime stream.
//     2. The on_notification_created database trigger calls the send-push Edge
//        Function, which looks up the recipient's FCM token and dispatches a
//        real push through FCM — so the device buzzes even with the app closed.
//
//   Step 2 replaces the onNotificationCreated Cloud Function. The trigger uses
//   pg_net, which is asynchronous: the INSERT commits immediately and the push
//   goes out in the background, so a slow or failing FCM call can never block
//   or roll back writing the notification to the inbox.
//
//   This file therefore only ever writes rows. It never calls FCM itself —
//   doing that from the client would mean shipping a server key in the app.
// ============================================================================

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:uuid/uuid.dart';

import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/models/donor_candidate.dart';
import 'package:bloodlink/models/notification_model.dart';
import 'package:bloodlink/services/auth_service.dart';
import 'package:bloodlink/services/supabase_service.dart';

/// Manages in-app notifications, FCM token lifecycle, and local banners.
class NotificationService extends SupabaseService {
  final AuthService _authService;
  final FlutterLocalNotificationsPlugin _localNotifications;
  final Uuid _uuid;

  /// Callback invoked when the user taps a notification while the app is open
  /// or in the background. The payload is the notification's [data] map.
  Function(Map<String, dynamic> payload)? onNotificationTapped;

  bool _isInitialized = false;

  NotificationService(this._authService)
    : _localNotifications = FlutterLocalNotificationsPlugin(),
      _uuid = const Uuid();

  // ── Initialisation ────────────────────────────────────────────────────────

  /// Must be called once at app startup or when a session starts.
  ///
  /// - Requests notification permission from the OS
  /// - Gets and saves the FCM token
  /// - Sets up the local notification plugin (for foreground banners)
  /// - Listens for token refreshes
  Future<void> init({String? currentFcmToken}) async {
    try {
      if (_isInitialized) {
        // Already initialised, but the session may have changed — resync the
        // token only if it actually differs, to avoid a pointless write.
        final token = await _tokenOrNull();
        final uid = currentUid;
        if (token != null && uid != null && token != currentFcmToken) {
          await _authService.saveFcmToken(uid, token);
        }
        return;
      }
      _isInitialized = true;

      // 1. Request OS notification permission. Bounded, but generously — this
      // one genuinely waits on a person reading a permission prompt, unlike
      // getToken() below. Only a truly stuck browser call should trip it.
      try {
        await messaging
            .requestPermission(alert: true, badge: true, sound: true)
            .timeout(const Duration(seconds: 20));
      } catch (e) {
        debugPrint(
          'NotificationService: permission request did not complete ($e); continuing.',
        );
      }

      // 2. Get the FCM token and save it only if different
      final token = await _tokenOrNull();
      final uid = currentUid;
      if (token != null && uid != null && token != currentFcmToken) {
        await _authService.saveFcmToken(uid, token);
      }

      // 3. Refresh the token whenever FCM rotates it
      messaging.onTokenRefresh.listen((newToken) async {
        final currentUser = currentUid;
        if (currentUser != null) {
          try {
            await _authService.saveFcmToken(currentUser, newToken);
          } catch (e) {
            debugPrint('Failed to save refreshed FCM token: $e');
          }
        }
      });

      // 4. Initialise flutter_local_notifications for foreground display
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const darwinSettings = DarwinInitializationSettings();
      await _localNotifications.initialize(
        const InitializationSettings(
          android: androidSettings,
          iOS: darwinSettings,
        ),
        onDidReceiveNotificationResponse: (details) {
          if (details.payload != null && onNotificationTapped != null) {
            try {
              final payload = Uri.splitQueryString(details.payload!);
              onNotificationTapped!(payload);
            } catch (_) {}
          }
        },
      );

      // 5. Handle FCM messages while the app is in the foreground.
      // Android suppresses the system tray banner for foreground messages, so
      // we draw our own — otherwise a nurse with the app open would see nothing.
      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        await _showLocalBanner(
          title: message.notification?.title ?? 'BloodLink',
          body: message.notification?.body ?? '',
          payload: message.data,
        );
      });

      // 6. Handle a notification tap when the app was in the background
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        onNotificationTapped?.call(message.data);
      });
    } catch (e) {
      debugPrint('NotificationService initialization failed: $e');
    }
  }

  /// FCM's `getToken()` — bounded.
  ///
  /// On web, a service worker that failed to register once (missing
  /// `firebase-messaging-sw.js`, wrong MIME type, browser cache holding the
  /// bad registration) does not reliably make later `getToken()` calls throw.
  /// The underlying JS promise can simply never settle. That is what left
  /// registration stuck on its very first await with no error and no timeout
  /// in the console — the loading state had nothing to end it. Push
  /// registration must never be able to block sign-up, sign-in, or anything
  /// else in the app.
  Future<String?> _tokenOrNull() async {
    try {
      return await messaging.getToken().timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint(
        'NotificationService: FCM token unavailable ($e); continuing without it.',
      );
      return null;
    }
  }

  // ── Local banner display ──────────────────────────────────────────────────

  Future<void> _showLocalBanner({
    required String title,
    required String body,
    Map<String, dynamic>? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'bloodlink_channel',
      'BloodLink Alerts',
      channelDescription: 'Urgent blood request notifications',
      importance: Importance.high,
      priority: Priority.high,
    );
    const iosDetails = DarwinNotificationDetails();

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      const NotificationDetails(android: androidDetails, iOS: iosDetails),
      payload: payload?.entries.map((e) => '${e.key}=${e.value}').join('&'),
    );
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Writes a single notification row.
  ///
  /// This puts it in the recipient's in-app inbox AND (via the database
  /// trigger) sends them a push notification.
  Future<void> send({
    required String userId,
    required String title,
    required String body,
    required NotificationType type,
    Map<String, dynamic>? data,
  }) async {
    try {
      final notification = NotificationModel(
        id: _uuid.v4(),
        userId: userId,
        title: title,
        body: body,
        type: type,
        data: data ?? {},
        isRead: false,
        createdAt: DateTime.now(),
      );
      await db.from(DbTables.notifications).insert(notification.toMap());
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Writes notifications to multiple recipients in a single insert.
  ///
  /// The 499-per-batch chunking this used to do is gone — it existed only
  /// because a Firestore batch is capped at 500 operations. A Postgres
  /// multi-row insert has no such limit and is one round trip.
  Future<void> sendBulk({
    required List<String> userIds,
    required String title,
    required String body,
    required NotificationType type,
    Map<String, dynamic>? data,
  }) async {
    if (userIds.isEmpty) return;
    try {
      final now = DateTime.now();
      final rows = userIds
          .map(
            (uid) => NotificationModel(
              id: _uuid.v4(),
              userId: uid,
              title: title,
              body: body,
              type: type,
              data: data ?? {},
              isRead: false,
              createdAt: now,
            ).toMap(),
          )
          .toList();

      await db.from(DbTables.notifications).insert(rows);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Notifies the staff member who raised [requestId].
  ///
  /// Goes through the notify_request_owner RPC rather than a direct insert
  /// because a donor cannot write a notification addressed to someone else —
  /// RLS forbids it, and the direct-insert version of this failed silently for
  /// every donor commitment and movement update. See the function's comment in
  /// schema.sql (4.16) for the full story.
  ///
  /// Also targets ONLY that request's owner, where the previous
  /// sendToRole(staff) sprayed every staff account in the system.
  Future<void> notifyRequestOwner({
    required String requestId,
    required String title,
    required String body,
    NotificationType type = NotificationType.system,
    Map<String, dynamic>? data,
  }) async {
    try {
      await db.rpc(
        DbTables.rpcNotifyRequestOwner,
        params: {
          'p_request_id': requestId,
          'p_title': title,
          'p_body': body,
          'p_type': type.value,
          'p_data': data ?? <String, dynamic>{},
        },
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Dispatches a notification to all users matching a specific [UserRole].
  /// Useful for notifying all admins or staff when events occur.
  ///
  /// ⚠️  Only usable by staff/admin callers: RLS lets a donor select neither
  ///     other users' rows nor insert notifications addressed to them, so this
  ///     silently no-ops when a donor calls it. Donor → staff messaging must go
  ///     through [notifyRequestOwner].
  Future<void> sendToRole({
    required UserRole role,
    required String title,
    required String body,
    required NotificationType type,
    Map<String, dynamic>? data,
  }) async {
    try {
      final rows = await db
          .from(DbTables.users)
          .select(DbTables.uidKey)
          .eq('role', role.value);

      final uids = rows.map((r) => '${r[DbTables.uidKey]}').toList();
      if (uids.isEmpty) return;

      await sendBulk(
        userIds: uids,
        title: title,
        body: body,
        type: type,
        data: data,
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Sends one of BloodLink's three transactional SMS alerts via the send-sms
  /// Edge Function (EbulkSMS) — a real text message, separate from in-app
  /// notification rows. [type] is one of:
  ///   'account_approved' — admin approved/verified this account
  ///   'request_matched'  — this donor was matched to a request
  ///   'donor_approved'   — staff approved this donor's commitment
  Future<void> sendSms({
    required String type,
    required String phone,
    required String fullName,
    String? hospital,
    String? bloodGroup,
  }) async {
    try {
      final res = await db.functions.invoke(
        'send-sms',
        body: {
          'type': type,
          'phone': phone,
          'fullName': fullName,
          'hospital': ?hospital,
          'bloodGroup': ?bloodGroup,
        },
      );
      debugPrint('SMS ($type) dispatch to $phone: ${res.data}');
    } catch (e) {
      debugPrint('SMS ($type) dispatch failed silently: $e');
    }
  }

  /// Sends blood request notifications to a ranked list of donors.
  ///
  /// Uses [NotificationModel.bloodRequest] to build a well-worded alert, and
  /// records which donors were notified on the request row — both inside one
  /// transaction, so the request can never claim it notified donors who were
  /// not actually written a notification.
  Future<void> notifyDonorsOfRequest({
    required BloodRequestModel request,
    required List<ScoredDonor> donors,
  }) async {
    if (donors.isEmpty) return;

    try {
      final notifiedIds = <String>[];
      final rows = <Map<String, dynamic>>[];

      for (final scored in donors) {
        rows.add(
          NotificationModel.bloodRequest(
            id: _uuid.v4(),
            userId: scored.uid,
            request: request,
          ).toMap(),
        );
        notifiedIds.add(scored.uid);
      }

      await db.rpc(
        DbTables.rpcNotifyDonorsOfRequest,
        params: {
          'p_notifications': rows,
          'p_request_id': request.id,
          'p_donor_ids': notifiedIds,
        },
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Streams & reads ───────────────────────────────────────────────────────

  /// Real-time stream of notifications for a user, newest first.
  Stream<List<NotificationModel>> streamForUser(String uid) => streamList(
    db
        .from(DbTables.notifications)
        .stream(primaryKey: [DbTables.idKey])
        .eq('userId', uid)
        .order('createdAt', ascending: false),
    NotificationModel.fromMap,
  );

  /// Real-time count of unread notifications (for the badge).
  ///
  /// Streams the user's own notifications and counts unread ones in Dart: the
  /// stream is already filtered to one user, and a second server-side filter is
  /// not available, so the row set is the same one streamForUser uses.
  Stream<int> streamUnreadCount(String uid) {
    return db
        .from(DbTables.notifications)
        .stream(primaryKey: [DbTables.idKey])
        .eq('userId', uid)
        .map((rows) => rows.where((r) => r['isRead'] != true).length);
  }

  /// Marks a single notification as read.
  ///
  /// Filters on [uid] as well as the row id. The RLS update policy already
  /// restricts this to the caller's own rows, but this method used to accept
  /// `uid` and then never use it — leaving RLS as the *only* thing standing
  /// between a wrong id and writing to someone else's notification.
  Future<void> markAsRead(String uid, String id) async {
    try {
      await db
          .from(DbTables.notifications)
          .update({'isRead': true})
          .eq(DbTables.idKey, id)
          .eq('userId', uid);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Marks all of a user's unread notifications as read.
  ///
  /// One UPDATE ... WHERE replaces the old fetch-then-batch-write round trip.
  Future<void> markAllAsRead(String uid) async {
    try {
      await db
          .from(DbTables.notifications)
          .update({'isRead': true})
          .eq('userId', uid)
          .eq('isRead', false);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Deletes all notifications for a user.
  Future<void> clearAllNotifications(String uid) async {
    try {
      await db.from(DbTables.notifications).delete().eq('userId', uid);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }
}
