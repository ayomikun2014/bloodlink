// ============================================================================
// lib/services/user_service.dart
//
// Manages the blood_users table. All user profile reads and writes go through
// this service.
// ============================================================================

import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/core/utils/db_parse.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/services/supabase_service.dart';
import 'package:bloodlink/services/eligibility_service.dart';

/// Manages user profile data in the blood_users table.
class UserService extends SupabaseService {
  // ── Reads ─────────────────────────────────────────────────────────────────

  /// Fetches a single user by uid. Returns null if not found.
  Future<UserModel?> getUser(String uid) => getDoc(
    db.from(DbTables.users).select().eq(DbTables.uidKey, uid).maybeSingle(),
    UserModel.fromMap,
    idKey: DbTables.uidKey,
  );

  /// Real-time stream of a single user row.
  Stream<UserModel?> streamUser(String uid) => streamDoc(
    db
        .from(DbTables.users)
        .stream(primaryKey: [DbTables.uidKey])
        .eq(DbTables.uidKey, uid),
    UserModel.fromMap,
    idKey: DbTables.uidKey,
  );

  /// Real-time stream of all users with a specific role.
  /// Used by forms (e.g. record donation) so new donors appear immediately.
  Stream<List<UserModel>> streamByRole(UserRole role) => streamList(
    db
        .from(DbTables.users)
        .stream(primaryKey: [DbTables.uidKey])
        .eq('role', role.value),
    UserModel.fromMap,
    idKey: DbTables.uidKey,
  );

  /// Real-time stream of all user rows (admin panel).
  /// Ordered by creation date, newest first.
  Stream<List<UserModel>> streamAllUsers() => streamList(
    db
        .from(DbTables.users)
        .stream(primaryKey: [DbTables.uidKey])
        .order('createdAt', ascending: false),
    UserModel.fromMap,
    idKey: DbTables.uidKey,
  );

