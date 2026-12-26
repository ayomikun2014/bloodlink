// ============================================================================
// lib/services/request_service.dart
//
// Manages the blood_requests table.
//
// TRANSACTION NOTE:
//   Every read-modify-write here (a donor committing, a nurse approving or
//   declining, units being added) runs as a Postgres function with
//   SELECT ... FOR UPDATE. Two donors tapping "I'm coming" at the same instant
//   are both recorded; two nurses approving simultaneously cannot double-count
//   a unit. These are the same guarantees the Firestore transactions provided,
//   now enforced by the database instead of retried by the client.
//
//   The RPCs also check the caller's role themselves, which is what lets a
//   donor update fields on a request they do not own without the table having
//   to grant donors blanket UPDATE access.
//
// QUERY NOTE:
//   streamRequestsForDonor() uses BloodCompatibility.canDonateTo() so we only
//   show a donor the requests their blood type can actually help.
// ============================================================================

import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/core/utils/blood_compatibility.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/services/supabase_service.dart';

/// Manages blood request rows in the blood_requests table.
class RequestService extends SupabaseService {
  // ── Writes ────────────────────────────────────────────────────────────────

  /// Creates a new blood request and returns its generated id.
  Future<String> createRequest(BloodRequestModel request) async {
    try {
      final inserted = await db
          .from(DbTables.requests)
          .insert(request.toMap())
          .select(DbTables.idKey)
          .single();

      final id = '${inserted[DbTables.idKey]}';
      await log(
        'request_created',
        details: {
          'requestId': id,
          'bloodGroup': request.bloodGroup,
          'urgency': request.urgency.value,
        },
      );
      return id;
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Updates the status of a request.
  Future<void> updateStatus(String requestId, RequestStatus status) async {
    try {
      await db
          .from(DbTables.requests)
          .update({'status': status.value})
          .eq(DbTables.idKey, requestId);

      await log(
        'request_status_changed',
        details: {
          'requestId': requestId,
          'status': status.value,
          'performedBy': currentUid,
        },
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Cancels a request (sets status to cancelled).
  Future<void> cancelRequest(String requestId) async {
    try {
      await db
          .from(DbTables.requests)
          .update({'status': RequestStatus.cancelled.value})
          .eq(DbTables.idKey, requestId);

      await log('request_cancelled', details: {'requestId': requestId});
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Atomically adds [donorId] to the matched list and updates status.
  ///
  /// The RPC handles concurrent donor responses safely and is idempotent:
  /// the same donor tapping twice does not create a duplicate entry, which is
  /// what FieldValue.arrayUnion used to guarantee.
  Future<void> respondToRequest(String requestId, String donorId) async {
    try {
      await db.rpc(
        DbTables.rpcRespondToRequest,
        params: {'p_request_id': requestId, 'p_donor_id': donorId},
      );

      await log(
        'donor_committed',
        details: {'requestId': requestId, 'donorId': donorId},
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Updates a responding donor's movement status
  /// ('committed' → 'onMyWay' → 'arrived').
  Future<void> updateDonorResponseStatus(
    String requestId,
    String donorId,
    String status,
  ) async {
    try {
      await db.rpc(
        DbTables.rpcUpdateDonorResponseStatus,
        params: {
          'p_request_id': requestId,
          'p_donor_id': donorId,
          'p_status': status,
        },
      );

      await log(
        'donor_movement_updated',
        details: {'requestId': requestId, 'donorId': donorId, 'status': status},
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Approves a donor's APPLICATION to help with this request — marks their
  /// response 'approved' and nothing more.
  ///
  /// Deliberately does NOT touch unitsFulfilled or inventory: blood is only
  /// counted once it is physically collected, via
  /// DonationService.recordDonation after the donor has arrived.
  ///
  /// Re-approving a donor already past this stage is a no-op.
  Future<void> approveDonorResponse(String requestId, String donorId) async {
    try {
      await db.rpc(
        DbTables.rpcApproveDonorResponse,
        params: {'p_request_id': requestId, 'p_donor_id': donorId},
      );

      await log(
        'donor_response_approved',
        details: {'requestId': requestId, 'donorId': donorId},
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Declines a donor response, or releases one who never showed up.
  ///
  /// unitsFulfilled is not adjusted — approving never incremented it in the
  /// first place. A donor whose blood was already collected ('fulfilled')
  /// cannot be declined; that call is a no-op.
  Future<void> declineDonorResponse(String requestId, String donorId) async {
    try {
      await db.rpc(
        DbTables.rpcDeclineDonorResponse,
        params: {'p_request_id': requestId, 'p_donor_id': donorId},
      );

      await log(
        'donor_response_declined',
        details: {'requestId': requestId, 'donorId': donorId},
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // NOTE: recordNotified() was removed — notify_donors_of_request already
  // records notifiedDonorIds inside the same transaction that writes the
  // notification rows, so a second client-side call could only ever be
  // redundant or disagree with it.

  // ── Reads ─────────────────────────────────────────────────────────────────

  /// Fetches a single request by id. Returns null if not found.
  Future<BloodRequestModel?> getRequest(String id) => getDoc(
    db.from(DbTables.requests).select().eq(DbTables.idKey, id).maybeSingle(),
    BloodRequestModel.fromMap,
  );

  // ── Streams ───────────────────────────────────────────────────────────────

  /// All requests for staff dashboard (pending, matched, fulfilled, cancelled), newest first.
  Stream<List<BloodRequestModel>> streamOpenRequests() => streamList(
    db
        .from(DbTables.requests)
        .stream(primaryKey: [DbTables.idKey])
        .order('createdAt', ascending: false),
    BloodRequestModel.fromMap,
  );

  /// All requests created by a specific staff member.
  Stream<List<BloodRequestModel>> streamRequestsByRequester(String staffUid) =>
      streamList(
        db
            .from(DbTables.requests)
            .stream(primaryKey: [DbTables.idKey])
            .eq('requesterId', staffUid)
            .order('createdAt', ascending: false),
        BloodRequestModel.fromMap,
      );

  /// All requests — for the admin panel.
  Stream<List<BloodRequestModel>> streamAllRequests() => streamList(
    db
        .from(DbTables.requests)
        .stream(primaryKey: [DbTables.idKey])
        .order('createdAt', ascending: false),
    BloodRequestModel.fromMap,
  );

  /// Open requests that [donorBloodGroup] can help with.
  ///
  /// BloodCompatibility.canDonateTo() returns the PATIENT groups this donor
  /// can serve. We then keep requests whose bloodGroup is in that list.
  ///
  /// ⚠️  This needs TWO filters (open status AND compatible group) and a
  ///     realtime stream accepts only one. Status is filtered server-side
  ///     because it is the more selective of the two, and the blood group check
  ///     — which is pure in-memory list membership — runs in Dart. Same result,
  ///     same ordering.
  Stream<List<BloodRequestModel>> streamRequestsForDonor(
    String donorBloodGroup,
  ) {
    final patientGroups = BloodCompatibility.canDonateTo(donorBloodGroup);
    if (patientGroups.isEmpty) {
      return const Stream.empty();
    }

    return db
        .from(DbTables.requests)
        .stream(primaryKey: [DbTables.idKey])
        .inFilter('status', [
          RequestStatus.pending.value,
          RequestStatus.matched.value,
        ])
        .order('createdAt', ascending: false)
        .map((rows) {
          return mapRows(
            rows,
            BloodRequestModel.fromMap,
          ).where((r) => patientGroups.contains(r.bloodGroup)).toList();
        })
        .handleError((Object e) {
          throw AppException.fromDatabase(e);
        });
  }
}
