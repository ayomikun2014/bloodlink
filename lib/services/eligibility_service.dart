// ============================================================================
// lib/services/eligibility_service.dart
//
// Pure business logic — no Firebase calls whatsoever.
// Takes models IN, returns a result OUT.
//
// WHY NO FIREBASE:
//   Because this is pure logic, it can be unit-tested in milliseconds without
//   a network connection. Show this file to your supervisor when they ask about
//   testability — it's a textbook example of separating concerns.
//
// WHO CALLS THIS:
//   - AuthService (after registration — compute initial eligibility)
//   - DonorService.recordDonation (after a donation — restart the clock)
//   - DonationService.recordDonation (same, inside the batch pre-compute)
//   - A future cron/Cloud Function can call equivalent logic server-side.
// ============================================================================

import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/models/user_model.dart';

/// The result of an eligibility check.
class EligibilityResult {
  /// True when the donor passes all eligibility rules.
  final bool isEligible;

  /// A kind, non-judgemental message explaining why they cannot donate.
  /// Null when [isEligible] is true.
  final String? reason;

  /// When the donor will next be eligible. Non-null only when the failure
  /// reason is the donation cooldown.
  final DateTime? eligibleFrom;

  const EligibilityResult({
    required this.isEligible,
    this.reason,
    this.eligibleFrom,
  });

  /// Shortcut for an eligible result.
  const EligibilityResult.eligible()
    : isEligible = true,
      reason = null,
      eligibleFrom = null;
}

/// Pure business logic for donor eligibility — zero Firebase dependencies.
class EligibilityService {
  /// Checks whether a donor is currently eligible to donate blood.
  ///
  /// Rules are checked in order — the FIRST failure is returned.
  ///
  /// The messages are shown directly to the donor, so they are kept warm,
  /// clear, and non-judgemental. We never name a specific condition back to
  /// the donor to preserve their privacy.
  EligibilityResult check({
    required UserModel user,
    required DonorModel donor,
  }) {
    // Rule 1 — Account must be active
    if (!user.isActive) {
      return const EligibilityResult(
        isEligible: false,
        reason:
            'Your account is not currently active. '
            'Please contact support for assistance.',
      );
    }

    // Rule 1a — Account must be verified
    if (user.verificationStatus != 'verified') {
      return const EligibilityResult(
        isEligible: false,
        reason:
            'Your account is pending verification. '
            'Please complete the verification process first.',
      );
    }

    // Rule 2 — Minimum age
    if (user.age < AppConstants.minDonorAge) {
      return EligibilityResult(
        isEligible: false,
        reason:
            'You must be at least ${AppConstants.minDonorAge} years old to donate blood.',
      );
    }

    // Rule 3 — Maximum age
    if (user.age > AppConstants.maxDonorAge) {
      return EligibilityResult(
        isEligible: false,
        reason:
            'Our current guidelines require donors to be ${AppConstants.maxDonorAge} '
            'years old or younger. Thank you for your willingness to help.',
      );
    }

    // Rule 4 — Minimum weight
    if (donor.weightKg < AppConstants.minDonorWeightKg) {
      return EligibilityResult(
        isEligible: false,
        reason:
            'Donors must weigh at least ${AppConstants.minDonorWeightKg.toInt()} kg '
            'to donate safely. Thank you for wanting to help.',
      );
    }

    // Rule 5 — Disqualifying medical conditions
    final disqualifying = donor.medicalConditions
        .where((c) => AppConstants.disqualifyingConditions.contains(c))
        .toList();
    if (disqualifying.isNotEmpty) {
      return const EligibilityResult(
        isEligible: false,
        // We do NOT name the condition — privacy is important
        reason:
            'Based on your medical history, you are not currently able to '
            'donate blood. We appreciate your willingness to help.',
      );
    }

    // Rule 6 — Donation cooldown (90 days between whole-blood donations)
    if (DateHelper.isInCooldown(donor.lastDonationDate)) {
      final nextDate = donor.nextEligibleDate!;
      return EligibilityResult(
        isEligible: false,
        reason:
            'You donated recently — thank you! You can donate again on '
            '${DateHelper.formatDate(nextDate)}.',
        eligibleFrom: nextDate,
      );
    }

    // NOTE — Haemoglobin (Hb) check not implemented:
    //   Clinical standard requires Hb ≥ 12.5 g/dL (female) / ≥ 13.5 g/dL (male)
    //   measured at the point of donation. This is a day-of, nurse-administered
    //   fingerprick test — not self-reported data we can store on DonorModel.
    //   The attending nurse must perform this check manually before proceeding.
    //   A future version could add a DonorModel.lastHbReadingGdL field updated
    //   by the nurse during RecordDonation, and add that check here.

    // All rules passed
    return const EligibilityResult.eligible();
  }
}