  /// Client-side search — downloads users and filters in Dart.
  ///
  /// Postgres could do this server-side with ilike or full-text search, but the
  /// existing behaviour (match on name OR email, case-insensitive, substring)
  /// is preserved verbatim here so search results do not subtly change. For a
  /// larger user base, switch to `.or('fullName.ilike.%$q%,email.ilike.%$q%')`.
  Future<List<UserModel>> searchUsers(String query) async {
    final all = await getList(
      db.from(DbTables.users).select(),
      UserModel.fromMap,
      idKey: DbTables.uidKey,
    );
    final lower = query.toLowerCase();
    return all.where((u) {
      return u.fullName.toLowerCase().contains(lower) ||
          u.email.toLowerCase().contains(lower);
    }).toList();
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Saves an updated [UserModel] — profile fields only.
  ///
  /// UPDATE (not upsert) so only the columns in toMap() are touched and the
  /// primary key is never rewritten.
  ///
  /// ⚠️  `role`, `isActive` and `verificationStatus` are deliberately stripped.
  ///     This method is called from every "edit profile" screen, and it used to
  ///     send the whole model — which meant a profile save was also a role
  ///     write. Combined with the `uid = auth.uid()` RLS update policy, that
  ///     let any user PATCH themselves to `role: admin`. The database now
  ///     blocks that outright (see guard_blood_users_privileged_columns in
  ///     schema.sql), and stripping them here means an ordinary save can never
  ///     trip that guard by echoing back a stale value either.
  ///
  ///     Use [setActive] / [verifyUser] for those columns, or [adminUpdateUser]
  ///     from the admin panel.
  Future<void> updateUser(UserModel user) async {
    try {
      final fields = user.toMap()
        ..remove('role')
        ..remove('isActive')
        ..remove('verificationStatus');

      await db
          .from(DbTables.users)
          .update(fields)
          .eq(DbTables.uidKey, user.uid);

      if (auth.currentUser?.id == user.uid) {
        try {
          await auth.updateUser(
            UserAttributes(
              data: {
                'full_name': user.fullName,
                'fullName': user.fullName,
                'display_name': user.fullName,
                'displayName': user.fullName,
                'phone': user.phone,
                'phone_number': user.phone,
                'hospital': user.hospital,
                'role': user.role.value,
                'provider_type': user.role.value,
                'providerType': user.role.value,
              },
            ),
          );
        } catch (_) {}
      }

      await log('user_updated', details: {'uid': user.uid});
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Admin-only: saves profile fields **and** the privileged columns
  /// (`role`, `isActive`, `verificationStatus`) in one write.
  ///
  /// This is a convenience for the admin panel, not a security boundary — the
  /// authority is guard_blood_users_privileged_columns in the database, which
  /// rejects the write unless the caller really is an admin. A non-admin
  /// calling this gets a 42501 from Postgres, not a silent success.
  Future<void> adminUpdateUser(UserModel user) async {
    try {
      await db
          .from(DbTables.users)
          .update(user.toMap())
          .eq(DbTables.uidKey, user.uid);

      await log(
        'user_updated_by_admin',
        details: {'uid': user.uid, 'role': user.role.value},
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Uploads a new profile photo and updates the photoUrl column.
  Future<void> updateProfilePhoto(String uid, File image) async {
    try {
      final url = await uploadProfilePhoto(uid, image);
      await db
          .from(DbTables.users)
          .update({'photoUrl': url})
          .eq(DbTables.uidKey, uid);
      await log('profile_photo_updated', details: {'uid': uid});
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException.fromDatabase(e);
    }
  }

  /// Activates or deactivates a user account (admin only).
  ///
  /// Deactivated users are blocked at login in AuthService, and AuthProvider's
  /// live profile stream signs them out immediately if they are already in the
  /// app. This does NOT delete the Auth account — the user can be reactivated.
  Future<void> setActive(String uid, bool isActive) async {
    try {
      await db
          .from(DbTables.users)
          .update({'isActive': isActive})
          .eq(DbTables.uidKey, uid);
      await log(
        isActive ? 'user_activated' : 'user_deactivated',
        details: {'targetUid': uid, 'performedBy': currentUid},
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Schedules a blood test for a donor, including where and how to take it.
  Future<void> scheduleBloodTest(
    String uid, {
    required DateTime date,
    required String hospital,
    required String address,
    required bool isPaid,
    String? cost,
    String? notes,
  }) async {
    try {
      await db
          .from(DbTables.users)
          .update({
            'verificationStatus': 'scheduled',
            'scheduledTestDate': Db.iso(date),
            'scheduledTestHospital': hospital,
            'scheduledTestAddress': address,
            'scheduledTestIsPaid': isPaid,
            'scheduledTestCost': cost,
            'scheduledTestNotes': notes,
          })
          .eq(DbTables.uidKey, uid);

      await log(
        'blood_test_scheduled',
        details: {
          'targetUid': uid,
          'scheduledDate': date.toIso8601String(),
          'hospital': hospital,
          'performedBy': currentUid,
        },
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Approves and verifies a donor's profile.
  ///
  /// The user row update and the donor eligibility update happen in ONE
  /// transaction via the verify_user RPC, so a donor can never end up marked
  /// verified while their eligibility still reflects the unverified state.
  ///
  /// Eligibility itself is still computed here in Dart by EligibilityService —
  /// that rule stays in one place rather than being duplicated in SQL where the
  /// two copies could drift apart.
  Future<void> verifyUser(String uid) async {
    try {
      // 1. Fetch user row
      final userDoc = await getUser(uid);
      if (userDoc == null) {
        throw const AppException(message: 'User profile not found.');
      }

      // 2. Fetch donor row (null for staff/admin accounts)
      final donorDoc = await getDoc(
        db
            .from(DbTables.donors)
            .select()
            .eq(DbTables.uidKey, uid)
            .maybeSingle(),
        DonorModel.fromMap,
        idKey: DbTables.uidKey,
      );

      // 3. Build the verified user representation
      final updatedUser = userDoc.copyWith(
        verificationStatus: 'verified',
        scheduledTestDate: null,
        scheduledTestHospital: null,
        scheduledTestAddress: null,
        scheduledTestIsPaid: null,
        scheduledTestCost: null,
        scheduledTestNotes: null,
        isActive: true,
      );

      // 4. If a donor row exists, recompute eligibility against it
      Map<String, dynamic>? donorPayload;
      if (donorDoc != null) {
        final eligibilityService = EligibilityService();
        final eligibility = eligibilityService.check(
          user: updatedUser,
          donor: donorDoc,
        );
        donorPayload = {
          'isEligible': eligibility.isEligible,
          'ineligibilityReason': eligibility.reason,
          'updatedAt': Db.iso(DateTime.now()),
        };
      }

      // 5. Commit both in one transaction
      await db.rpc(
        DbTables.rpcVerifyUser,
        params: {'p_uid': uid, 'p_donor': donorPayload},
      );

      await log(
        'user_verified',
        details: {'targetUid': uid, 'performedBy': currentUid},
      );
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException.fromDatabase(e);
    }
  }

  /// Cancels a scheduled blood test and reverts the status to pending.
  Future<void> cancelScheduledTest(String uid) async {
    try {
      await db
          .from(DbTables.users)
          .update({
            'verificationStatus': 'pending',
            'scheduledTestDate': null,
            'scheduledTestHospital': null,
            'scheduledTestAddress': null,
            'scheduledTestIsPaid': null,
            'scheduledTestCost': null,
            'scheduledTestNotes': null,
          })
          .eq(DbTables.uidKey, uid);

      await log(
        'blood_test_cancelled',
        details: {'targetUid': uid, 'performedBy': currentUid},
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Deletes a user profile.
  ///
  /// Only the blood_users row is deleted explicitly; the database does the rest:
  ///   • blood_donors and blood_notifications are removed by ON DELETE CASCADE
  ///   • the on_blood_user_deleted trigger removes the Auth account
  ///
  /// That last part is what the onUserDeleted Cloud Function used to do. Doing
  /// it in the database means it cannot be skipped and cannot lag behind, so a
  /// deleted user can never still sign in.
  Future<void> deleteUser(String uid) async {
    try {
      await db.from(DbTables.users).delete().eq(DbTables.uidKey, uid);
      await log(
        'user_deleted',
        details: {'targetUid': uid, 'performedBy': currentUid},
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }
}
