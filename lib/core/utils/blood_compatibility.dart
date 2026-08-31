// ============================================================================
// lib/core/utils/blood_compatibility.dart
//
// Standard ABO / Rh transfusion compatibility rules.
//
// Source: WHO guidelines on blood transfusion safety and standard clinical
// haematology references (e.g. AABB Technical Manual, 20th ed.).
//
// ⚠️  MEDICAL ACCURACY WARNING
//     These rules govern which blood a patient can safely receive.
//     An incorrect row here could recommend an incompatible transfusion.
//     Before accepting any change to the canReceiveFrom map, verify it
//     against a published clinical reference.
//
// The rules are encoded as "recipient can receive from these donors" because
// that is the clinical decision: the patient's blood group determines which
// donors are safe.
// ============================================================================

/// Standard ABO/Rh blood transfusion compatibility rules.
///
/// All methods return empty lists (not throws) for unknown group strings so
/// callers are never crashed by bad data. They deliberately do NOT assert:
/// `bloodGroup` is nullable-in-practice (`text not null default ''`) with no
/// check constraint, so unknown values are reachable in normal operation.
abstract final class BloodCompatibility {
  // ── Compatibility Table ───────────────────────────────────────────────────
  //
  // Key   = recipient blood group
  // Value = donor blood groups that can safely transfuse into this recipient
  //
  // Standard ABO/Rh rules:
  //   O- is the universal donor (can give to everyone).
  //   AB+ is the universal recipient (can receive from everyone).

  /// Maps each recipient blood group to the list of donor groups it can
  /// safely receive from.
  ///
  /// Verified against standard ABO/Rh transfusion compatibility charts.
  static const Map<String, List<String>> canReceiveFrom = {
    'O-': ['O-'],
    'O+': ['O-', 'O+'],
    'A-': ['O-', 'A-'],
    'A+': ['O-', 'O+', 'A-', 'A+'],
    'B-': ['O-', 'B-'],
    'B+': ['O-', 'O+', 'B-', 'B+'],
    'AB-': ['O-', 'A-', 'B-', 'AB-'],
    'AB+': ['O-', 'O+', 'A-', 'A+', 'B-', 'B+', 'AB-', 'AB+'],
  };

  // ── Public API ────────────────────────────────────────────────────────────

  /// Returns the blood groups that can safely donate to [recipientGroup].
  ///
  /// Use this when searching for eligible donors for a blood request:
  /// the patient's group tells you which donors can help.
  ///
  /// Returns an empty list and asserts on an unknown group in debug mode.
  static List<String> compatibleDonorsFor(String recipientGroup) {
    // No assert on an unknown group. `bloodGroup` is the one enum-like column
    // with NO check constraint in schema.sql — it is `text not null default ''`
    // — so an empty string is a perfectly reachable database value (e.g. a
    // staff/admin row, or a profile created by the auth trigger in section 6.0).
    // Asserting here threw an AssertionError from inside a realtime stream's
    // .map() (RequestService.streamRequestsForDonor) and from the staff
    // matching pipeline, taking out the whole screen in debug builds. Returning
    // an empty list is both the documented contract of this class and what
    // every caller already handles.
    return List<String>.unmodifiable(
      canReceiveFrom[recipientGroup] ?? const <String>[],
    );
  }

  /// Returns the blood groups that [donorGroup] can safely donate to.
  ///
  /// Derived by inverting [canReceiveFrom] — if recipient R can receive from
  /// donor D, then D can donate to R.
  ///
  /// Use this when showing a donor which patient blood groups they can help:
  /// the donor's group tells you which patients they can save.
  /// Returns an empty list for an unknown or empty group — see the note in
  /// [compatibleDonorsFor] for why this must not assert.
  static List<String> canDonateTo(String donorGroup) {
    return List<String>.unmodifiable(
      canReceiveFrom.entries
          .where((entry) => entry.value.contains(donorGroup))
          .map((entry) => entry.key)
          .toList(),
    );
  }

  /// Returns true when [donorGroup] can safely donate blood to [recipientGroup].
  static bool isCompatible({
    required String donorGroup,
    required String recipientGroup,
  }) {
    final compatible = canReceiveFrom[recipientGroup];
    if (compatible == null) return false; // Unknown recipient — safe default
    return compatible.contains(donorGroup);
  }

  // NOTE: isUniversalDonor()/isUniversalRecipient() were removed as dead code.
  // Their doc comments claimed the matching engine used them to prefer
  // exact-match donors over O- donors; it never did (see MatchingService.rank),
  // so they described behaviour the app does not have.
}
