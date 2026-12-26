// ============================================================================
// lib/models/donor_model.dart
//
// Represents one row in the blood_donors table.
// PK `uid` = same uid as the corresponding UserModel.
//
// WHY A SEPARATE ROW?
//   Donor-specific data is large and changes frequently (location updates,
//   eligibility recalculations). Keeping it separate means the auth provider
//   can listen to UserModel without re-loading donor data on every change.
//
// isEligible is STORED (not computed on the fly) so staff can query
// "all eligible O- donors" efficiently without downloading every donor.
// It is recomputed by EligibilityService after every donation or profile change.
// ============================================================================

import 'package:bloodlink/core/models/geo_point.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/core/utils/db_parse.dart';

/// Donor-specific profile data for a BloodLink user.
///
/// Always read alongside [UserModel] — this document alone is incomplete.
/// Immutable — use [copyWith] to create modified copies.
class DonorModel {
  final String uid;
  final double weightKg;

  /// The date of the donor's most recent completed donation.
  /// Null when the donor has never donated before.
  final DateTime? lastDonationDate;

  /// Running total of completed donations.
  final int totalDonations;

  /// Toggled by the donor themselves — "I am willing to donate right now."
  /// Even when true, isEligible must also be true for the system to contact them.
  final bool availableToDonate;

  /// Computed and stored by EligibilityService.
  /// NEVER set this from UI code. Only EligibilityService writes this field.
  final bool isEligible;

  /// Human-readable reason for ineligibility shown to the donor.
  /// Null when the donor is currently eligible.
  final String? ineligibilityReason;

  /// GPS coordinates. Null if location permission was denied.
  final GeoPoint? location;

  /// Human-readable address (street / area / city).
  final String address;

  /// Self-reported medical conditions checked against the disqualifying list.
  final List<String> medicalConditions;

  final DateTime updatedAt;

  const DonorModel({
    required this.uid,
    required this.weightKg,
    this.lastDonationDate,
    required this.totalDonations,
    required this.availableToDonate,
    required this.isEligible,
    this.ineligibilityReason,
    this.location,
    required this.address,
    required this.medicalConditions,
    required this.updatedAt,
  });

  // ── Database ──────────────────────────────────────────────────────────────

  factory DonorModel.fromMap(Map<String, dynamic> map, String id) {
    return DonorModel(
      uid: id,
      weightKg: Db.doubleOr(map['weightKg'] ?? map['weight_kg'], 0.0),
      lastDonationDate: Db.date(
        map['lastDonationDate'] ?? map['last_donation_date'],
      ),
      totalDonations: Db.intOr(
        map['totalDonations'] ?? map['total_donations'],
        0,
      ),
      availableToDonate: Db.boolOr(
        map['availableToDonate'] ?? map['available_to_donate'],
        true,
      ),
      isEligible: Db.boolOr(map['isEligible'] ?? map['is_eligible'], false),
      ineligibilityReason:
          map['ineligibilityReason'] as String? ??
          map['ineligibility_reason'] as String?,
      location: GeoPoint.fromJson(map['location']),
      address: map['address'] as String? ?? '',
      medicalConditions: Db.stringList(
        map['medicalConditions'] ?? map['medical_conditions'],
      ),
      updatedAt: Db.dateOr(
        map['updatedAt'] ?? map['updated_at'],
        DateTime.now(),
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'weightKg': weightKg,
      'lastDonationDate': Db.iso(lastDonationDate),
      'totalDonations': totalDonations,
      'availableToDonate': availableToDonate,
      'isEligible': isEligible,
      'ineligibilityReason': ineligibilityReason,
      'location': location?.toJson(),
      'address': address,
      'medicalConditions': medicalConditions,
      'updatedAt': Db.iso(updatedAt),
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  DonorModel copyWith({
    double? weightKg,
    DateTime? lastDonationDate,
    bool clearLastDonation = false,
    int? totalDonations,
    bool? availableToDonate,
    bool? isEligible,
    String? ineligibilityReason,
    bool clearIneligibilityReason = false,
    GeoPoint? location,
    String? address,
    List<String>? medicalConditions,
    DateTime? updatedAt,
  }) {
    return DonorModel(
      uid: uid,
      weightKg: weightKg ?? this.weightKg,
      lastDonationDate: clearLastDonation
          ? null
          : lastDonationDate ?? this.lastDonationDate,
      totalDonations: totalDonations ?? this.totalDonations,
      availableToDonate: availableToDonate ?? this.availableToDonate,
      isEligible: isEligible ?? this.isEligible,
      ineligibilityReason: clearIneligibilityReason
          ? null
          : ineligibilityReason ?? this.ineligibilityReason,
      location: location ?? this.location,
      address: address ?? this.address,
      medicalConditions: medicalConditions ?? this.medicalConditions,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  // ── Convenience getters ───────────────────────────────────────────────────

  bool get hasDonatedBefore => lastDonationDate != null;

  bool get hasLocation => location != null;

  /// When the donor will next be eligible based on their last donation date.
  /// Null if they have never donated (immediately eligible for the date check).
  DateTime? get nextEligibleDate =>
      DateHelper.nextEligibleDate(lastDonationDate);

  // ── Factory: fresh donor ──────────────────────────────────────────────────

  /// Creates the initial DonorModel written during donor registration.
  ///
  /// isEligible starts as false — EligibilityService will compute and update
  /// it immediately after registration so the donor's screen shows the right state.
  factory DonorModel.initial({
    required String uid,
    required double weightKg,
    required String address,
    GeoPoint? location,
  }) {
    return DonorModel(
      uid: uid,
      weightKg: weightKg,
      lastDonationDate: null,
      totalDonations: 0,
      availableToDonate: true,
      isEligible: false, // EligibilityService will update this immediately
      ineligibilityReason: null,
      location: location,
      address: address,
      medicalConditions: const [],
      updatedAt: DateTime.now(),
    );
  }

  @override
  String toString() =>
      'DonorModel(uid: $uid, eligible: $isEligible, donations: $totalDonations)';
}
