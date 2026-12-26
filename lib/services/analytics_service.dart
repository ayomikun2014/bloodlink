// ============================================================================
// lib/services/analytics_service.dart
//
// Powers the admin dashboard with aggregated stats and trend data.
//
// PERFORMANCE:
//   - Future.wait() runs all independent queries in parallel, reducing total
//     load time from (sum of each query) to (slowest query).
//   - Every statistic is then computed in memory from those five result sets,
//     so adding a new KPI costs no extra round trips.
// ============================================================================

import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/core/utils/date_helper.dart';

import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/models/blood_request_model.dart';
import 'package:bloodlink/models/blood_unit_model.dart';
import 'package:bloodlink/models/donation_model.dart';
import 'package:bloodlink/services/supabase_service.dart';
import 'package:bloodlink/services/inventory_service.dart';

/// A single data point for a monthly trend chart.
class MonthlyPoint {
  /// Label for the x-axis (e.g. 'Jul 2026').
  final String month;
  final int count;

  const MonthlyPoint({required this.month, required this.count});
}

/// Aggregated statistics for the admin dashboard.
class DashboardStats {
  final int totalDonors;
  final int activeDonors;
  final int eligibleDonors;

  final Map<String, int> stockByGroup;
  final int totalUnits;
  final int expiringSoon;
  final int expiredThisMonth;

  final int openRequests;
  final int emergencyRequests;
  final int fulfilledThisMonth;

  final int donationsThisMonth;

  /// Proportion of all requests that were fulfilled (0.0 – 1.0).
  final double fulfilmentRate;

  final List<MonthlyPoint> donationTrend;
  final List<MonthlyPoint> requestTrend;

  final int pendingUsersApproval;
  final int pendingRequests;
  final int scheduledDonors;
  final int totalUsedUnits;
  final int totalExpiredUnits;
  final int totalDiscardedUnits;

  const DashboardStats({
    required this.totalDonors,
    required this.activeDonors,
    required this.eligibleDonors,
    required this.stockByGroup,
    required this.totalUnits,
    required this.expiringSoon,
    required this.expiredThisMonth,
    required this.openRequests,
    required this.emergencyRequests,
    required this.fulfilledThisMonth,
    required this.donationsThisMonth,
    required this.fulfilmentRate,
    required this.donationTrend,
    required this.requestTrend,
    required this.pendingUsersApproval,
    required this.pendingRequests,
    required this.scheduledDonors,
    required this.totalUsedUnits,
    required this.totalExpiredUnits,
    required this.totalDiscardedUnits,
  });

  /// An empty stats object used as placeholder while loading.
  factory DashboardStats.empty() => const DashboardStats(
    totalDonors: 0,
    activeDonors: 0,
    eligibleDonors: 0,
    stockByGroup: {},
    totalUnits: 0,
    expiringSoon: 0,
    expiredThisMonth: 0,
    openRequests: 0,
    emergencyRequests: 0,
    fulfilledThisMonth: 0,
    donationsThisMonth: 0,
    fulfilmentRate: 0.0,
    donationTrend: [],
    requestTrend: [],
    pendingUsersApproval: 0,
    pendingRequests: 0,
    scheduledDonors: 0,
    totalUsedUnits: 0,
    totalExpiredUnits: 0,
    totalDiscardedUnits: 0,
  );
}

/// Provides aggregated data for the admin dashboard.
class AnalyticsService extends SupabaseService {
  // ignore: unused_field
  final InventoryService _inventoryService;

  AnalyticsService(this._inventoryService);

  // ── Dashboard stats ───────────────────────────────────────────────────────

