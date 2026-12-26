// ============================================================================
// lib/services/access_code_service.dart
//
// Manages the blood_access_codes table — admin-issued codes that let hospital
// staff self-register instead of an admin creating each account by hand.
//
// Every write here is restricted to admins by row level security (see
// SECTION 3.9 of supabase/schema.sql) except code generation, which goes
// through the generate_access_code RPC so the random code and its uniqueness
// are handled atomically on the server rather than guessed at on the client.
// ============================================================================

import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/access_code_model.dart';
import 'package:bloodlink/services/supabase_service.dart';

/// Manages access codes for hospital staff self-registration.
class AccessCodeService extends SupabaseService {
  // ── Reads ─────────────────────────────────────────────────────────────────

  /// Real-time stream of every access code, newest first.
  Stream<List<AccessCodeModel>> streamCodes() => streamList(
    db
        .from(DbTables.accessCodes)
        .stream(primaryKey: [DbTables.idKey])
        .order('createdAt', ascending: false),
    AccessCodeModel.fromMap,
  );

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Generates a new access code, optionally with a descriptive [label].
  ///
  /// The code itself is minted server-side (random, guaranteed unique) —
  /// see generate_access_code() in supabase/schema.sql.
  Future<AccessCodeModel> generateCode({String? label}) async {
    try {
      final row = await db.rpc(
        DbTables.rpcGenerateAccessCode,
        params: {'p_label': label},
      );
      return AccessCodeModel.fromMap(
        Map<String, dynamic>.from(row as Map),
        '${row[DbTables.idKey]}',
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Revokes a code so it can no longer be used for new registrations.
  /// Staff who already registered with it are unaffected.
  Future<void> revokeCode(String id) async {
    try {
      await db
          .from(DbTables.accessCodes)
          .update({
            'isActive': false,
            'revokedAt': DateTime.now().toUtc().toIso8601String(),
          })
          .eq(DbTables.idKey, id);
      await log('access_code_revoked', details: {'codeId': id});
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Reactivates a previously revoked code.
  Future<void> reactivateCode(String id) async {
    try {
      await db
          .from(DbTables.accessCodes)
          .update({'isActive': true, 'revokedAt': null})
          .eq(DbTables.idKey, id);
      await log('access_code_reactivated', details: {'codeId': id});
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Permanently deletes a code. Staff who already registered with it are
  /// unaffected — this only removes the code's ability to be used again.
  Future<void> deleteCode(String id) async {
    try {
      await db.from(DbTables.accessCodes).delete().eq(DbTables.idKey, id);
      await log('access_code_deleted', details: {'codeId': id});
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }
}
