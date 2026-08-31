// ============================================================================
// lib/core/utils/validators.dart
//
// Form field validators compatible with Flutter's TextFormField.validator.
// Each method returns null when the value is VALID, or a String error message
// when it is INVALID — the standard Flutter form contract.
//
// Used on every form screen: registration, blood request, donor profile, etc.
// Write the logic once here, reuse it in ten screens.
// ============================================================================

import 'package:bloodlink/core/constants/app_constants.dart';

/// Static form validators for every input type used in BloodLink.
abstract final class Validators {
  // ── Primitives ────────────────────────────────────────────────────────────

  /// Ensures a field is not empty or whitespace.
  ///
  /// [field] is the human-readable field name used in the error message.
  static String? required(String? v, [String field = 'This field']) {
    if (v == null || v.trim().isEmpty) return '$field is required.';
    return null;
  }

  // ── Auth Fields ───────────────────────────────────────────────────────────

  /// Validates an email address using a standard RFC 5322 simplified regex.
  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Email is required.';
    // Matches user@domain.tld — allows subdomains and common TLD lengths
    final regex = RegExp(
      r"^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$",
    );
    if (!regex.hasMatch(v.trim())) return 'Please enter a valid email address.';
    return null;
  }

  /// Minimum 6 characters as required by Firebase Auth.
  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Password is required.';
    if (v.length < 6) return 'Password must be at least 6 characters.';
    return null;
  }

  /// Checks that the confirmation field matches the original password.
  static String? confirmPassword(String? v, String original) {
    final baseError = password(v);
    if (baseError != null) return baseError;
    if (v != original) return 'Passwords do not match.';
    return null;
  }

  // ── Contact ───────────────────────────────────────────────────────────────

  /// Validates Nigerian mobile phone numbers strictly.
  /// 
  /// Step a: Strip all empty spaces, hyphens, or special characters.
  /// Step b: If a user accidentally types a leading '0', programmatically slice it off.
  /// Step c: Ensure the core string is exactly 10 digits and starts strictly with 7, 8, or 9.
  /// Step d: If it fails, returns a user-friendly UI validation error message.
  static String? phone(String? v) {
    if (v == null || v.trim().isEmpty) return 'Phone number is required.';
    
    // Step a: Strip all spaces, hyphens, parentheses, plus, and other special characters
    var cleaned = v.trim().replaceAll(RegExp(r'[\s\-\(\)\+\.]'), '');
    
    // Step b: If a user accidentally types a leading '0' (e.g., '0803...'), slice it off
    if (cleaned.startsWith('0')) {
      cleaned = cleaned.substring(1);
    }
    
    // Step c: Run regex to check if exactly 10 digits and starts with 7, 8, or 9
    final regex = RegExp(r'^[789]\d{9}$');
    if (!regex.hasMatch(cleaned)) {
      return 'Enter a valid 10-digit number starting with 7, 8, or 9 (e.g. 8031234567).';
    }
    
    return null;
  }

  /// Normalizes a valid Nigerian phone number to pure 13-digit international format (e.g., 2348031234567).
  /// Step e: Prepend the static '234' string to the front.
  static String normalizeNigerianPhone(String v) {
    var cleaned = v.trim().replaceAll(RegExp(r'[\s\-\(\)\+\.]'), '');
    if (cleaned.startsWith('234') && cleaned.length == 13) {
      return cleaned;
    }
    if (cleaned.startsWith('0')) {
      cleaned = cleaned.substring(1);
    }
    return '234$cleaned';
  }

  // ── Person ────────────────────────────────────────────────────────────────

  /// Full name: at least two words, letters/hyphens/apostrophes only.
  static String? fullName(String? v) {
    if (v == null || v.trim().isEmpty) return 'Full name is required.';
    final trimmed = v.trim();
    // Must contain at least one space separating two non-empty words
    final wordRegex = RegExp(r"^[a-zA-Z][a-zA-Z'\-]*(?: [a-zA-Z][a-zA-Z'\-]*)+$");
    if (!wordRegex.hasMatch(trimmed)) {
      return 'Please enter your first and last name (letters, hyphens, apostrophes only).';
    }
    return null;
  }

  // ── Donor-specific ────────────────────────────────────────────────────────

  /// Weight: numeric value between 30 and 200 kg.
  ///
  /// We allow 30 as the lower bound here (not [AppConstants.minDonorWeightKg])
  /// so the field accepts input that EligibilityService will then reject with a
  /// richer, context-aware message. The validator only checks format.
  static String? weight(String? v) {
    if (v == null || v.trim().isEmpty) return 'Weight is required.';
    final parsed = double.tryParse(v.trim());
    if (parsed == null) return 'Please enter a valid number (e.g. 65.5).';
    if (parsed < 30 || parsed > 200) return 'Weight must be between 30 and 200 kg.';
    return null;
  }

  // ── Blood Request ─────────────────────────────────────────────────────────

  /// Units needed: integer between 1 and 20.
  static String? unitsNeeded(String? v) {
    if (v == null || v.trim().isEmpty) return 'Number of units is required.';
    final parsed = int.tryParse(v.trim());
    if (parsed == null) return 'Please enter a whole number.';
    if (parsed < 1) return 'At least 1 unit must be requested.';
    if (parsed > 20) return 'Cannot request more than 20 units at once.';
    return null;
  }

  /// Validates that the selected blood group is one of the known ABO/Rh groups.
  static String? bloodGroup(String? v) {
    if (v == null || v.trim().isEmpty) return 'Blood group is required.';
    if (!AppConstants.bloodGroups.contains(v.trim())) {
      return 'Please select a valid blood group.';
    }
    return null;
  }
}
