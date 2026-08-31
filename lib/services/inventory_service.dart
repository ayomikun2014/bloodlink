// ============================================================================
// lib/services/inventory_service.dart
//
// Manages the blood_units table — every physical bag of blood.
//
// KEY BUSINESS RULES IMPLEMENTED HERE (all carried over unchanged):
//   - FIFO expiry: when reserving units, always pick those expiring SOONEST
//     first. This is a real clinical rule that reduces blood wastage.
//   - Compatible donors: when reserving for a request, we don't just look for
//     the exact blood group — we use BloodCompatibility to find compatible ones.
//   - markExpiredUnits(): flags expired available units so they don't show up
//     as usable stock.
// ============================================================================

import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/constants/db_tables.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/core/utils/blood_compatibility.dart';
import 'package:bloodlink/models/blood_unit_model.dart';
import 'package:bloodlink/services/supabase_service.dart';

/// Manages blood unit inventory in the blood_units table.
class InventoryService extends SupabaseService {
  // ── Writes ────────────────────────────────────────────────────────────────

  /// Adds a new blood unit to inventory and returns its generated id.
  Future<String> addUnit(BloodUnitModel unit) async {
    try {
      final inserted = await db
          .from(DbTables.units)
          .insert(unit.toMap())
          .select(DbTables.idKey)
          .single();

      final id = '${inserted[DbTables.idKey]}';
      await log(
        'unit_added',
        details: {'unitId': id, 'group': unit.bloodGroup},
      );
      return id;
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Updates the status of a single blood unit.
  ///
  /// [requestId] is stored on the unit when it transitions to reserved or used.
  Future<void> updateStatus(
    String unitId,
    UnitStatus status, {
    String? requestId,
  }) async {
    try {
      final data = <String, dynamic>{'status': status.value};
      if (requestId != null) data['usedForRequestId'] = requestId;

      await db.from(DbTables.units).update(data).eq(DbTables.idKey, unitId);

      await log(
        'unit_status_changed',
        details: {
          'unitId': unitId,
          'status': status.value,
          'performedBy': currentUid,
        },
      );
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Deletes a unit from inventory (use sparingly — prefer discarded status).
  Future<void> deleteUnit(String unitId) async {
    try {
      await db.from(DbTables.units).delete().eq(DbTables.idKey, unitId);
      await log('unit_deleted', details: {'unitId': unitId});
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Reads & Streams ───────────────────────────────────────────────────────

  /// Real-time stream of all units, with optional status, blood group, and
  /// "added by staff member" filters.
  ///
  /// ⚠️  A Supabase realtime stream accepts at most ONE server-side filter, and
  ///     this method takes up to three. So the stream subscribes to the whole
  ///     table and the filters are applied in Dart. The emitted list is exactly
  ///     the same; only the place the filtering happens moved. Inventory is
  ///     bounded by the size of a physical fridge, so the extra rows on the
  ///     wire are not a concern here — for an unbounded table this would want
  ///     a filtered view instead.
  Stream<List<BloodUnitModel>> streamUnits({
    UnitStatus? filterStatus,
    String? bloodGroup,
    String? addedBy,
  }) {
    return db
        .from(DbTables.units)
        .stream(primaryKey: [DbTables.idKey])
        .map((rows) {
          final units = mapRows(rows, BloodUnitModel.fromMap);
          return units.where((u) {
            if (filterStatus != null && u.status != filterStatus) return false;
            if (bloodGroup != null && u.bloodGroup != bloodGroup) return false;
            if (addedBy != null && u.addedBy != addedBy) return false;
            return true;
          }).toList();
        })
        .handleError((Object e) {
          throw AppException.fromDatabase(e);
        });
  }

  // ── Stock calculations ────────────────────────────────────────────────────

  /// Returns a map of blood group → usable unit count.
  ///
  /// Only counts units that are [UnitStatus.available] AND not expired.
  /// Includes all 8 blood groups (zero for groups with no stock).
  Future<Map<String, int>> getStockByGroup() async {
    try {
      final units = await getList(
        db
            .from(DbTables.units)
            .select()
            .eq('status', UnitStatus.available.value),
        BloodUnitModel.fromMap,
      );

      // Seed all 8 groups at zero so the dashboard always shows a complete table
      final counts = <String, int>{
        for (final g in AppConstants.bloodGroups) g: 0,
      };

      // Expiry is compared in Dart rather than in SQL, deliberately: the unit is
      // "expired" relative to the DEVICE's clock, which is what every other
      // expiry check in the app (BloodUnitModel.isExpired, DateHelper) uses.
      // Comparing against the server clock here would let a unit read as expired
      // in one place and available in another.
      final now = DateTime.now();
      for (final unit in units) {
        if (unit.expiryDate.isAfter(now)) {
          counts[unit.bloodGroup] = (counts[unit.bloodGroup] ?? 0) + 1;
        }
      }
      return counts;
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  /// Real-time stream of the stock-by-group map.
  Stream<Map<String, int>> streamStockByGroup() {
    return db
        .from(DbTables.units)
        .stream(primaryKey: [DbTables.idKey])
        .eq('status', UnitStatus.available.value)
        .map((rows) {
          final counts = <String, int>{
            for (final g in AppConstants.bloodGroups) g: 0,
          };
          final now = DateTime.now();
          for (final unit in mapRows(rows, BloodUnitModel.fromMap)) {
            if (unit.expiryDate.isAfter(now)) {
              counts[unit.bloodGroup] = (counts[unit.bloodGroup] ?? 0) + 1;
            }
          }
          return counts;
        });
  }

  /// Returns units expiring within [AppConstants.expiryWarningDays] days.
  Future<List<BloodUnitModel>> getExpiringSoon() async {
    final units = await getList(
      db.from(DbTables.units).select().eq('status', UnitStatus.available.value),
      BloodUnitModel.fromMap,
    );
    return units.where((u) => u.isExpiringSoon).toList()
      ..sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
  }

  /// Finds all available units that have passed their expiry date, marks them
  /// as [UnitStatus.expired] in one statement, and returns the count.
  ///
  /// Call this on admin dashboard load to keep inventory accurate.
  Future<int> markExpiredUnits() async {
    try {
      final now = DateTime.now();
      final available = await getList(
        db
            .from(DbTables.units)
            .select()
            .eq('status', UnitStatus.available.value),
        BloodUnitModel.fromMap,
      );
      final toExpire = available
          .where((u) => u.expiryDate.isBefore(now))
          .toList();

      if (toExpire.isEmpty) return 0;

      // One UPDATE ... WHERE id IN (...) replaces the old 500-op-capped batch.
      await db
          .from(DbTables.units)
          .update({'status': UnitStatus.expired.value})
          .inFilter(DbTables.idKey, toExpire.map((u) => u.id).toList());

      await log('units_expired', details: {'count': toExpire.length});
      return toExpire.length;
    } catch (e) {
      throw AppException.fromDatabase(e);
    }
  }

  // ── Reservation ───────────────────────────────────────────────────────────

  /// Reserves [count] compatible units for [requestId], prioritising those
  /// expiring soonest (FIFO — reduces wastage).
  ///
  /// Uses [BloodCompatibility.compatibleDonorsFor] so a B+ patient can receive
  /// O- and O+ units when no B+ units are available.
  ///
  /// Returns the list of units that were reserved.
  Future<List<BloodUnitModel>> reserveUnits({
    required String bloodGroup,
    required int count,
    required String requestId,
  }) async {
    try {
      // All donor groups that can help this patient
      final compatibleGroups = BloodCompatibility.compatibleDonorsFor(
        bloodGroup,
      );

      // Fetch all usable units across compatible groups. This used to be one
      // query per group because Firestore could not OR them together; a single
      // IN filter does the whole thing here.
      final units = await getList(
        db
            .from(DbTables.units)
            .select()
            .eq('status', UnitStatus.available.value)
            .inFilter('bloodGroup', compatibleGroups),
        BloodUnitModel.fromMap,
      );

      final candidates = units.where((u) => u.isUsable).toList();

      // FIFO: sort by expiry date, oldest first to minimise wastage
      candidates.sort((a, b) => a.expiryDate.compareTo(b.expiryDate));

      if (candidates.length < count) {
        throw AppException(
          message:
              'Insufficient compatible stock. Available: ${candidates.length}, needed: $count.',
          code: 'insufficient-stock',
        );
      }

      final toReserve = candidates.take(count).toList();

      // The `status = available` filter here is load-bearing, not redundant.
      // This method reads candidates and then writes them in two separate
      // round trips, so two nurses reserving stock at the same moment can both
      // select the SAME units — without this filter the second write would
      // silently re-point units the first nurse had already reserved to its own
      // request, and both requests would believe they held stock that only
      // covers one of them. Filtering on the status we read means a unit that
      // changed underneath us is simply not updated.
      final reserved = await db
          .from(DbTables.units)
          .update({
            'status': UnitStatus.reserved.value,
            'usedForRequestId': requestId,
          })
          .inFilter(DbTables.idKey, toReserve.map((u) => u.id).toList())
          .eq('status', UnitStatus.available.value)
          .select(DbTables.idKey);

      // If someone beat us to any of them, report it rather than returning a
      // list of units we do not actually hold.
      if (reserved.length < count) {
        throw AppException(
          message:
              'Stock changed while reserving — only ${reserved.length} of $count '
              'units could be held. Please try again.',
          code: 'reservation-conflict',
        );
      }

      final reservedIds = reserved.map((r) => '${r[DbTables.idKey]}').toSet();

      await log(
        'units_reserved',
        details: {'requestId': requestId, 'count': reservedIds.length},
      );

      return toReserve.where((u) => reservedIds.contains(u.id)).toList();
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException.fromDatabase(e);
    }
  }

  // ── Stock level labels ────────────────────────────────────────────────────

  /// Returns a stock level label for a given blood group count.
  ///
  /// Used to colour-code the stock table on the dashboard.
  String lowStockLabel(int count) {
    if (count <= AppConstants.criticalStockThreshold) return 'critical';
    if (count <= AppConstants.lowStockThreshold) return 'low';
    return 'ok';
  }
}
