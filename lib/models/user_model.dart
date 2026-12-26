// ============================================================================
// lib/models/user_model.dart
//
// Represents one row in the blood_users table.
// PK `uid` = Supabase Auth id (so Auth and the database are always in sync).
//
// All accounts — donors, staff, and admins — share this model.
// Donor-specific data (weight, location, donation history) lives separately
// in DonorModel to keep this row small and fast to read.
// ============================================================================

import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/core/utils/db_parse.dart';

/// A user account in BloodLink.
///
/// Immutable — use [copyWith] to create modified copies.
class UserModel {
  final String uid;
  final String fullName;
  final String email;
  final String phone;

  /// The user's role determines which screens they can access.
  final UserRole role;

  final String bloodGroup;
  final Gender gender;
  final DateTime dateOfBirth;

  /// Supabase Storage public URL. Null until the user uploads a photo.
  final String? photoUrl;

  /// FCM device token. Updated whenever the token refreshes.
  final String? fcmToken;

  /// The hospital name if they are a clinical/hospital staff.
  final String? hospital;

  /// The hospital's GPS location, if they are staff. Captured at registration
  /// and editable later from the raise-request screen.
  final GeoPoint? hospitalLocation;

  /// Admins can deactivate accounts. Deactivated users cannot log in.
  final bool isActive;

  final DateTime createdAt;

  /// The donor's verification status: 'pending', 'verified', 'scheduled'.
  final String verificationStatus;

  /// Supabase Storage public URL for the donor's uploaded blood test result.
  final String? bloodTestUrl;

  /// The date/time of a scheduled blood test set by the admin.
  final DateTime? scheduledTestDate;

  /// Details of the admin-scheduled blood test, shown to the donor at home.
  final String? scheduledTestHospital;
  final String? scheduledTestAddress;

  /// Whether the donor has to pay for the scheduled test (false = free).
  final bool? scheduledTestIsPaid;

  /// Human-readable cost (e.g. "₦5,000"), only meaningful when [scheduledTestIsPaid].
  final String? scheduledTestCost;

  /// Any extra instructions for the donor (what to bring, fasting, etc.).
  final String? scheduledTestNotes;

  const UserModel({
    required this.uid,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.role,
    required this.bloodGroup,
    required this.gender,
    required this.dateOfBirth,
    this.photoUrl,
    this.fcmToken,
    this.hospital,
    this.hospitalLocation,
    required this.isActive,
    required this.createdAt,
    required this.verificationStatus,
    this.bloodTestUrl,
    this.scheduledTestDate,
    this.scheduledTestHospital,
    this.scheduledTestAddress,
    this.scheduledTestIsPaid,
    this.scheduledTestCost,
    this.scheduledTestNotes,
  });

  // ── Database ──────────────────────────────────────────────────────────────

  /// Constructs a [UserModel] from a blood_users row.
  ///
  /// [map] is the row data. [id] is the primary key (= Auth uid).
  factory UserModel.fromMap(Map<String, dynamic> map, String id) {
    return UserModel(
      uid: id,
      fullName:
          map['fullName'] as String? ??
          map['full_name'] as String? ??
          map['name'] as String? ??
          map['displayName'] as String? ??
          map['display_name'] as String? ??
          '',
      email: map['email'] as String? ?? '',
      phone:
          map['phone'] as String? ??
          map['phone_number'] as String? ??
          map['phoneNumber'] as String? ??
          '',
      role: UserRole.fromString(
        map['role'] as String? ??
            map['user_role'] as String? ??
            map['providerType'] as String? ??
            map['provider_type'] as String?,
      ),
      bloodGroup:
          map['bloodGroup'] as String? ?? map['blood_group'] as String? ?? '',
      gender: Gender.fromString(
        map['gender'] as String? ?? map['sex'] as String?,
      ),
      dateOfBirth: Db.dateOr(
        map['dateOfBirth'] ?? map['date_of_birth'] ?? map['dob'],
        DateTime(1990),
      ),
      photoUrl:
          map['photoUrl'] as String? ??
          map['photo_url'] as String? ??
          map['avatar_url'] as String?,
      fcmToken: map['fcmToken'] as String? ?? map['fcm_token'] as String?,
      hospital:
          map['hospital'] as String? ??
          map['hospitalName'] as String? ??
          map['hospital_name'] as String?,
      hospitalLocation: GeoPoint.fromJson(
        map['hospitalLocation'] ?? map['hospital_location'],
      ),
      isActive: Db.boolOr(map['isActive'] ?? map['is_active'], true),
      createdAt: Db.dateOr(
        map['createdAt'] ?? map['created_at'],
        DateTime.now(),
      ),
      verificationStatus:
          map['verificationStatus'] as String? ??
          map['verification_status'] as String? ??
          'pending',
      bloodTestUrl:
          map['bloodTestUrl'] as String? ?? map['blood_test_url'] as String?,
      scheduledTestDate: Db.date(
        map['scheduledTestDate'] ?? map['scheduled_test_date'],
      ),
      scheduledTestHospital:
          map['scheduledTestHospital'] as String? ??
          map['scheduled_test_hospital'] as String?,
      scheduledTestAddress:
          map['scheduledTestAddress'] as String? ??
          map['scheduled_test_address'] as String?,
      scheduledTestIsPaid: Db.boolOrNull(
        map['scheduledTestIsPaid'] ?? map['scheduled_test_is_paid'],
      ),
      scheduledTestCost:
          map['scheduledTestCost'] as String? ??
          map['scheduled_test_cost'] as String?,
      scheduledTestNotes:
          map['scheduledTestNotes'] as String? ??
          map['scheduled_test_notes'] as String?,
    );
  }

