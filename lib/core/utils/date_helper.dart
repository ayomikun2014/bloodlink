// ============================================================================
// lib/core/utils/date_helper.dart
//
// All date arithmetic for BloodLink lives here — blood expiry, donation
// cooldowns, age checks, human-readable timestamps.
//
// Centralising this means one bug fix, not five. It also makes every rule
// trivially unit-testable without any Firebase dependency.
// ============================================================================

import 'package:intl/intl.dart';
import 'package:bloodlink/core/constants/app_constants.dart';

/// Date and time utilities used across every layer of BloodLink.
abstract final class DateHelper {
  // ── Formatters (lazy, created once) ──────────────────────────────────────
  static final DateFormat _dateFormat = DateFormat('d MMM yyyy');
  static final DateFormat _dateTimeFormat = DateFormat('d MMM yyyy, h:mm a');
  static final DateFormat _monthFormat = DateFormat('MMM yyyy');

  // ── Age ───────────────────────────────────────────────────────────────────

  /// Calculates the user's age in completed years from their date of birth.
  static int ageFrom(DateTime dob) {
    final now = DateTime.now();
    int age = now.year - dob.year;
    // Subtract a year if the birthday hasn't occurred yet this year
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age;
  }

  // ── Formatting ────────────────────────────────────────────────────────────

  /// Returns a date string like `13 Jul 2026`.
  static String formatDate(DateTime d) => _dateFormat.format(d);

  /// Returns a date-time string like `13 Jul 2026, 4:30 PM`.
  static String formatDateTime(DateTime d) => _dateTimeFormat.format(d);

  /// Returns a month string like `Jul 2026` — used in analytics trend charts.
  static String formatMonth(DateTime d) => _monthFormat.format(d);

  /// Returns a human-readable relative time string.
  ///
  /// Examples: 'just now', '5 min ago', '2 hours ago', '3 days ago',
  ///           '2 weeks ago', 'on 13 Jul 2026' (for anything older than a month)
  static String timeAgo(DateTime d) {
    final diff = DateTime.now().difference(d);

    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes;
      return '$m min ago';
    }
    if (diff.inHours < 24) {
      final h = diff.inHours;
      return '$h ${h == 1 ? 'hour' : 'hours'} ago';
    }
    if (diff.inDays < 7) {
      final d2 = diff.inDays;
      return '$d2 ${d2 == 1 ? 'day' : 'days'} ago';
    }
    if (diff.inDays < 30) {
      final w = (diff.inDays / 7).floor();
      return '$w ${w == 1 ? 'week' : 'weeks'} ago';
    }
    // Older than a month — show the actual date for clarity
    return 'on ${formatDate(d)}';
  }

  // ── Day Arithmetic ────────────────────────────────────────────────────────

  /// Days until [d] from now. Negative if [d] is in the past.
  static int daysUntil(DateTime d) =>
      d.difference(DateTime.now()).inDays;

  /// Days since [d] (positive when [d] is in the past).
  static int daysSince(DateTime d) =>
      DateTime.now().difference(d).inDays;

  // ── Blood Expiry ──────────────────────────────────────────────────────────

  /// Computes the expiry date of a blood unit collected on [collectionDate].
  ///
  /// Standard shelf life = [AppConstants.bloodShelfLifeDays] (42 days for
  /// whole blood stored in CPD anticoagulant at 1–6 °C).
  static DateTime expiryFrom(DateTime collectionDate) =>
      collectionDate.add(Duration(days: AppConstants.bloodShelfLifeDays));

  /// Returns true if [expiry] is in the past.
  static bool isExpired(DateTime expiry) =>
      DateTime.now().isAfter(expiry);

  /// Returns true if [expiry] is within [AppConstants.expiryWarningDays] days
  /// from now (but not yet expired). Used to surface "expiring soon" warnings.
  static bool isExpiringSoon(DateTime expiry) {
    final now = DateTime.now();
    return !isExpired(expiry) &&
        expiry.difference(now).inDays <= AppConstants.expiryWarningDays;
  }

  // ── Donation Cooldown ─────────────────────────────────────────────────────

  /// Calculates when a donor will next be eligible to donate.
  ///
  /// Returns null when [lastDonation] is null (the donor has never donated),
  /// which means they are immediately eligible (subject to other checks).
  static DateTime? nextEligibleDate(DateTime? lastDonation) {
    if (lastDonation == null) return null;
    return lastDonation.add(
      Duration(days: AppConstants.donationCooldownDays),
    );
  }

  /// Returns true if the donor is currently within their 90-day cooldown.
  static bool isInCooldown(DateTime? lastDonation) {
    if (lastDonation == null) return false;
    final eligible = nextEligibleDate(lastDonation)!;
    return DateTime.now().isBefore(eligible);
  }
}
