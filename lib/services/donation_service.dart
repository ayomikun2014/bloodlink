// ============================================================================
// lib/services/donation_service.dart
//
// The most important service in BloodLink — recording a completed donation.
//
// recordDonation() does ALL of this in ONE database transaction:
//   1. Writes the DonationModel to blood_donations
//   2. Creates a BloodUnitModel in blood_units (expiry auto-computed)
//   3. Updates the donor row: lastDonationDate + totalDonations++
//   4. Recomputes donor eligibility (90-day clock restarts)
//   5. If linked to a request, increments unitsFulfilled and marks the
//      request fulfilled when it is complete
//
// If any step fails, NOTHING is written. One nurse tapping "confirm donation"
// updates five things atomically — that's the spine of the whole system.
//
// ── WHAT IMPROVED IN THE MOVE ───────────────────────────────────────────────
// Step 5 used to sit OUTSIDE the batch: the Firestore batch incremented the
// count, then a separate transaction read it back and decided whether the
// request was complete. That gap was eventually-consistent by design, and a
// crash in between left a request that had all its units but still read as
// pending. It is now inside the same transaction as steps 1–4, so the request
// status can no longer disagree with the unit count.
//
// Eligibility is still computed here in Dart by EligibilityService. That rule
// stays in exactly one place — reimplementing it in SQL would create a second
// copy that could silently drift from the first.
// ============================================================================

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/core/utils/db_parse.dart';
import 'package:bloodlink/models/blood_unit_model.dart';
import 'package:bloodlink/models/donation_model.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/services/eligibility_service.dart';
import 'package:bloodlink/services/supabase_service.dart';

/// Records donations and keeps inventory, donor profile, and requests in sync.
class DonationService extends SupabaseService {
  final EligibilityService _eligibilityService;
  final Uuid _uuid;

  DonationService(this._eligibilityService) : _uuid = const Uuid();

  // ── Core operation ────────────────────────────────────────────────────────

