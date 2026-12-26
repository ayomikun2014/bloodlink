// ============================================================================
// lib/services/auth_service.dart
//
// Handles Supabase Authentication + the linked blood_users / blood_donors rows.
//
// SECURITY DESIGN:
//   - registerDonor() ALWAYS results in role = donor. The client cannot choose
//     staff or admin. This is now enforced TWICE: once here, and again inside
//     the register_donor_profile() SQL function, which overwrites whatever role
//     it is handed with 'donor'. Even a tampered client cannot escalate.
//   - registerStaff() ALWAYS results in role = staff, enforced the same way —
//     by the register_staff_profile() SQL function, not by the client. Staff
//     accounts are self-registered using an admin-issued access code (see the
//     "Staff self-registration" section below); admin accounts are never
//     self-registerable at all — the admin is created once from the Supabase
//     dashboard, see SUPABASE_SETUP.md step 4.
//
// ATOMIC WRITE:
//   registerDonor() writes BOTH the user row AND the donor row inside one
//   Postgres transaction (register_donor_profile). If either fails, NEITHER is
//   committed — so a signed-in account with no profile is impossible. This is
//   the same guarantee the old Firestore batch gave, enforced by the database
//   rather than by the client.
// ============================================================================

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/services/notification_service.dart';
import 'package:bloodlink/services/supabase_service.dart';

/// Manages authentication and the creation/retrieval of user accounts.
class AuthService extends SupabaseService {
  // ── Auth state ────────────────────────────────────────────────────────────

  /// Stream of auth state changes.
  ///
  /// Emits the [User] on sign-in and null on sign-out.
  /// The AuthProvider listens to this to drive the root navigation decision.
  Stream<User?> get authStateChanges =>
      auth.onAuthStateChange.map((event) => event.session?.user);

  /// Real-time stream of the signed-in user's own profile row.
  ///
  /// AuthProvider uses this to react instantly when an admin deactivates or
  /// deletes the account while the user is using the app.
  Stream<UserModel?> streamUserDoc(String uid) => streamDoc(
    db
        .from(DbTables.users)
        .stream(primaryKey: [DbTables.uidKey])
        .eq(DbTables.uidKey, uid),
    UserModel.fromMap,
    idKey: DbTables.uidKey,
  );

  // ── Registration ──────────────────────────────────────────────────────────

  /// Throws unless the Supabase client is now authenticated AS [uid].
  ///
  /// Both registration RPCs key the profile row on `auth.uid()` rather than on
  /// a uid supplied by the client — that is deliberate, and it is what stops a
  /// client writing a profile onto somebody else's account. The consequence is
  /// that if the session has NOT switched to the account just created, the RPC
  /// would happily write the new registrant's details onto whoever is currently
  /// signed in, silently corrupting their profile.
  ///
  /// That is not hypothetical: registering a second staff member from a device
  /// still signed in as the first one overwrote the first one's profile.
  ///
  /// signUp() fails to establish a session in two cases:
  ///   • "Confirm email" is ON in Supabase Auth (see SUPABASE_SETUP.md step 3) —
  ///     signUp then returns a user but no session at all;
  ///   • a different user was already signed in on this device.
  void _assertSessionSwitchedTo(String uid) {
    final activeUid = auth.currentUser?.id;
    if (activeUid == uid) return;

    throw AppException(
      message: activeUid == null
          ? 'Your account was created but you were not signed in automatically. '
                'Turn OFF "Confirm email" in Supabase Auth settings, then sign in.'
          : 'Please sign out of the current account before registering a new one.',
      code: 'session-not-switched',
    );
  }

  /// Registers a new donor account.
  ///
  /// Steps:
  ///   1. Verifies the phone number is not already taken.
  ///   2. Creates the Supabase Auth user with email + password.
  ///   3. In ONE transaction, writes blood_users (role forced to donor) and
  ///      blood_donors.
  ///   4. Logs the registration event.
  ///   5. Returns the created [UserModel].
  Future<UserModel> registerDonor({
    required String fullName,
    required String email,
    required String password,
    required String phone,
    required String bloodGroup,
    required Gender gender,
    required DateTime dateOfBirth,
    required double weightKg,
    required String address,
    GeoPoint? location,
    String? bloodTestUrl,
  }) async {
    try {
      // Step 1 — Check if phone is already registered.
      // There is also a unique index on the column, so this check is for the
      // friendly message; the index is what actually guarantees uniqueness.
      if (await isPhoneRegistered(phone)) {
        throw const AppException(
          message:
              'This phone number is already registered to another account.',
          code: 'phone-already-in-use',
        );
      }

      // Step 2 — Create the Auth account.
      //
      // NOTE: this requires "Confirm email" to be OFF in the Supabase dashboard
      // (Authentication -> Providers -> Email). With it on, signUp returns no
      // session, auth.uid() is null, and the profile insert in step 3 fails the
      // RLS check. See SUPABASE_SETUP.md step 3.
      final response = await auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'full_name': fullName,
          'fullName': fullName,
          'display_name': fullName,
          'displayName': fullName,
          'phone': phone,
          'phone_number': phone,
          'role': UserRole.donor.value,
          'provider_type': UserRole.donor.value,
          'providerType': UserRole.donor.value,
        },
      );

