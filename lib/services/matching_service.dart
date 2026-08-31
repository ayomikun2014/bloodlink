// ============================================================================
// lib/services/matching_service.dart
//
// Local, offline, rule-based donor ranking — the single source of donor
// scoring for the app.
//
// SCORING PHILOSOPHY:
//   - Hard filter first: incompatible, ineligible, or unavailable donors
//     are removed before scoring — no amount of proximity can overcome
//     incompatibility.
//   - Exact blood group match scores higher than a compatible-but-different
//     group. This preserves precious O- blood for patients who genuinely need
//     it, rather than burning it on patients who could be helped by O+.
//   - Proximity matters: closer donors respond faster in emergencies.
//   - Rest matters: a donor who last gave 6 months ago is less fatigued than
//     one who gave 3 months ago (the minimum).
//   - Reliability: donors with more donations are proven; reward consistency.
//
// NORMALISED SCORING:
//   The final score is a percentage of the points a donor *could* earn given
//   the data we actually have. When a donor's location (or the hospital's) is
//   unknown, proximity is dropped from BOTH the earned and the possible totals
//   instead of scoring a flat low value. That keeps scores meaningful and
//   comparable even when GPS data is missing — otherwise every donor would be
//   dragged down to the ~50 range purely because location was unavailable.
// ============================================================================

import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:bloodlink/core/utils/blood_compatibility.dart';
import 'package:bloodlink/core/utils/date_helper.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/models/donor_candidate.dart';
import 'package:bloodlink/services/location_service.dart';

/// Local rule-based donor matching and ranking.
class MatchingService {
  final LocationService _locationService;

  MatchingService(this._locationService);

  // ── Component weights (max points each factor can contribute) ──────────────

  static const double _groupExactMax = 35.0;
  static const double _groupCompatibleMax = 22.0;
  static const double _proximityMax = 30.0;
  static const double _restMax = 20.0;
  static const double _reliabilityMax = 15.0;

  /// Donations beyond this count no longer raise the reliability score, so a
  /// veteran with 50 donations can't dominate purely on history.
  static const int _reliabilityCap = 10;

  // ── Main ranking method ───────────────────────────────────────────────────

  /// Scores and sorts [candidates] by suitability for [request].
  ///
  /// [hospitalLocation]: GPS coordinates of the hospital — used for proximity
  /// scoring. When null (or the donor has no location), proximity is excluded
  /// from that donor's score rather than counted as a low value.
  ///
  /// Returns [ScoredDonor]s sorted highest score first, containing only
  /// candidates that pass the hard filters.
  List<ScoredDonor> rank({
    required BloodRequestModel request,
    required List<DonorCandidate> candidates,
    GeoPoint? hospitalLocation,
  }) {
    final scored = <ScoredDonor>[];

    for (final candidate in candidates) {
      final user = candidate.user;
      final donor = candidate.donor;

      // ── Hard filters (disqualify immediately) ─────────────────────────────
      if (!user.isActive) continue;
      if (!donor.isEligible) continue;
      if (!donor.availableToDonate) continue;
      if (!BloodCompatibility.isCompatible(
        donorGroup: user.bloodGroup,
        recipientGroup: request.bloodGroup,
      )) {
        continue;
      }

      // ── Weighted scoring (earned / possible, normalised to 0–100) ─────────
      double earned = 0.0;
      double possible = 0.0;
      final reasons = <String>[];
      final isExact = user.bloodGroup == request.bloodGroup;

      // 1. Blood group compatibility (always assessed)
      possible += _groupExactMax;
      if (isExact) {
        earned += _groupExactMax;
        reasons.add('Exact ${user.bloodGroup} match');
      } else {
        earned += _groupCompatibleMax;
        reasons.add('${user.bloodGroup} compatible with ${request.bloodGroup}');
      }

      // 2. Proximity — only weighed when both locations are known
      if (hospitalLocation != null && donor.location != null) {
        possible += _proximityMax;
        final km = _locationService.distanceKm(
          donor.location!,
          hospitalLocation,
        );
        earned += _proximityScore(km);
        reasons.add('${km.toStringAsFixed(1)} km away');
      }

      // 3. Rest since last donation (always assessed)
      possible += _restMax;
      earned += _restScore(donor.lastDonationDate);
      if (donor.lastDonationDate == null) {
        reasons.add('first-time donor');
      } else {
        reasons.add('rested ${DateHelper.daysSince(donor.lastDonationDate!)}d');
      }

      // 4. Reliability from total donation count (always assessed)
      possible += _reliabilityMax;
      earned += _reliabilityScore(donor.totalDonations);
      if (donor.totalDonations > 0) {
        reasons.add(
          '${donor.totalDonations} prior '
          'donation${donor.totalDonations > 1 ? 's' : ''}',
        );
      }

      final percent = possible <= 0 ? 0 : (earned / possible * 100).round();

      scored.add(
        ScoredDonor(
          candidate: candidate,
          score: percent.clamp(0, 100),
          reason: '${reasons.join(', ')}.',
        ),
      );
    }

    // Sort by score; break ties in favour of exact matches, then proven donors.
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;

      final aExact = a.bloodGroup == request.bloodGroup ? 1 : 0;
      final bExact = b.bloodGroup == request.bloodGroup ? 1 : 0;
      if (aExact != bExact) return bExact - aExact;

      return b.donor.totalDonations.compareTo(a.donor.totalDonations);
    });

    return scored;
  }

  /// Returns the top [n] scored donors from [rank].
  List<ScoredDonor> topN({
    required BloodRequestModel request,
    required List<DonorCandidate> candidates,
    GeoPoint? hospitalLocation,
    required int n,
  }) {
    final ranked = rank(
      request: request,
      candidates: candidates,
      hospitalLocation: hospitalLocation,
    );
    return ranked.take(n).toList();
  }

  // ── Scoring helpers ───────────────────────────────────────────────────────

  /// Linear decay from full points at 0 km to 0 points at the search radius.
  double _proximityScore(double km) {
    if (km <= 0) return _proximityMax;
    final radius = AppConstants.defaultSearchRadiusKm;
    if (km >= radius) return 0.0;
    return _proximityMax * (1 - km / radius);
  }

  /// Rewards a well-rested donor. A first-time donor is treated as fully
  /// rested — their lack of a track record is captured by [_reliabilityScore],
  /// not double-penalised here.
  double _restScore(DateTime? lastDonation) {
    if (lastDonation == null) return _restMax; // first-time: maximally rested
    final days = DateHelper.daysSince(lastDonation);
    if (days >= 180) return _restMax; // 6+ months — ideal
    if (days >= 120) return _restMax * 0.75; // ~4 months
    if (days >= 90) return _restMax * 0.4; // just past the cooldown
    return 0.0; // should be filtered out already — safety net
  }

  /// Rewards proven donors, scaling linearly up to [_reliabilityCap] donations.
  double _reliabilityScore(int totalDonations) {
    final capped = totalDonations.clamp(0, _reliabilityCap);
    return _reliabilityMax * (capped / _reliabilityCap);
  }
}
