// ============================================================================
// lib/core/constants/app_constants.dart
//
// All business rules for BloodLink live here — one place to find and change
// any policy number. When your supervisor asks "why 90 days?", point at this
// file and show them the comment.
// ============================================================================

/// App-wide constants and business rules for BloodLink.
///
/// Change a rule once here and it automatically takes effect everywhere.
/// Never hard-code these values in service or UI files.
abstract final class AppConstants {
  // ── Identity ──────────────────────────────────────────────────────────────

  /// Display name shown in the UI header and notifications.
  static const String appName = 'BloodLink';

  // ── Blood Groups ──────────────────────────────────────────────────────────

  /// All valid ABO/Rh blood groups, in the standard order.
  /// Used for dropdown validation and stock tallying.
  static const List<String> bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  // ── Donor Eligibility Thresholds ──────────────────────────────────────────

  /// Minimum donor age (years). WHO guideline: 17-18 depending on country.
  /// Nigerian NBTS standard: 18.
  static const int minDonorAge = 18;

  /// Maximum donor age (years). Above this, cardiovascular risk rises.
  static const int maxDonorAge = 65;

  /// Minimum donor weight (kg). Below this, the volume removed is unsafe.
  static const double minDonorWeightKg = 50.0;

  /// Minimum cooldown between whole-blood donations (days).
  /// 90 days = ~3 months. This is the WHO/NBTS standard for whole blood.
  static const int donationCooldownDays = 90;

  /// Medical conditions that permanently disqualify a donor.
  /// Checked against the donor's self-reported medicalConditions list.
  /// This list is intentionally conservative — real clinical screening
  /// involves additional questions asked by a healthcare professional.
  static const List<String> disqualifyingConditions = [
    'HIV',
    'Hepatitis B',
    'Hepatitis C',
    'Cancer',
    'Heart disease',
  ];

  // ── Blood Unit / Inventory Rules ──────────────────────────────────────────

  /// Standard collection volume per donation bag (mL).
  /// Typical whole-blood bag: 450 mL ± 10%.
  static const int standardUnitVolumeMl = 450;

  /// Maximum shelf life of whole blood (days from collection).
  /// AABB standard for CPD-anticoagulated whole blood stored at 1–6 °C.
  static const int bloodShelfLifeDays = 42;

  /// Warn the admin when a unit will expire within this many days.
  static const int expiryWarningDays = 7;

  /// Units per blood group that triggers a "low stock" warning banner.
  static const int lowStockThreshold = 5;

  /// Units per blood group that triggers a "critical stock" alert.
  /// At this level the system should immediately notify staff and
  /// auto-search for eligible donors.
  static const int criticalStockThreshold = 2;

  // ── Location / Matching ───────────────────────────────────────────────────

  /// Default radius (km) used when searching for nearby donors.
  /// Donors outside this radius are still shown but ranked lower.
  static const double defaultSearchRadiusKm = 20.0;
}