      final authUser = response.user;
      if (authUser == null) {
        throw const AppException(
          message: 'Could not create your account. Please try again.',
          code: 'signup-failed',
        );
      }
      final uid = authUser.id;
      _assertSessionSwitchedTo(uid);

      // Retrieve the device FCM token immediately so push notifications
      // (e.g. the welcome message) can be delivered from the first instant.
      // Bounded: on web, getToken() called against a service worker that
      // failed to register can hang the underlying JS promise indefinitely
      // instead of rejecting. This is the very first await in registration,
      // so an unbounded hang here left the whole sign-up stuck with no error
      // and nothing further printed.
      String? fcmToken;
      try {
        fcmToken = await FirebaseMessaging.instance.getToken().timeout(
          const Duration(seconds: 6),
        );
      } catch (e) {
        debugPrint('Error retrieving FCM token in registerDonor: $e');
      }

      // Step 3 — Build both models
      final now = DateTime.now();
      final userModel = UserModel(
        uid: uid,
        fullName: fullName,
        email: email.trim().toLowerCase(),
        phone: phone,
        role: UserRole.donor, // ALWAYS donor — never from user input
        bloodGroup: bloodGroup,
        gender: gender,
        dateOfBirth: dateOfBirth,
        isActive: true,
        createdAt: now,
        verificationStatus: 'pending',
        bloodTestUrl: bloodTestUrl,
        fcmToken: fcmToken,
      );

      final donorModel = DonorModel.initial(
        uid: uid,
        weightKg: weightKg,
        address: address,
        location: location,
      );

      // Step 4 — Write both rows atomically
      // `uid` is sent explicitly (UserModel.toMap omits it) purely so the RPC
      // can verify it matches auth.uid() and fail loudly on a mismatch — the
      // row is still keyed on auth.uid() server-side, never on this value.
      await db.rpc(
        DbTables.rpcRegisterDonorProfile,
        params: {
          'p_user': {...userModel.toMap(), 'uid': uid},
          'p_donor': donorModel.toMap(),
        },
      );

      // Step 5 — Audit log (fire and forget)
      await log('donor_registered', details: {'uid': uid, 'email': email});

      // NOTE: no welcome SMS here — SMS now only fires once an admin actually
      // approves the account (see UserProvider.verifyUser), not at signup.

