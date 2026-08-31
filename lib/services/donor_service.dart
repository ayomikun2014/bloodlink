// ============================================================================
// lib/services/donor_service.dart
//
// Manages the blood_donors table and cross-table candidate search.
//
// IMPORTANT — findCandidates() join strategy:
//   Blood group lives on UserModel (blood_users), not DonorModel, so finding
//   eligible compatible donors spans two tables:
//     1. Query blood_users for active, verified donors whose bloodGroup is in
//        the compatible list.
//     2. Fetch the matching blood_donors rows, keeping only donors who are
//        eligible and available.
//     3. Join the two in Dart.
//
//   The 10-at-a-time chunking this method used to do is gone: it existed purely
//   to work around Firestore's `whereIn` limit of 10 values. Postgres `IN` has
//   no such limit, so the same query now runs as one round trip instead of N.
//   The result set is identical.
//
//   Postgres could express this as a single JOIN, which would be faster still.
//   It is deliberately left as two queries plus a Dart join so the shape of the
//   logic — and therefore its behaviour — matches what was here before.
// ============================================================================

import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:bloodlink/core/utils/db_parse.dart';
import 'package:bloodlink/models/donor_candidate.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/services/eligibility_service.dart';
import 'package:bloodlink/services/supabase_service.dart';

/// Manages donor profile data and multi-table candidate search.
class DonorService extends SupabaseService {
  final EligibilityService _eligibilityService;

  DonorService(this._eligibilityService);

  // ── Reads ─────────────────────────────────────────────────────────────────

  Future<DonorModel?> getDonor(String uid) => getDoc(
    db.from(DbTables.donors).select().eq(DbTables.uidKey, uid).maybeSingle(),
    DonorModel.fromMap,
    idKey: DbTables.uidKey,
  );

  Stream<DonorModel?> streamDonor(String uid) => streamDoc(
    db
        .from(DbTables.donors)
        .stream(primaryKey: [DbTables.uidKey])
        .eq(DbTables.uidKey, uid),
    DonorModel.fromMap,
    idKey: DbTables.uidKey,
  );

  Stream<List<DonorModel>> streamAllDonors() => streamList(
    db
        .from(DbTables.donors)
        .stream(primaryKey: [DbTables.uidKey])
        .order('updatedAt', ascending: false),
    DonorModel.fromMap,
    idKey: DbTables.uidKey,
  );

  // ── Writes ────────────────────────────────────────────────────────────────

  Future<void> updateDonor(DonorModel donor) async {
    try {
      await db
          .from(DbTables.donors)
          .update(donor.toMap())
          .eq(DbTables.uidKey, donor.uid);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Toggles the donor's self-reported availability flag.
  Future<void> setAvailability(String uid, bool available) async {
    try {
      await db
          .from(DbTables.donors)
          .update({
            'availableToDonate': available,
            'updatedAt': Db.iso(DateTime.now()),
          })
          .eq(DbTables.uidKey, uid);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Saves updated GPS coordinates and address for a donor.
  Future<void> updateLocation(
    String uid,
    GeoPoint location,
    String address,
  ) async {
    try {
      await db
          .from(DbTables.donors)
          .update({
            'location': location.toJson(),
            'address': address,
            'updatedAt': Db.iso(DateTime.now()),
          })
          .eq(DbTables.uidKey, uid);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Records a completed donation for a donor and recomputes eligibility.
  ///
  /// NOTE: in the normal flow this is handled by DonationService.recordDonation()
  /// inside a single transaction. This standalone method is provided for edge
  /// cases (e.g. manually correcting a donor's history from the admin panel).
  Future<void> recordDonation(String uid, DateTime date) async {
    try {
      // Fetch both models needed for eligibility computation
      final donor = await getDonor(uid);
      if (donor == null) throw const AppException(message: 'Donor not found.');

      final userDoc = await getDoc(
        db.from(DbTables.users).select().eq(DbTables.uidKey, uid).maybeSingle(),
        UserModel.fromMap,
        idKey: DbTables.uidKey,
      );
      if (userDoc == null) throw const AppException(message: 'User not found.');

      // Update donation counts
      final updatedDonor = donor.copyWith(
        lastDonationDate: date,
        totalDonations: donor.totalDonations + 1,
        updatedAt: DateTime.now(),
      );

      // Recompute eligibility — they just donated so the 90-day clock restarts
      final eligibility = _eligibilityService.check(
        user: userDoc,
        donor: updatedDonor,
      );

      final finalDonor = updatedDonor.copyWith(
        isEligible: eligibility.isEligible,
        ineligibilityReason: eligibility.reason,
      );

      await db
          .from(DbTables.donors)
          .update(finalDonor.toMap())
          .eq(DbTables.uidKey, uid);

      await log('donation_recorded_on_donor', details: {'uid': uid});
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException.fromDatabase(e);
    }
  }

  // ── Candidate search ──────────────────────────────────────────────────────

  /// Finds eligible, available donors whose blood group is compatible with
  /// the patient's required groups.
  ///
  /// [bloodGroups]: list of donor blood groups that are compatible with the
  /// patient (from BloodCompatibility.compatibleDonorsFor).
  Future<List<DonorCandidate>> findCandidates({
    required List<String> bloodGroups,
  }) async {
    if (bloodGroups.isEmpty) return [];

    try {
      // Step 1 — Active, verified donors with a compatible blood group.
      final matchingUsers = await getList(
        db
            .from(DbTables.users)
            .select()
            .inFilter('bloodGroup', bloodGroups)
            .eq('role', UserRole.donor.value)
            .eq('verificationStatus', 'verified')
            .eq('isActive', true),
        UserModel.fromMap,
        idKey: DbTables.uidKey,
      );

      if (matchingUsers.isEmpty) return [];

      // Step 2 — Their donor rows, keeping only eligible + available.
      final uids = matchingUsers.map((u) => u.uid).toList();
      final donorDocs = await getList(
        db
            .from(DbTables.donors)
            .select()
            .inFilter(DbTables.uidKey, uids)
            .eq('isEligible', true)
            .eq('availableToDonate', true),
        DonorModel.fromMap,
        idKey: DbTables.uidKey,
      );

      // Step 3 — Join results in Dart
      final donorMap = {for (final d in donorDocs) d.uid: d};
      return matchingUsers
          .where((u) => donorMap.containsKey(u.uid))
          .map((u) => DonorCandidate(user: u, donor: donorMap[u.uid]!))
          .toList();
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException.fromDatabase(e);
    }
  }
}