  /// Fetches all dashboard statistics in parallel using [Future.wait].
  ///
  /// Aggregating client-side avoids requiring multiple complex composite indexes.
  Future<DashboardStats> getDashboardStats() async {
    try {
      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month, 1);
      final monthEnd = DateTime(now.year, now.month + 1, 0, 23, 59, 59);

      // Fetch all tables in parallel
      final results = await Future.wait([
        getList(
          db.from(DbTables.users).select(),
          UserModel.fromMap,
          idKey: DbTables.uidKey,
        ),
        getList(
          db.from(DbTables.donors).select(),
          DonorModel.fromMap,
          idKey: DbTables.uidKey,
        ),
        getList(db.from(DbTables.units).select(), BloodUnitModel.fromMap),
        getList(db.from(DbTables.requests).select(), BloodRequestModel.fromMap),
        getList(db.from(DbTables.donations).select(), DonationModel.fromMap),
      ]);

      final allUsers = results[0] as List<UserModel>;
      final allDonors = results[1] as List<DonorModel>;
      final allUnits = results[2] as List<BloodUnitModel>;
      final allRequests = results[3] as List<BloodRequestModel>;
      final allDonations = results[4] as List<DonationModel>;

      // 1. Run cleanup of expired scheduled tests in memory
      await _cleanupExpiredScheduledTestsInMemory(allUsers, now);

      // 2. Compute statistics
      final totalDonors = allUsers
          .where((u) => u.role == UserRole.donor)
          .length;
      final activeDonors = allUsers
          .where((u) => u.role == UserRole.donor && u.isActive)
          .length;
      final eligibleDonors = allDonors.where((d) => d.isEligible).length;

      final stockByGroup = <String, int>{
        for (final g in AppConstants.bloodGroups) g: 0,
      };
      for (final unit in allUnits) {
        if (unit.status == UnitStatus.available &&
            unit.expiryDate.isAfter(now)) {
          stockByGroup[unit.bloodGroup] =
              (stockByGroup[unit.bloodGroup] ?? 0) + 1;
        }
      }
      final totalUnits = stockByGroup.values.fold<int>(0, (acc, v) => acc + v);

      final expiringSoon = allUnits
          .where((u) => u.status == UnitStatus.available && u.isExpiringSoon)
          .length;
      final expiredThisMonth = allUnits
          .where(
            (u) =>
                u.status == UnitStatus.expired &&
                u.expiryDate.isAfter(monthStart) &&
                u.expiryDate.isBefore(monthEnd),
          )
          .length;

      final openRequests = allRequests
          .where(
            (r) =>
                r.status == RequestStatus.pending ||
                r.status == RequestStatus.matched,
          )
          .length;

      final emergencyRequests = allRequests
          .where(
            (r) =>
                r.urgency == RequestUrgency.emergency &&
                (r.status == RequestStatus.pending ||
                    r.status == RequestStatus.matched),
          )
          .length;

      final fulfilledThisMonth = allRequests
          .where(
            (r) =>
                r.status == RequestStatus.fulfilled &&
                r.fulfilledAt != null &&
                r.fulfilledAt!.isAfter(monthStart) &&
                r.fulfilledAt!.isBefore(monthEnd),
          )
          .length;

      final donationsThisMonth = allDonations
          .where(
            (d) =>
                d.status == DonationStatus.completed &&
                d.donationDate.isAfter(monthStart) &&
                d.donationDate.isBefore(monthEnd),
          )
          .length;

      final double fulfilmentRate = allRequests.isEmpty
          ? 0.0
          : allRequests
                    .where((r) => r.status == RequestStatus.fulfilled)
                    .length /
                allRequests.length;

      // Donation trend
      final donationTrend = <MonthlyPoint>[];
      for (var i = 5; i >= 0; i--) {
        final mStart = DateTime(now.year, now.month - i, 1);
        final mEnd = DateTime(mStart.year, mStart.month + 1, 0, 23, 59, 59);
        final count = allDonations
            .where(
              (d) =>
                  d.status == DonationStatus.completed &&
                  d.donationDate.isAfter(mStart) &&
                  d.donationDate.isBefore(mEnd),
            )
            .length;
        donationTrend.add(
          MonthlyPoint(month: DateHelper.formatMonth(mStart), count: count),
        );
      }

      // Request trend
      final requestTrend = <MonthlyPoint>[];
      for (var i = 5; i >= 0; i--) {
        final mStart = DateTime(now.year, now.month - i, 1);
        final mEnd = DateTime(mStart.year, mStart.month + 1, 0, 23, 59, 59);
        final count = allRequests
            .where(
              (r) => r.createdAt.isAfter(mStart) && r.createdAt.isBefore(mEnd),
            )
            .length;
        requestTrend.add(
          MonthlyPoint(month: DateHelper.formatMonth(mStart), count: count),
        );
      }

      final pendingUsersApproval = allUsers
          .where(
            (u) =>
                u.role == UserRole.donor && u.verificationStatus == 'pending',
          )
          .length;

      final pendingRequests = allRequests
          .where((r) => r.status == RequestStatus.pending)
          .length;

      final scheduledDonors = allUsers
          .where(
            (u) =>
                u.role == UserRole.donor &&
                u.verificationStatus == 'scheduled' &&
                u.scheduledTestDate != null &&
                u.scheduledTestDate!.isAfter(now),
          )
          .length;

      final totalUsedUnits = allUnits
          .where((u) => u.status == UnitStatus.used)
          .length;
      final totalExpiredUnits = allUnits
          .where((u) => u.status == UnitStatus.expired)
          .length;
      final totalDiscardedUnits = allUnits
          .where((u) => u.status == UnitStatus.discarded)
          .length;

      return DashboardStats(
        totalDonors: totalDonors,
        activeDonors: activeDonors,
        eligibleDonors: eligibleDonors,
        stockByGroup: stockByGroup,
        totalUnits: totalUnits,
        expiringSoon: expiringSoon,
        expiredThisMonth: expiredThisMonth,
        openRequests: openRequests,
        emergencyRequests: emergencyRequests,
        fulfilledThisMonth: fulfilledThisMonth,
        donationsThisMonth: donationsThisMonth,
        fulfilmentRate: fulfilmentRate,
        donationTrend: donationTrend,
        requestTrend: requestTrend,
        pendingUsersApproval: pendingUsersApproval,
        pendingRequests: pendingRequests,
        scheduledDonors: scheduledDonors,
        totalUsedUnits: totalUsedUnits,
        totalExpiredUnits: totalExpiredUnits,
        totalDiscardedUnits: totalDiscardedUnits,
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Live dashboard triggers ───────────────────────────────────────────────
  //
  // AnalyticsProvider watches these to know when to recompute its stats. It
  // ignores the emitted rows entirely — the value is only in the fact that
  // something changed, which is why the provider debounces before doing the
  // (expensive) full aggregation pass.

  /// Emits whenever any user row changes.
  Stream<List<Map<String, dynamic>>> watchUsers() =>
      db.from(DbTables.users).stream(primaryKey: [DbTables.uidKey]);

  /// Emits whenever any blood request row changes.
  Stream<List<Map<String, dynamic>>> watchRequests() =>
      db.from(DbTables.requests).stream(primaryKey: [DbTables.idKey]);

  /// Emits whenever any blood unit row changes.
  Stream<List<Map<String, dynamic>>> watchUnits() =>
      db.from(DbTables.units).stream(primaryKey: [DbTables.idKey]);

  // ── Demand history for AiService ──────────────────────────────────────────

  /// Returns per-blood-group request counts for the last [months] months.
  Future<Map<String, List<int>>> getRequestHistoryByGroup({
    int months = 6,
  }) async {
    try {
      final now = DateTime.now();
      final result = <String, List<int>>{
        for (final g in AppConstants.bloodGroups) g: [],
      };

      final allRequests = await getList(
        db.from(DbTables.requests).select(),
        BloodRequestModel.fromMap,
      );

      for (var i = months - 1; i >= 0; i--) {
        final month = DateTime(now.year, now.month - i, 1);
        final monthEnd = DateTime(month.year, month.month + 1, 0, 23, 59, 59);

        final requests = allRequests
            .where(
              (r) =>
                  r.createdAt.isAfter(month) && r.createdAt.isBefore(monthEnd),
            )
            .toList();

        final counts = <String, int>{
          for (final g in AppConstants.bloodGroups) g: 0,
        };
        for (final req in requests) {
          final group = req.bloodGroup;
          if (counts.containsKey(group)) {
            counts[group] = counts[group]! + 1;
          }
        }

        for (final g in AppConstants.bloodGroups) {
          result[g]!.add(counts[g]!);
        }
      }
      return result;
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Top donors ────────────────────────────────────────────────────────────

  /// Returns the [limit] donors with the most total donations.
  ///
  /// The user rows are fetched with one IN query instead of the old
  /// one-request-per-donor loop, which was N round trips for N donors.
  Future<List<UserModel>> getTopDonors({int limit = 5}) async {
    try {
      final rows = await db
          .from(DbTables.donors)
          .select(DbTables.uidKey)
          .order('totalDonations', ascending: false)
          .limit(limit);

      final uids = rows.map((r) => '${r[DbTables.uidKey]}').toList();
      if (uids.isEmpty) return [];

      final users = await getList(
        db.from(DbTables.users).select().inFilter(DbTables.uidKey, uids),
        UserModel.fromMap,
        idKey: DbTables.uidKey,
      );

      // Restore the donation-count ordering, which the IN query does not keep.
      final order = {for (var i = 0; i < uids.length; i++) uids[i]: i};
      users.sort(
        (a, b) => (order[a.uid] ?? 1 << 30).compareTo(order[b.uid] ?? 1 << 30),
      );
      return users;
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  Future<void> _cleanupExpiredScheduledTestsInMemory(
    List<UserModel> allUsers,
    DateTime now,
  ) async {
    try {
      final expiredUsers = allUsers.where(
        (u) =>
            u.role == UserRole.donor &&
            u.verificationStatus == 'scheduled' &&
            u.scheduledTestDate != null &&
            u.scheduledTestDate!.isBefore(now),
      );

      for (final user in expiredUsers) {
        await db
            .from(DbTables.users)
            .update({
              'verificationStatus': 'pending',
              'scheduledTestDate': null,
              'scheduledTestHospital': null,
              'scheduledTestAddress': null,
              'scheduledTestIsPaid': null,
              'scheduledTestCost': null,
              'scheduledTestNotes': null,
            })
            .eq(DbTables.uidKey, user.uid);
        await log(
          'scheduled_test_expired',
          details: {
            'targetUid': user.uid,
            'scheduledDate': user.scheduledTestDate?.toIso8601String(),
          },
        );
      }
    } catch (_) {}
  }
}
