// ============================================================================
// lib/models/donation_model.dart
//
// Represents one completed donation event in blood_donations.
// One DonationModel → creates one BloodUnitModel (one pint of blood).
//
// This record is the audit trail: which donor, which date, which staff
// member confirmed it, and which request it was for (if any).
// ============================================================================

import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/utils/db_parse.dart';

/// A record of blood actually given by a donor.
///
/// Created by [DonationService.recordDonation] inside a batch write that also
/// creates the corresponding [BloodUnitModel] and updates the donor's profile.
///
/// Immutable — use [copyWith] to create modified copies.
class DonationModel {
  final String id;
  final String donorId;

  /// Denormalised donor name so lists don't need a second read.
  final String donorName;

  final String bloodGroup;

  /// Volume actually collected (usually [AppConstants.standardUnitVolumeMl]).
  final int volumeMl;

  final DateTime donationDate;

  /// Name of the blood bank or hospital where the donation occurred.
  final String location;

  /// UID of the staff member who confirmed and recorded this donation.
  final String verifiedBy;

  /// If this donation was in response to a specific blood request, its ID.
  /// Null for voluntary walk-in donations.
  final String? requestId;

  final DonationStatus status;

  /// Optional clinical notes from the staff member.
  final String? notes;

  final DateTime createdAt;

  const DonationModel({
    required this.id,
    required this.donorId,
    required this.donorName,
    required this.bloodGroup,
    required this.volumeMl,
    required this.donationDate,
    required this.location,
    required this.verifiedBy,
    this.requestId,
    required this.status,
    this.notes,
    required this.createdAt,
  });

  // ── Database ──────────────────────────────────────────────────────────────

  factory DonationModel.fromMap(Map<String, dynamic> map, String id) {
    return DonationModel(
      id: id,
      donorId: map['donorId'] as String? ?? map['donor_id'] as String? ?? '',
      donorName: map['donorName'] as String? ??
          map['donor_name'] as String? ??
          '',
      bloodGroup: map['bloodGroup'] as String? ??
          map['blood_group'] as String? ??
          '',
      volumeMl: Db.intOr(map['volumeMl'] ?? map['volume_ml'], 450),
      donationDate: Db.dateOr(
        map['donationDate'] ?? map['donation_date'],
        DateTime.now(),
      ),
      location: map['location'] as String? ?? '',
      verifiedBy: map['verifiedBy'] as String? ??
          map['verified_by'] as String? ??
          '',
      requestId: map['requestId'] as String? ?? map['request_id'] as String?,
      status: DonationStatus.fromString(map['status'] as String?),
      notes: map['notes'] as String?,
      createdAt: Db.dateOr(
        map['createdAt'] ?? map['created_at'],
        DateTime.now(),
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'donorId': donorId,
      'donorName': donorName,
      'bloodGroup': bloodGroup,
      'volumeMl': volumeMl,
      'donationDate': Db.iso(donationDate),
      'location': location,
      'verifiedBy': verifiedBy,
      'requestId': requestId,
      'status': status.value,
      'notes': notes,
      'createdAt': Db.iso(createdAt),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  DonationModel copyWith({
    String? donorId,
    String? donorName,
    String? bloodGroup,
    int? volumeMl,
    DateTime? donationDate,
    String? location,
    String? verifiedBy,
    String? requestId,
    bool clearRequestId = false,
    DonationStatus? status,
    String? notes,
    bool clearNotes = false,
    DateTime? createdAt,
  }) {
    return DonationModel(
      id: id,
      donorId: donorId ?? this.donorId,
      donorName: donorName ?? this.donorName,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      volumeMl: volumeMl ?? this.volumeMl,
      donationDate: donationDate ?? this.donationDate,
      location: location ?? this.location,
      verifiedBy: verifiedBy ?? this.verifiedBy,
      requestId: clearRequestId ? null : requestId ?? this.requestId,
      status: status ?? this.status,
      notes: clearNotes ? null : notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  // ── Convenience getters ───────────────────────────────────────────────────

  bool get isCompleted => status == DonationStatus.completed;

  bool get isLinkedToRequest => requestId != null;

  @override
  String toString() =>
      'DonationModel(id: $id, donor: $donorName, group: $bloodGroup, '
      'status: ${status.value})';
}