      return userModel;
    } on AppException {
      rethrow;
    } on AuthException catch (e) {
      throw AppException.fromAuth(e);
    } on PostgrestException catch (e) {
      throw AppException(
        message: e.message.isNotEmpty
            ? e.message
            : 'A database error occurred.',
        code: e.code,
      );
    } catch (e, stack) {
      // Anything landing here is neither an Auth nor a Postgrest error, which
      // is exactly what produces the generic "check your connection" message
      // — and that message alone gives no way to tell a real network failure
      // apart from a client-side bug. Print the real type and stack so it
      // shows up in the run console instead of being silently discarded.
      debugPrint('registerDonor: unhandled ${e.runtimeType}: $e\n$stack');
      throw AppException.fromDatabase(e);
    }
  }

  // ── Existence checks ──────────────────────────────────────────────────────
  //
  // These call SECURITY DEFINER functions rather than selecting blood_users,
  // because RLS (correctly) stops an anonymous visitor reading that table.
  // The functions return only a boolean.

  /// Whether [phone] already belongs to an account.
  Future<bool> isPhoneRegistered(String phone) async {
    try {
      final result = await db.rpc(
        'is_phone_registered',
        params: {'p_phone': phone},
      );
      return result == true;
    } catch (_) {
      // A failed check must not block registration — the unique index still
      // rejects a genuine duplicate at insert time.
      return false;
    }
  }

  /// Whether [email] already belongs to an account.
  Future<bool> isEmailRegistered(String email) async {
    try {
      final result = await db.rpc(
        'is_email_registered',
        params: {'p_email': email.trim().toLowerCase()},
      );
      return result == true;
    } catch (_) {
      return false;
    }
  }

  // ── Sign in ───────────────────────────────────────────────────────────────

  /// Signs in an existing user and returns their [UserModel].
  ///
  /// Throws [AppException] if:
  ///   - Credentials are wrong (wrapped from AuthException)
  ///   - The profile row doesn't exist (data inconsistency)
  ///   - The account has been deactivated by an admin
  Future<UserModel> login(String email, String password) async {
    try {
      final response = await auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );

      final authUser = response.user;
      if (authUser == null) {
        throw const AppException(
          message: 'Incorrect email or password.',
          code: 'invalid-credential',
        );
      }

      // Fetch the profile row
      final userModel = await getDoc(
        db
            .from(DbTables.users)
            .select()
            .eq(DbTables.uidKey, authUser.id)
            .maybeSingle(),
        UserModel.fromMap,
        idKey: DbTables.uidKey,
      );

      if (userModel == null) {
        // Auth account exists but the profile row is missing — data inconsistency
        await auth.signOut();
        throw const AppException(
          message: 'Account data not found. Please contact support.',
          code: 'user-doc-missing',
        );
      }

      if (!userModel.isActive) {
        await auth.signOut();
        throw const AppException(
          message: 'Your account has been deactivated. Please contact support.',
          code: 'account-deactivated',
        );
      }

      return userModel;
    } on AppException {
      rethrow;
    } on AuthException catch (e) {
      throw AppException.fromAuth(e);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Current user ──────────────────────────────────────────────────────────

  /// Fetches the profile row for the currently signed-in user.
  ///
  /// Returns null when no user is signed in or the row is missing.
  Future<UserModel?> fetchCurrentUser() async {
    final uid = currentUid;
    if (uid == null) return null;
    return getDoc(
      db.from(DbTables.users).select().eq(DbTables.uidKey, uid).maybeSingle(),
      UserModel.fromMap,
      idKey: DbTables.uidKey,
    );
  }

  // ── Sign out ──────────────────────────────────────────────────────────────

  /// Signs out the current user.
  ///
  /// Also clears the FCM token so the device stops receiving push notifications
  /// for this account after sign-out — otherwise the next person to use the
  /// phone would get the previous user's blood request alerts.
  Future<void> logout() async {
    try {
      final uid = currentUid;
      if (uid != null) {
        await db
            .from(DbTables.users)
            .update({'fcmToken': null})
            .eq(DbTables.uidKey, uid);
      }
      await auth.signOut();
    } catch (e) {
      // Sign-out should never block — log and continue
      await log('logout_error', details: {'error': e.toString()});
      try {
        await auth.signOut();
      } catch (_) {}
    }
  }

  // ── Password reset ────────────────────────────────────────────────────────

  /// Sends a password reset email.
  Future<void> sendPasswordReset(String email) async {
    try {
      await auth.resetPasswordForEmail(email.trim());
    } on AuthException catch (e) {
      throw AppException.fromAuth(e);
    } catch (e) {
      throw AppException.unexpected(e);
    }
  }

  // ── FCM token ─────────────────────────────────────────────────────────────

  /// Saves or refreshes the FCM token on the user's profile row.
  ///
  /// Called by NotificationService on init and whenever the token rotates.
  Future<void> saveFcmToken(String uid, String? token) async {
    try {
      await db
          .from(DbTables.users)
          .update({'fcmToken': token})
          .eq(DbTables.uidKey, uid);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Targeted profile updates ──────────────────────────────────────────────
  //
  // AuthProvider needs to write a handful of fields on the signed-in user's own
  // rows (the blood test URL after upload, initial eligibility after
  // registration). These two helpers exist so it can do that without importing
  // DbTables — table names stay confined to the service layer, which is the
  // same rule the old FirestorePaths file enforced.

  /// Updates specific columns on a user's own profile row.
  Future<void> updateUserFields(String uid, Map<String, dynamic> fields) async {
    try {
      await db.from(DbTables.users).update(fields).eq(DbTables.uidKey, uid);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Updates specific columns on a donor's own profile row.
  Future<void> updateDonorFields(
    String uid,
    Map<String, dynamic> fields,
  ) async {
    try {
      await db.from(DbTables.donors).update(fields).eq(DbTables.uidKey, uid);
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Staff self-registration ───────────────────────────────────────────────
  //
  // Replaces the old admin-creates-staff flow entirely. An admin generates an
  // access code (Admin → Staff → Access Codes) and shares it with their team;
  // anyone with a valid code can register themselves as staff from the
  // "Hospital Staff" tab on the register screen. The admin can revoke or
  // delete the code at any time to cut off new registrations — existing staff
  // accounts are unaffected either way.
  //
  // This can NEVER produce an admin account: register_staff_profile() forces
  // role = 'staff' server-side regardless of what is sent. Admin accounts stay
  // a deliberate, manual action (SUPABASE_SETUP.md step 4).

  /// Whether [code] is currently a valid, active access code.
  ///
  /// Call this before [registerStaff] so a mistyped or revoked code fails with
  /// a friendly message immediately, rather than after an Auth account has
  /// already been created.
  Future<bool> isAccessCodeValid(String code) async {
    try {
      final result = await db.rpc(
        DbTables.rpcIsAccessCodeValid,
        params: {'p_code': code},
      );
      return result == true;
    } catch (_) {
      return false;
    }
  }

  /// Registers a new hospital staff account using an access code.
  ///
  /// Steps (mirrors registerDonor's shape):
  ///   1. Checks the phone number is not already taken.
  ///   2. Creates the Auth account.
  ///   3. Calls register_staff_profile, which re-validates and consumes the
  ///      code and inserts the profile row IN ONE transaction — so a code
  ///      revoked at the exact instant someone registers with it can't leave
  ///      behind a staff account created on a code that's no longer valid.
  ///   4. Logs the registration event.
  ///
  /// The role is ALWAYS forced to [UserRole.staff] by the database function —
  /// never trust a value passed in from the UI for this.
  Future<UserModel> registerStaff({
    required String fullName,
    required String email,
    required String password,
    required String phone,
    required String bloodGroup,
    required Gender gender,
    required DateTime dateOfBirth,
    required String hospital,
    GeoPoint? hospitalLocation,
    required String accessCode,
  }) async {
    try {
      // Step 1 — Check if phone is already registered
      if (await isPhoneRegistered(phone)) {
        throw const AppException(
          message:
              'This phone number is already registered to another account.',
          code: 'phone-already-in-use',
        );
      }

      // Step 2 — Create the Auth account.
      // NOTE: same "Confirm email" requirement as registerDonor — see there.
      final response = await auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'full_name': fullName,
          'fullName': fullName,
          'display_name': fullName,
          'displayName': fullName,
          'phone': phone,
          'phone_number': phone,
          'role': UserRole.staff.value,
          'provider_type': UserRole.staff.value,
          'providerType': UserRole.staff.value,
          'hospital': hospital,
        },
      );

      final authUser = response.user;
      if (authUser == null) {
        throw const AppException(
          message: 'Could not create your account. Please try again.',
          code: 'signup-failed',
        );
      }
      final uid = authUser.id;
      _assertSessionSwitchedTo(uid);

      // Bounded — see the note in registerDonor().
      String? fcmToken;
      try {
        fcmToken = await FirebaseMessaging.instance.getToken().timeout(
          const Duration(seconds: 6),
        );
      } catch (e) {
        debugPrint('Error retrieving FCM token in registerStaff: $e');
      }

      final now = DateTime.now();
      final userModel = UserModel(
        uid: uid,
        fullName: fullName,
        email: email.trim().toLowerCase(),
        phone: phone,
        role: UserRole.staff, // ALWAYS staff — the database enforces this too
        bloodGroup: bloodGroup,
        gender: gender,
        dateOfBirth: dateOfBirth,
        hospital: hospital,
        hospitalLocation: hospitalLocation,
        isActive: true,
        createdAt: now,
        verificationStatus: 'verified',
        fcmToken: fcmToken,
      );

      // Step 3 — Validate the code, consume it, and write the profile row —
      // all inside one transaction.
      try {
        // See the note in registerDonor: `uid` is sent only so the RPC can
        // verify it against auth.uid() and reject a session mismatch.
        await db.rpc(
          DbTables.rpcRegisterStaffProfile,
          params: {
            'p_code': accessCode,
            'p_user': {...userModel.toMap(), 'uid': uid},
          },
        );
      } on PostgrestException catch (e) {
        if (e.code == 'P0002') {
          throw AppException(message: e.message, code: 'invalid-access-code');
        }
        rethrow;
      }

      // Step 4 — Audit log (fire and forget)
      await log('staff_self_registered', details: {'uid': uid, 'email': email});

      // Staff have no separate admin-approval step — the access code IS the
      // vetting (see the header comment on this method) — so registration
      // itself is their "approved" moment, unlike donors.
      unawaited(
        NotificationService(
          this,
        ).sendSms(type: 'account_approved', phone: phone, fullName: fullName),
      );

      return userModel;
    } on AppException {
      rethrow;
    } on AuthException catch (e) {
      throw AppException.fromAuth(e);
    } on PostgrestException catch (e) {
      throw AppException(
        message: e.message.isNotEmpty
            ? e.message
            : 'A database error occurred.',
        code: e.code,
      );
    } catch (e, stack) {
      // Anything landing here is neither an Auth nor a Postgrest error, which
      // is exactly what produces the generic "check your connection" message
      // — and that message alone gives no way to tell a real network failure
      // apart from a client-side bug. Print the real type and stack so it
      // shows up in the run console instead of being silently discarded.
      debugPrint('registerStaff: unhandled ${e.runtimeType}: $e\n$stack');
      throw AppException.fromDatabase(e);
    }
  }
}
