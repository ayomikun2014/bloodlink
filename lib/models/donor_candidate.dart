// ============================================================================
// lib/models/donor_candidate.dart
//
// Shared data classes used by DonorService, MatchingService, AiService, and
// NotificationService.
//
// WHY A SEPARATE FILE?
//   These types are consumed by multiple services. Defining them inside any
//   one service file would create a circular import (e.g. AiService importing
//   DonorService just to get the DonorCandidate type). A neutral model file
//   breaks the cycle and makes the dependency graph clean.
// ============================================================================

import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/models/user_model.dart';

/// A pair of UserModel + DonorModel for a single donor.
///
/// DonorService returns this type from [findCandidates] because the matching
/// engine needs data from both documents (blood group from UserModel, distance
/// from DonorModel) without merging them into a single model.
class DonorCandidate {
  final UserModel user;
  final DonorModel donor;

  const DonorCandidate({
    required this.user,
    required this.donor,
  });

  /// Convenience shortcut — the blood group lives on the user doc.
  String get bloodGroup => user.bloodGroup;

  /// Convenience shortcut — the uid is shared by both documents.
  String get uid => user.uid;

  @override
  String toString() =>
      'DonorCandidate(uid: ${user.uid}, group: ${user.bloodGroup}, '
      'eligible: ${donor.isEligible})';
}

/// A [DonorCandidate] with a numeric score and a human-readable reason string.
///
/// Produced by [MatchingService.rank] and consumed by [AiService] (as input)
/// and [NotificationService] (to decide who to notify first).
class ScoredDonor {
  final DonorCandidate candidate;

  /// Score out of 100. Higher = better match for the current request.
  final int score;

  /// Human-readable explanation of the score.
  ///
  /// Example: "Exact O- match, 3.2 km away, last donated 6 months ago."
  ///
  /// Shown to staff in the match panel so they understand why a donor was
  /// ranked at a particular position.
  final String reason;

  const ScoredDonor({
    required this.candidate,
    required this.score,
    required this.reason,
  });

  /// Convenience shortcut to the underlying [UserModel].
  UserModel get user => candidate.user;

  /// Convenience shortcut to the underlying [DonorModel].
  DonorModel get donor => candidate.donor;

  /// Convenience shortcut to the donor's blood group.
  String get bloodGroup => candidate.bloodGroup;

  /// Convenience shortcut to the donor's uid.
  String get uid => candidate.uid;

  @override
  String toString() =>
      'ScoredDonor(uid: $uid, score: $score, reason: $reason)';
}
