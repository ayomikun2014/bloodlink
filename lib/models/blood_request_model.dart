// ============================================================================
// lib/models/blood_request_model.dart
//
// Represents one blood request in the blood_requests table.
// Raised by staff on behalf of a patient who needs blood.
//
// The `compatibleDonorGroups` getter is the bridge between the request and
// the donor search — it derives which donor blood groups can help this patient
// using the BloodCompatibility table, so the query layer doesn't need to know
// about ABO/Rh rules.
// ============================================================================

import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:bloodlink/core/utils/blood_compatibility.dart';
import 'package:bloodlink/core/utils/db_parse.dart';

/// One donor's live response to a blood request.
///
/// Stored as an entry in the request row's `donorResponses` jsonb map,
/// keyed by donor uid — so every status change streams to the staff and
/// admin panels in real time along with the request itself.
class DonorResponse {
  /// 'committed' → 'onMyWay' → 'arrived'.
  final String status;

  /// When the donor first committed to this request.
  final DateTime respondedAt;

  /// When the donor last changed their movement status.
  final DateTime updatedAt;

  const DonorResponse({
    required this.status,
    required this.respondedAt,
    required this.updatedAt,
  });

  static const String statusCommitted = 'committed';
  static const String statusOnMyWay = 'onMyWay';
  static const String statusArrived = 'arrived';
  static const String statusApproved = 'approved';
  static const String statusDeclined = 'declined';

  /// Blood was actually collected from this donor and saved to inventory —
  /// set by record_donation(), the terminal state after 'arrived'.
  static const String statusFulfilled = 'fulfilled';

  factory DonorResponse.fromMap(Map<String, dynamic> map) {
    return DonorResponse(
      status: map['status'] as String? ?? statusCommitted,
      respondedAt: Db.dateOr(
        map['respondedAt'] ?? map['responded_at'],
        DateTime.now(),
      ),
      updatedAt: Db.dateOr(
        map['updatedAt'] ?? map['updated_at'],
        DateTime.now(),
      ),
    );
  }

  Map<String, dynamic> toMap() => {
    'status': status,
    'respondedAt': Db.iso(respondedAt),
    'updatedAt': Db.iso(updatedAt),
  };

  /// Human-readable label for the staff/admin panels.
  String get displayStatus {
    switch (status) {
      case statusOnMyWay:
        return 'On the way';
      case statusArrived:
        return 'Arrived';
      case statusApproved:
        return 'Approved';
      case statusDeclined:
        return 'Declined';
      case statusFulfilled:
        return 'Fulfilled';
      default:
        return 'Committed';
    }
  }
}

/// A request for blood, raised by hospital staff for a specific patient.
///
/// Immutable — use [copyWith] to create modified copies.
class BloodRequestModel {
  final String id;

  /// UID of the staff member who raised this request.
  final String requesterId;

  /// Denormalised requester name so the list view doesn't need a second read.
  final String requesterName;

  final String patientName;

  /// The blood group the PATIENT needs (not necessarily the donor's group).
  final String bloodGroup;

  final int unitsNeeded;

  /// How many units have been fulfilled so far.
  final int unitsFulfilled;

  final RequestUrgency urgency;
  final RequestStatus status;

  final String hospital;

  /// GPS coordinates of the hospital. Null if not provided.
  final GeoPoint? location;

  /// Clinical reason for the transfusion (e.g. 'Post-surgical anaemia').
  final String reason;

  /// UIDs of donors who have responded "I'm coming" to this request.
  final List<String> matchedDonorIds;

  /// Live per-donor response details keyed by donor uid
  /// (commitment time + movement status).
  final Map<String, DonorResponse> donorResponses;

  /// UIDs of donors who were sent a notification about this request.
  final List<String> notifiedDonorIds;

  /// One-sentence summary returned by the AI matching engine, shown to staff.
  final String? aiMatchSummary;

  final DateTime createdAt;

