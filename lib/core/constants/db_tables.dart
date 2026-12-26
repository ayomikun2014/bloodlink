// ============================================================================
// lib/core/constants/db_tables.dart
//
// ██████████████████████████████████████████████████████████████████████████
// ██  SINGLE SOURCE OF TRUTH FOR ALL SUPABASE TABLE AND BUCKET NAMES      ██
// ██                                                                      ██
// ██  Replaces the old FirestorePaths. Table names MUST ONLY appear in    ██
// ██  this file — never write a raw table string ("blood_users") anywhere ██
// ██  else in lib/. Any service that touches the database imports this.   ██
// ██████████████████████████████████████████████████████████████████████████
//
// WHAT CHANGED FROM FIRESTORE
//   • The nested `blood_system/app/...` structure is gone. Postgres schemas
//     already isolate this app's data, so the nesting that existed purely to
//     keep BloodLink separate from other apps in a shared Firebase project has
//     no job to do here. The `blood_` prefix is kept so the tables stay
//     instantly recognisable in the Supabase dashboard.
//
//   • blood_notifications was a SUBcollection under each user; it is now one
//     flat table filtered by "userId". Every read was already scoped by uid,
//     so behaviour is unchanged.
//
//   • Column names stay camelCase to match the models exactly — see the header
//     of supabase/schema.sql for why.
// ============================================================================

/// Every table, RPC and storage bucket name used by BloodLink.
abstract final class DbTables {
  // ── Tables ────────────────────────────────────────────────────────────────

  /// All user accounts (donors, staff, admins). PK `uid` = Supabase Auth id.
  static const String users = 'blood_users';

  /// Donor-only profile data. PK `uid` = same id as the user row.
  static const String donors = 'blood_donors';

  /// Individual bags/units of blood currently in stock.
  static const String units = 'blood_units';

  /// Blood requests raised by staff on behalf of patients.
  static const String requests = 'blood_requests';

  /// Completed donation records (one per pint actually given).
  static const String donations = 'blood_donations';

  /// In-app notifications, filtered by "userId".
  static const String notifications = 'blood_notifications';

  /// Audit trail: every significant action is logged here.
  static const String logs = 'blood_logs';

  /// Emergency SMS dispatch queue (fires the send-sms-alert Edge Function).
  static const String alerts = 'blood_alerts';

  /// Admin-issued codes that let hospital staff self-register. Reusable until
  /// an admin revokes or deletes the code.
  static const String accessCodes = 'blood_access_codes';

  // ── Primary key columns ───────────────────────────────────────────────────
  //
  // blood_users and blood_donors are keyed by `uid` (mirroring the Auth id, as
  // the Firestore doc ID did); every other table uses a generated `id`.

  static const String uidKey = 'uid';
  static const String idKey = 'id';

  // ── RPC function names ────────────────────────────────────────────────────
  //
  // These replace the Firestore write batches and transactions. Each runs in a
  // single Postgres transaction — see supabase/schema.sql SECTION 4.

  static const String rpcRegisterDonorProfile = 'register_donor_profile';
  static const String rpcRespondToRequest = 'respond_to_request';
  static const String rpcUpdateDonorResponseStatus =
      'update_donor_response_status';
  static const String rpcApproveDonorResponse = 'approve_donor_response';
  static const String rpcDeclineDonorResponse = 'decline_donor_response';
  // record_notified / fulfil_request still exist in schema.sql but have no Dart
  // caller: notify_donors_of_request records notifiedDonorIds itself, and unit
  // counts are advanced by record_donation. Their constants were removed with
  // the wrappers rather than left here looking live.
  static const String rpcRecordDonation = 'record_donation';
  static const String rpcNotifyDonorsOfRequest = 'notify_donors_of_request';
  static const String rpcVerifyUser = 'verify_user';
  static const String rpcCountDonationsThisMonth = 'count_donations_this_month';
  static const String rpcGenerateAccessCode = 'generate_access_code';
  static const String rpcIsAccessCodeValid = 'is_access_code_valid';
  static const String rpcRegisterStaffProfile = 'register_staff_profile';
  static const String rpcNotifyRequestOwner = 'notify_request_owner';

  // ── Edge Functions ────────────────────────────────────────────────────────
  //
  // create-staff was removed: staff accounts are now self-registered using an
  // access code (see rpcRegisterStaffProfile above) instead of an admin
  // creating them through a server-side function.

  // ── Storage ───────────────────────────────────────────────────────────────
  //
  // Firebase used one bucket with folder prefixes; Supabase uses one bucket per
  // kind, so the object name is just "<uid>.jpg". That is what lets the storage
  // policy be the exact same rule as before — "you may only write your own
  // file" — expressed as `name = auth.uid() || '.jpg'`.

  static const String profilePhotoBucket = 'profile-photos';
  static const String bloodTestBucket = 'blood-tests';

  /// Object name for a donor's profile photo within [profilePhotoBucket].
  static String profilePhotoPath(String uid) => '$uid.jpg';

  /// Object name for a donor's blood test result within [bloodTestBucket].
  static String bloodTestPath(String uid) => '$uid.jpg';
}
