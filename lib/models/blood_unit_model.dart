// ============================================================================
// lib/models/blood_unit_model.dart
//
// Represents one physical bag of blood in the blood_units table.
// One row = one pint of blood in the fridge.
//
// FIFO expiry rule: when reserving units for a request, the inventory service
// always picks units expiring SOONEST FIRST to minimise waste.
// ============================================================================

import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/core/utils/db_parse.dart';

/// A single bag/unit of blood in the BloodLink inventory.
///
/// Immutable — use [copyWith] to create modified copies.
class BloodUnitModel {
  final String id;
  final String bloodGroup;

  /// Volume in millilitres (default: [AppConstants.standardUnitVolumeMl]).
  final int volumeMl;

  final DateTime collectionDate;

  /// Automatically computed as collectionDate + 42 days.
  final DateTime expiryDate;

  final UnitStatus status;

  /// UID of the registered donor who gave this blood.
  /// Null for anonymous walk-ins or external blood bank transfers.
  final String? donorId;

  /// Display name for the donor (either from UserModel.fullName or manually entered).
  final String donorName;

  /// ID of the donation record this unit was created from. Null for manually
  /// entered historical stock.
  final String? donationId;

  /// Physical location in the blood bank (e.g. 'Fridge A - Shelf 2').
  final String storageLocation;

  /// UID of the staff member who added this unit to the system.
  final String addedBy;

  /// ID of the blood request this unit was reserved/used for.
  final String? usedForRequestId;

  /// Reason why this unit was reserved (optional).
  final String? reserveReason;

  final DateTime createdAt;

  const BloodUnitModel({
    required this.id,
    required this.bloodGroup,
    required this.volumeMl,
    required this.collectionDate,
    required this.expiryDate,
    required this.status,
    this.donorId,
    required this.donorName,
    this.donationId,
    required this.storageLocation,
    required this.addedBy,
    this.usedForRequestId,
    this.reserveReason,
    required this.createdAt,
  });

  // ── Database ──────────────────────────────────────────────────────────────

  factory BloodUnitModel.fromMap(Map<String, dynamic> map, String id) {
    return BloodUnitModel(
      id: id,
      bloodGroup: map['bloodGroup'] as String? ??
          map['blood_group'] as String? ??
          '',
      volumeMl: Db.intOr(
        map['volumeMl'] ?? map['volume_ml'],
        AppConstants.standardUnitVolumeMl,
      ),
      collectionDate: Db.dateOr(
        map['collectionDate'] ?? map['collection_date'],
        DateTime.now(),
      ),
      expiryDate: Db.dateOr(
        map['expiryDate'] ?? map['expiry_date'],
        DateTime.now(),
      ),
      status: UnitStatus.fromString(map['status'] as String?),
      donorId: map['donorId'] as String? ?? map['donor_id'] as String?,
      donorName: map['donorName'] as String? ??
          map['donor_name'] as String? ??
          '',
      donationId: map['donationId'] as String? ??
          map['donation_id'] as String?,
      storageLocation: map['storageLocation'] as String? ??
          map['storage_location'] as String? ??
          '',
      addedBy: map['addedBy'] as String? ?? map['added_by'] as String? ?? '',
      usedForRequestId: map['usedForRequestId'] as String? ??
          map['used_for_request_id'] as String?,
      reserveReason: map['reserveReason'] as String? ??
          map['reserve_reason'] as String?,
      createdAt: Db.dateOr(
        map['createdAt'] ?? map['created_at'],
        DateTime.now(),
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'bloodGroup': bloodGroup,
      'volumeMl': volumeMl,
      'collectionDate': Db.iso(collectionDate),
      'expiryDate': Db.iso(expiryDate),
      'status': status.value,
      'donorId': donorId,
      'donorName': donorName,
      'donationId': donationId,
      'storageLocation': storageLocation,
      'addedBy': addedBy,
      'usedForRequestId': usedForRequestId,
      'reserveReason': reserveReason,
      'createdAt': Db.iso(createdAt),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  BloodUnitModel copyWith({
    String? bloodGroup,
    int? volumeMl,
    DateTime? collectionDate,
    DateTime? expiryDate,
    UnitStatus? status,
    String? donorId,
    bool clearDonorId = false,
    String? donorName,
    String? donationId,
    String? storageLocation,
    String? addedBy,
    String? usedForRequestId,
    String? reserveReason,
    DateTime? createdAt,
  }) {
    return BloodUnitModel(
      id: id,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      volumeMl: volumeMl ?? this.volumeMl,
      collectionDate: collectionDate ?? this.collectionDate,
      expiryDate: expiryDate ?? this.expiryDate,
      status: status ?? this.status,
      donorId: clearDonorId ? null : donorId ?? this.donorId,
      donorName: donorName ?? this.donorName,
      donationId: donationId ?? this.donationId,
      storageLocation: storageLocation ?? this.storageLocation,
      addedBy: addedBy ?? this.addedBy,
      usedForRequestId: usedForRequestId ?? this.usedForRequestId,
      reserveReason: reserveReason ?? this.reserveReason,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  // ── Convenience getters ───────────────────────────────────────────────────

  bool get isExpired => DateHelper.isExpired(expiryDate);

  bool get isExpiringSoon => DateHelper.isExpiringSoon(expiryDate);

  int get daysToExpiry => DateHelper.daysUntil(expiryDate);

  /// True when the unit can actually be issued to a patient.
  /// Must be available status AND not expired.
  bool get isUsable => status == UnitStatus.available && !isExpired;

  // ── Factory ───────────────────────────────────────────────────────────────

  /// Creates a [BloodUnitModel] from a completed donation.
  ///
  /// Automatically computes [expiryDate] via [DateHelper.expiryFrom].
  factory BloodUnitModel.fromDonation({
    required String id,
    required String bloodGroup,
    required int volumeMl,
    required DateTime collectionDate,
    required String donorId,
    required String donorName,
    required String donationId,
    required String storageLocation,
    required String addedBy,
  }) {
    final now = DateTime.now();
    return BloodUnitModel(
      id: id,
      bloodGroup: bloodGroup,
      volumeMl: volumeMl,
      collectionDate: collectionDate,
      expiryDate: DateHelper.expiryFrom(collectionDate),
      status: UnitStatus.available,
      donorId: donorId,
      donorName: donorName,
      donationId: donationId,
      storageLocation: storageLocation,
      addedBy: addedBy,
      usedForRequestId: null,
      reserveReason: null,
      createdAt: now,
    );
  }

  @override
  String toString() =>
      'BloodUnitModel(id: $id, group: $bloodGroup, status: ${status.value}, '
      'expires: ${DateHelper.formatDate(expiryDate)})';
}