  /// Set when the request reaches [RequestStatus.fulfilled].
  final DateTime? fulfilledAt;

  const BloodRequestModel({
    required this.id,
    required this.requesterId,
    required this.requesterName,
    required this.patientName,
    required this.bloodGroup,
    required this.unitsNeeded,
    this.unitsFulfilled = 0,
    required this.urgency,
    this.status = RequestStatus.pending,
    required this.hospital,
    this.location,
    required this.reason,
    this.matchedDonorIds = const [],
    this.donorResponses = const {},
    this.notifiedDonorIds = const [],
    this.aiMatchSummary,
    required this.createdAt,
    this.fulfilledAt,
  });

  // ── Database ──────────────────────────────────────────────────────────────

  factory BloodRequestModel.fromMap(Map<String, dynamic> map, String id) {
    return BloodRequestModel(
      id: id,
      requesterId: map['requesterId'] as String? ??
          map['requester_id'] as String? ??
          '',
      requesterName: map['requesterName'] as String? ??
          map['requester_name'] as String? ??
          '',
      patientName: map['patientName'] as String? ??
          map['patient_name'] as String? ??
          '',
      bloodGroup: map['bloodGroup'] as String? ??
          map['blood_group'] as String? ??
          '',
      unitsNeeded: Db.intOr(
        map['unitsNeeded'] ?? map['units_needed'],
        1,
      ),
      unitsFulfilled: Db.intOr(
        map['unitsFulfilled'] ?? map['units_fulfilled'],
        0,
      ),
      urgency: RequestUrgency.fromString(map['urgency'] as String?),
      status: RequestStatus.fromString(map['status'] as String?),
      hospital: map['hospital'] as String? ?? '',
      location: GeoPoint.fromJson(map['location']),
      reason: map['reason'] as String? ?? '',
      matchedDonorIds: Db.stringList(
        map['matchedDonorIds'] ?? map['matched_donor_ids'],
      ),
      donorResponses: Db.jsonMap(
        map['donorResponses'] ?? map['donor_responses'],
      ).map(
        (uid, value) => MapEntry(
          uid,
          DonorResponse.fromMap(Map<String, dynamic>.from(value as Map)),
        ),
      ),
      notifiedDonorIds: Db.stringList(
        map['notifiedDonorIds'] ?? map['notified_donor_ids'],
      ),
      aiMatchSummary: map['aiMatchSummary'] as String? ??
          map['ai_match_summary'] as String?,
      createdAt: Db.dateOr(
        map['createdAt'] ?? map['created_at'],
        DateTime.now(),
      ),
      fulfilledAt: Db.date(
        map['fulfilledAt'] ?? map['fulfilled_at'],
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'requesterId': requesterId,
      'requesterName': requesterName,
      'patientName': patientName,
      'bloodGroup': bloodGroup,
      'unitsNeeded': unitsNeeded,
      'unitsFulfilled': unitsFulfilled,
      'urgency': urgency.value,
      'status': status.value,
      'hospital': hospital,
      'location': location?.toJson(),
      'reason': reason,
      'matchedDonorIds': matchedDonorIds,
      'donorResponses': donorResponses.map(
        (uid, r) => MapEntry(uid, r.toMap()),
      ),
      'notifiedDonorIds': notifiedDonorIds,
      'aiMatchSummary': aiMatchSummary,
      'createdAt': Db.iso(createdAt),
      'fulfilledAt': Db.iso(fulfilledAt),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  BloodRequestModel copyWith({
    String? requesterId,
    String? requesterName,
    String? patientName,
    String? bloodGroup,
    int? unitsNeeded,
    int? unitsFulfilled,
    RequestUrgency? urgency,
    RequestStatus? status,
    String? hospital,
    GeoPoint? location,
    bool clearLocation = false,
    String? reason,
    List<String>? matchedDonorIds,
    Map<String, DonorResponse>? donorResponses,
    List<String>? notifiedDonorIds,
    String? aiMatchSummary,
    bool clearAiMatchSummary = false,
    DateTime? createdAt,
    DateTime? fulfilledAt,
    bool clearFulfilledAt = false,
  }) {
    return BloodRequestModel(
      id: id,
      requesterId: requesterId ?? this.requesterId,
      requesterName: requesterName ?? this.requesterName,
      patientName: patientName ?? this.patientName,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      unitsNeeded: unitsNeeded ?? this.unitsNeeded,
      unitsFulfilled: unitsFulfilled ?? this.unitsFulfilled,
      urgency: urgency ?? this.urgency,
      status: status ?? this.status,
      hospital: hospital ?? this.hospital,
      location: clearLocation ? null : location ?? this.location,
      reason: reason ?? this.reason,
      matchedDonorIds: matchedDonorIds ?? this.matchedDonorIds,
      donorResponses: donorResponses ?? this.donorResponses,
      notifiedDonorIds: notifiedDonorIds ?? this.notifiedDonorIds,
      aiMatchSummary: clearAiMatchSummary
          ? null
          : aiMatchSummary ?? this.aiMatchSummary,
      createdAt: createdAt ?? this.createdAt,
      fulfilledAt: clearFulfilledAt ? null : fulfilledAt ?? this.fulfilledAt,
    );
  }

  // ── Convenience getters ───────────────────────────────────────────────────

  bool get isEmergency => urgency == RequestUrgency.emergency;

  /// A request is open when it still needs more blood.
  bool get isOpen =>
      status == RequestStatus.pending || status == RequestStatus.matched;

  int get unitsRemaining => unitsNeeded - unitsFulfilled;

  /// Progress towards the total units needed (0.0 – 1.0).
  double get fulfilmentProgress =>
      unitsNeeded == 0 ? 0.0 : (unitsFulfilled / unitsNeeded).clamp(0.0, 1.0);

  /// The donor blood groups that can safely help this patient.
  ///
  /// Derived from [BloodCompatibility.canReceiveFrom] using the patient's
  /// [bloodGroup]. This is used by the donor-facing query to filter requests.
  List<String> get compatibleDonorGroups =>
      BloodCompatibility.compatibleDonorsFor(bloodGroup);

  // ── Live activity helpers ─────────────────────────────────────────────────

  /// Count of donors who have committed but not yet been approved/declined.
  int get pendingResponderCount => donorResponses.values
      .where(
        (r) =>
            r.status == DonorResponse.statusCommitted ||
            r.status == DonorResponse.statusOnMyWay ||
            r.status == DonorResponse.statusArrived,
      )
      .length;

  /// Count of donors who are actively on their way or have arrived.
  int get activeResponderCount => donorResponses.values
      .where(
        (r) =>
            r.status == DonorResponse.statusOnMyWay ||
            r.status == DonorResponse.statusArrived,
      )
      .length;

  /// Count of donors who have arrived at the hospital.
  int get arrivedResponderCount => donorResponses.values
      .where((r) => r.status == DonorResponse.statusArrived)
      .length;

  int get committedCount => donorResponses.values
      .where((r) => r.status == DonorResponse.statusCommitted)
      .length;

  int get onWayCount => donorResponses.values
      .where((r) => r.status == DonorResponse.statusOnMyWay)
      .length;

  int get arrivedCount => donorResponses.values
      .where((r) => r.status == DonorResponse.statusArrived)
      .length;

  int get completedCount => donorResponses.values
      .where((r) => r.status == DonorResponse.statusFulfilled)
      .length;

  int get rejectedCount => donorResponses.values
      .where((r) => r.status == DonorResponse.statusDeclined)
      .length;

  /// True if any donor has committed, is on the way, or has arrived.
  bool get hasActiveResponders => pendingResponderCount > 0;

  @override
  String toString() =>
      'BloodRequestModel(id: $id, group: $bloodGroup, urgency: ${urgency.value}, '
      'status: ${status.value})';
}