  /// Records a completed donation atomically.
  ///
  /// [storageLocation]: where the blood bag is physically stored
  ///   (e.g. 'Fridge A - Shelf 2').
  ///
  /// Returns the new donation id.
  Future<String> recordDonation({
    required DonationModel donation,
    required String storageLocation,
    UnitStatus status = UnitStatus.available,
    String? reserveReason,
  }) async {
    try {
      debugPrint(
        'DonationService: Fetching donor row for donor ID ${donation.donorId}...',
      );
      final donorDoc = await getDoc(
        db
            .from(DbTables.donors)
            .select()
            .eq(DbTables.uidKey, donation.donorId)
            .maybeSingle(),
        DonorModel.fromMap,
        idKey: DbTables.uidKey,
      );
      if (donorDoc == null) {
        debugPrint(
          'DonationService: ERROR - Donor profile not found for donor ID ${donation.donorId}',
        );
        throw const AppException(message: 'Donor profile not found.');
      }
      debugPrint('DonationService: Donor row fetched successfully.');

      debugPrint(
        'DonationService: Fetching user account for donor ID ${donation.donorId}...',
      );
      final userDoc = await getDoc(
        db
            .from(DbTables.users)
            .select()
            .eq(DbTables.uidKey, donation.donorId)
            .maybeSingle(),
        UserModel.fromMap,
        idKey: DbTables.uidKey,
      );
      if (userDoc == null) {
        debugPrint(
          'DonationService: ERROR - User account not found for donor ID ${donation.donorId}',
        );
        throw const AppException(message: 'User account not found.');
      }
      debugPrint('DonationService: User row fetched successfully.');

      // ── Compute derived values ─────────────────────────────────────────────
      final donationId = _uuid.v4();
      final unitId = _uuid.v4();

      // Build the blood unit from this donation
      final bloodUnit = BloodUnitModel.fromDonation(
        id: unitId,
        bloodGroup: donation.bloodGroup,
        volumeMl: donation.volumeMl,
        collectionDate: donation.donationDate,
        donorId: donation.donorId,
        donorName: donation.donorName,
        donationId: donationId,
        storageLocation: storageLocation,
        addedBy: donation.verifiedBy,
      ).copyWith(status: status, reserveReason: reserveReason);

      // Build the updated donor row
      final updatedDonor = donorDoc.copyWith(
        lastDonationDate: donation.donationDate,
        totalDonations: donorDoc.totalDonations + 1,
        updatedAt: DateTime.now(),
      );

      // Recompute eligibility — donor is now in a 90-day cooldown
      final eligibility = _eligibilityService.check(
        user: userDoc,
        donor: updatedDonor,
      );

      final finalDonor = updatedDonor.copyWith(
        isEligible: eligibility.isEligible,
        ineligibilityReason: eligibility.reason,
      );

      // ── One atomic transaction ─────────────────────────────────────────────
      //
      // The ids are merged in explicitly because the RPC builds its rows with
      // jsonb_populate_record, which writes NULL for any column missing from
      // the JSON rather than applying the column default.
      debugPrint('DonationService: Committing record_donation transaction...');
      await db.rpc(
        DbTables.rpcRecordDonation,
        params: {
          'p_donation': {
            ...donation.copyWith(status: DonationStatus.completed).toMap(),
            'id': donationId,
          },
          'p_unit': {...bloodUnit.toMap(), 'id': unitId},
          'p_donor_uid': donation.donorId,
          'p_donor_update': {
            'lastDonationDate': Db.iso(donation.donationDate),
            'totalDonations': finalDonor.totalDonations,
            'isEligible': finalDonor.isEligible,
            'ineligibilityReason': finalDonor.ineligibilityReason,
            'updatedAt': Db.iso(finalDonor.updatedAt),
          },
          'p_request_id': donation.requestId,
        },
      );
      debugPrint('DonationService: Transaction committed successfully.');

      await log(
        'donation_recorded',
        details: {
          'donationId': donationId,
          'donorId': donation.donorId,
          'requestId': donation.requestId,
        },
      );

      return donationId;
    } on AppException {
      rethrow;
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Reads & streams ───────────────────────────────────────────────────────

  /// Fetches a single donation by id. Returns null if not found.
  Future<DonationModel?> getDonation(String id) => getDoc(
    db.from(DbTables.donations).select().eq(DbTables.idKey, id).maybeSingle(),
    DonationModel.fromMap,
  );

  /// Real-time stream of all donations by a specific donor.
  Stream<List<DonationModel>> streamDonationsByDonor(String donorId) =>
      streamList(
        db
            .from(DbTables.donations)
            .stream(primaryKey: [DbTables.idKey])
            .eq('donorId', donorId)
            .order('donationDate', ascending: false),
        DonationModel.fromMap,
      );

  /// Real-time stream of all donations (admin panel).
  Stream<List<DonationModel>> streamAllDonations() => streamList(
    db
        .from(DbTables.donations)
        .stream(primaryKey: [DbTables.idKey])
        .order('donationDate', ascending: false),
    DonationModel.fromMap,
  );

  /// Completed donations within a date range (for analytics queries).
  Future<List<DonationModel>> getDonationsInRange(DateTime from, DateTime to) =>
      getList(
        db
            .from(DbTables.donations)
            .select()
            .gte('donationDate', Db.iso(from)!)
            .lte('donationDate', Db.iso(to)!)
            .eq('status', DonationStatus.completed.value),
        DonationModel.fromMap,
      );

  /// Count of completed donations in the current calendar month.
  ///
  /// Runs as a SQL aggregate so no rows cross the wire — the same reason the
  /// old code used Firestore's count() aggregation.
  Future<int> countDonationsThisMonth() async {
    try {
      final result = await db.rpc(DbTables.rpcCountDonationsThisMonth);
      return Db.intOr(result, 0);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }
}