  /// Converts this model to a map suitable for writing to blood_users.
  ///
  /// Enums are stored as their [.value] strings.
  /// DateTimes are stored as ISO8601 UTC strings (timestamptz columns).
  ///
  /// The key names match the database column names exactly — see the header of
  /// supabase/schema.sql for why the columns are camelCase.
  Map<String, dynamic> toMap() {
    return {
      'fullName': fullName,
      'email': email,
      'phone': phone,
      'role': role.value,
      'bloodGroup': bloodGroup,
      'gender': gender.value,
      'dateOfBirth': Db.iso(dateOfBirth),
      'photoUrl': photoUrl,
      'fcmToken': fcmToken,
      'hospital': hospital,
      'hospitalLocation': hospitalLocation?.toJson(),
      'isActive': isActive,
      'createdAt': Db.iso(createdAt),
      'verificationStatus': verificationStatus,
      'bloodTestUrl': bloodTestUrl,
      'scheduledTestDate': Db.iso(scheduledTestDate),
      'scheduledTestHospital': scheduledTestHospital,
      'scheduledTestAddress': scheduledTestAddress,
      'scheduledTestIsPaid': scheduledTestIsPaid,
      'scheduledTestCost': scheduledTestCost,
      'scheduledTestNotes': scheduledTestNotes,
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  UserModel copyWith({
    String? fullName,
    String? email,
    String? phone,
    UserRole? role,
    String? bloodGroup,
    Gender? gender,
    DateTime? dateOfBirth,
    String? photoUrl,
    bool clearPhotoUrl = false,
    String? fcmToken,
    bool? isActive,
    DateTime? createdAt,
    String? verificationStatus,
    String? bloodTestUrl,
    bool clearBloodTestUrl = false,
    DateTime? scheduledTestDate,
    String? scheduledTestHospital,
    String? scheduledTestAddress,
    bool? scheduledTestIsPaid,
    String? scheduledTestCost,
    String? scheduledTestNotes,
    bool clearScheduledTest = false,
    String? hospital,
    GeoPoint? hospitalLocation,
  }) {
    return UserModel(
      uid: uid,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      gender: gender ?? this.gender,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      photoUrl: clearPhotoUrl ? null : photoUrl ?? this.photoUrl,
      fcmToken: fcmToken ?? this.fcmToken,
      hospital: hospital ?? this.hospital,
      hospitalLocation: hospitalLocation ?? this.hospitalLocation,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      bloodTestUrl: clearBloodTestUrl
          ? null
          : bloodTestUrl ?? this.bloodTestUrl,
      scheduledTestDate: clearScheduledTest
          ? null
          : scheduledTestDate ?? this.scheduledTestDate,
      scheduledTestHospital: clearScheduledTest
          ? null
          : scheduledTestHospital ?? this.scheduledTestHospital,
      scheduledTestAddress: clearScheduledTest
          ? null
          : scheduledTestAddress ?? this.scheduledTestAddress,
      scheduledTestIsPaid: clearScheduledTest
          ? null
          : scheduledTestIsPaid ?? this.scheduledTestIsPaid,
      scheduledTestCost: clearScheduledTest
          ? null
          : scheduledTestCost ?? this.scheduledTestCost,
      scheduledTestNotes: clearScheduledTest
          ? null
          : scheduledTestNotes ?? this.scheduledTestNotes,
    );
  }

  // ── Convenience getters ───────────────────────────────────────────────────

  bool get isDonor => role == UserRole.donor;
  bool get isStaff => role == UserRole.staff;
  bool get isAdmin => role == UserRole.admin;

  /// Display name alias for fullName or email fallback.
  String get displayName => fullName.isNotEmpty ? fullName : email;

  /// Provider type alias for role display name.
  String get providerType => role.displayName;

  /// Computed age in years (uses DateHelper so the logic is tested once).
  int get age => DateHelper.ageFrom(dateOfBirth);

  // ── Placeholder ───────────────────────────────────────────────────────────

  /// An empty/uninitialised user used as the initial state in providers
  /// before the auth stream delivers the real user.
  ///
  /// IMPORTANT: [isActive] is intentionally `false` here so that any accidental
  /// use of this sentinel before the real user loads fails safely. However,
  /// auth_gate.dart MUST check [isEmpty] BEFORE checking [isActive], or this
  /// sentinel will briefly show the "Account Deactivated" screen. Do not
  /// reorder those guards.
  factory UserModel.empty() => UserModel(
    uid: '',
    fullName: '',
    email: '',
    phone: '',
    role: UserRole.donor,
    bloodGroup: '',
    gender: Gender.male,
    dateOfBirth: DateTime(1990),
    isActive: false,
    createdAt: DateTime.now(),
    verificationStatus: 'pending',
  );

  /// True when this instance is the empty placeholder.
  bool get isEmpty => uid.isEmpty;
  bool get isNotEmpty => uid.isNotEmpty;

  @override
  String toString() =>
      'UserModel(uid: $uid, name: $fullName, role: ${role.value}, verificationStatus: $verificationStatus, hospital: $hospital)';
}
