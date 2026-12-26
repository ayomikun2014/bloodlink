// ============================================================================
// lib/models/notification_model.dart
//
// Represents one in-app notification in blood_notifications.
//
// Inserting a row here does two things:
//   1. It appears in the recipient's in-app inbox via the realtime stream.
//   2. The on_notification_created database trigger fires the send-push Edge
//      Function, which delivers an actual push to the device through FCM.
//
// Step 2 is asynchronous — a slow or failing push can never block or roll back
// writing the notification to the inbox.
// ============================================================================

import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/core/utils/db_parse.dart';
import 'package:bloodlink/models/blood_request_model.dart';

/// An in-app notification sent to a donor or staff member.
///
/// Immutable — use [copyWith] to create modified copies.
class NotificationModel {
  final String id;

  /// UID of the recipient. Only this user's listener will pick it up.
  final String userId;

  final String title;
  final String body;
  final NotificationType type;

  /// Arbitrary payload — e.g. `{'requestId': 'abc123'}` for blood requests.
  final Map<String, dynamic> data;

  /// Marked true when the user taps the notification or views the inbox.
  final bool isRead;

  final DateTime createdAt;

  const NotificationModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.type,
    this.data = const {},
    this.isRead = false,
    required this.createdAt,
  });

  // ── Database ──────────────────────────────────────────────────────────────

  factory NotificationModel.fromMap(Map<String, dynamic> map, String id) {
    return NotificationModel(
      id: id,
      userId: map['userId'] as String? ?? map['user_id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      body: map['body'] as String? ?? '',
      type: NotificationType.fromString(map['type'] as String?),
      data: Db.jsonMap(map['data']),
      isRead: Db.boolOr(map['isRead'] ?? map['is_read'], false),
      createdAt: Db.dateOr(
        map['createdAt'] ?? map['created_at'],
        DateTime.now(),
      ),
    );
  }

  /// The row written to blood_notifications.
  ///
  /// Unlike the other models this INCLUDES `id`. Two reasons:
  ///   • the caller already generated the id (it was the Firestore doc ID), and
  ///     the model must stay consistent with the row it created;
  ///   • notifyDonorsOfRequest bulk-inserts through jsonb_populate_recordset,
  ///     which writes NULL for any column absent from the JSON rather than
  ///     falling back to the column default — so an omitted id would violate
  ///     the primary key instead of quietly auto-generating.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'title': title,
      'body': body,
      'type': type.value,
      'data': data,
      'isRead': isRead,
      'createdAt': Db.iso(createdAt),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  NotificationModel copyWith({
    String? userId,
    String? title,
    String? body,
    NotificationType? type,
    Map<String, dynamic>? data,
    bool? isRead,
    DateTime? createdAt,
  }) {
    return NotificationModel(
      id: id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      body: body ?? this.body,
      type: type ?? this.type,
      data: data ?? this.data,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  // ── Convenience getters ───────────────────────────────────────────────────

  /// Extracts the requestId from [data] payload, if present.
  String? get requestId => data['requestId'] as String?;

  /// Human-readable relative time (e.g. '5 min ago').
  String get timeAgo => DateHelper.timeAgo(createdAt);

  // ── Named factory constructors ────────────────────────────────────────────

  /// Builds a well-worded urgent blood request alert for a donor.
  ///
  /// Example output:
  ///   title: 'Urgent: O- blood needed'
  ///   body:  'A patient at Federal Medical Centre needs O- blood urgently.
  ///            Your blood group can help. Can you donate today?'
  factory NotificationModel.bloodRequest({
    required String id,
    required String userId,
    required BloodRequestModel request,
  }) {
    final urgencyLabel = request.isEmergency
        ? 'Emergency'
        : request.urgency.displayName;

    return NotificationModel(
      id: id,
      userId: userId,
      title: '$urgencyLabel: ${request.bloodGroup} blood needed',
      body:
          'A patient at ${request.hospital} urgently needs ${request.bloodGroup} blood. '
          'Your blood group can help. Can you donate today?',
      type: NotificationType.request,
      data: {'requestId': request.id},
      isRead: false,
      createdAt: DateTime.now(),
    );
  }

  /// Builds a reminder notification for a donor who is now eligible again.
  factory NotificationModel.eligibilityReminder({
    required String id,
    required String userId,
  }) {
    return NotificationModel(
      id: id,
      userId: userId,
      title: 'You can donate again!',
      body:
          'Your 90-day donation rest period is over. You are now eligible to '
          'donate blood. Open BloodLink to update your availability.',
      type: NotificationType.eligibility,
      isRead: false,
      createdAt: DateTime.now(),
    );
  }

  @override
  String toString() =>
      'NotificationModel(id: $id, type: ${type.value}, read: $isRead)';
}
