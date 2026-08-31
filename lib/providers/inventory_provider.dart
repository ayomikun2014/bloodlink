// ============================================================================
// lib/providers/inventory_provider.dart
//
// Manages blood unit inventory data for the staff and admin UI.
//
// Streams stock levels in real-time so the admin dashboard always shows
// live numbers without a manual refresh. Also drives low-stock warnings.
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/constants/app_constants.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/blood_unit_model.dart';
import 'package:bloodlink/services/inventory_service.dart';

/// Manages blood unit inventory state for staff and admin screens.
class InventoryProvider extends ChangeNotifier {
  final InventoryService _inventoryService;

  List<BloodUnitModel> _units = [];
  Map<String, int> _stockByGroup = {
    for (final g in AppConstants.bloodGroups) g: 0,
  };
  List<BloodUnitModel> _expiringSoon = [];
  ViewState _state = ViewState.idle;
  String? _errorMessage;
  int _lastExpiredCount = 0;

  StreamSubscription<List<BloodUnitModel>>? _unitsSub;
  StreamSubscription<Map<String, int>>? _stockSub;

  /// Separate slot for the "units added by this staff member" view (admin's
  /// staff-activity drill-down), kept independent of [_units]/[_unitsSub] so
  /// it never clobbers whatever filter the main Inventory tab is showing.
  List<BloodUnitModel> _staffUnits = [];
  StreamSubscription<List<BloodUnitModel>>? _staffUnitsSub;

  InventoryProvider(this._inventoryService);

  // ── Getters ───────────────────────────────────────────────────────────────

  List<BloodUnitModel> get units => _units;
  List<BloodUnitModel> get staffUnits => _staffUnits;
  Map<String, int> get stockByGroup => _stockByGroup;
  List<BloodUnitModel> get expiringSoon => _expiringSoon;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == ViewState.loading;

  /// Total usable units across all blood groups.
  int get totalUsableUnits => _stockByGroup.values.fold(0, (acc, v) => acc + v);

  /// Count of groups currently at or below low-stock threshold.
  int get lowStockGroupCount => _stockByGroup.values
      .where((c) => c <= AppConstants.lowStockThreshold)
      .length;

  /// Count of groups at or below critical threshold.
  int get criticalGroupCount => _stockByGroup.values
      .where((c) => c <= AppConstants.criticalStockThreshold)
      .length;

  /// Stock label for a specific blood group: 'critical' | 'low' | 'ok'.
  String stockLabel(String group) =>
      _inventoryService.lowStockLabel(_stockByGroup[group] ?? 0);

  /// How many expired units were marked on the last [markExpiredUnits] call.
  int get lastExpiredCount => _lastExpiredCount;

  // ── Streams ───────────────────────────────────────────────────────────────

  /// Starts streaming all inventory units with optional filters.
  ///
  /// Call this when the staff inventory screen opens.
  void startListening({UnitStatus? filterStatus, String? bloodGroup}) {
    _unitsSub?.cancel();
    _unitsSub = _inventoryService
        .streamUnits(filterStatus: filterStatus, bloodGroup: bloodGroup)
        .listen((units) {
          _units = units;
          _setState(ViewState.success);
        }, onError: (_) => _setError('Could not load inventory.'));
  }

  /// Starts streaming the stock-by-group map.
  ///
  /// Call this when the dashboard or stock overview panel opens.
  void startStockStream() {
    _stockSub?.cancel();
    _stockSub = _inventoryService.streamStockByGroup().listen(
      (stock) {
        _stockByGroup = stock;
        notifyListeners();
      },
      onError: (_) {}, // Stock stream failure is non-fatal — keep last values
    );
  }

  void stopListening() {
    _unitsSub?.cancel();
    _stockSub?.cancel();
    _units = [];
    _stockByGroup = {for (final g in AppConstants.bloodGroups) g: 0};
    _setState(ViewState.idle);
  }

  /// Streams units added by a specific staff member (admin staff-activity view).
  void startStaffUnitsStream(String staffUid) {
    _staffUnitsSub?.cancel();
    _staffUnitsSub = _inventoryService.streamUnits(addedBy: staffUid).listen(
      (units) {
        _staffUnits = units;
        notifyListeners();
      },
      onError: (_) {}, // Non-fatal — the rest of the panel still works
    );
  }

  void stopStaffUnitsStream() {
    _staffUnitsSub?.cancel();
    _staffUnits = [];
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  /// Adds a new blood unit to inventory.
  Future<bool> addUnit(BloodUnitModel unit) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      await _inventoryService.addUnit(unit);
      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Failed to add unit. Please try again.');
      return false;
    }
  }

  /// Finds all available expired units and marks them as expired.
  ///
  /// Returns the number of units that were updated.
  /// Call on dashboard load so the stock count is always accurate.
  Future<int> markExpiredUnits() async {
    _clearError();
    try {
      _lastExpiredCount = await _inventoryService.markExpiredUnits();
      notifyListeners();
      return _lastExpiredCount;
    } on AppException catch (e) {
      _setError(e.message);
      return 0;
    } catch (_) {
      return 0; // Non-fatal — don't block the dashboard
    }
  }

  /// Loads the list of units expiring within the warning window.
  Future<void> loadExpiringSoon() async {
    _clearError();
    try {
      _expiringSoon = await _inventoryService.getExpiringSoon();
      notifyListeners();
    } on AppException catch (e) {
      _setError(e.message);
    } catch (_) {
      _setError('Could not load expiring units.');
    }
  }

  /// Reserves [count] compatible units for a request (FIFO by expiry).
  Future<List<BloodUnitModel>> reserveUnits({
    required String bloodGroup,
    required int count,
    required String requestId,
  }) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      final reserved = await _inventoryService.reserveUnits(
        bloodGroup: bloodGroup,
        count: count,
        requestId: requestId,
      );
      _setState(ViewState.success);
      return reserved;
    } on AppException catch (e) {
      _setError(e.message);
      return [];
    } catch (_) {
      _setError('Could not reserve units. Please try again.');
      return [];
    }
  }

  /// Updates the status of a single unit (e.g. mark as discarded).
  Future<bool> updateUnitStatus(
    String unitId,
    UnitStatus status, {
    String? requestId,
  }) async {
    _clearError();
    try {
      await _inventoryService.updateStatus(
        unitId,
        status,
        requestId: requestId,
      );
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Status update failed.');
      return false;
    }
  }

  // ── State helpers ─────────────────────────────────────────────────────────

  void _setState(ViewState s) {
    _state = s;
    notifyListeners();
  }

  void _setError(String msg) {
    _errorMessage = msg;
    _state = ViewState.error;
    notifyListeners();
  }

  void _clearError() {
    _errorMessage = null;
  }

  @override
  void dispose() {
    _unitsSub?.cancel();
    _stockSub?.cancel();
    _staffUnitsSub?.cancel();
    super.dispose();
  }
}
