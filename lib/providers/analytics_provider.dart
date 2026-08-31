// ============================================================================
// lib/providers/analytics_provider.dart
//
// Powers the admin dashboard with aggregated KPIs, trend data, and a
// locally-computed demand forecast.
//
// loadDashboard() runs the database queries in parallel (via Future.wait in
// AnalyticsService). The screen shows loading until the Future completes, then
// renders all data at once.
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/services/analytics_service.dart';

/// Manages admin dashboard data including KPIs, trends, and demand forecast.
class AnalyticsProvider extends ChangeNotifier {
  final AnalyticsService _analyticsService;

  DashboardStats _stats = DashboardStats.empty();
  List<UserModel> _topDonors = [];
  Map<String, int> _demandForecast = {};

  StreamSubscription<dynamic>? _usersSub;
  StreamSubscription<dynamic>? _requestsSub;
  StreamSubscription<dynamic>? _unitsSub;

  /// Collapses bursts of database changes into a single stats refresh.
  Timer? _refreshDebounce;

  /// Prevents overlapping refreshes when one takes longer than the debounce.
  bool _refreshing = false;

  ViewState _state = ViewState.idle;
  String? _errorMessage;

  AnalyticsProvider(this._analyticsService);

  /// Guards against calling notifyListeners() after disposal.
  bool _disposed = false;

  // ── Getters ───────────────────────────────────────────────────────────────

  DashboardStats get stats => _stats;
  List<UserModel> get topDonors => _topDonors;
  Map<String, int> get demandForecast => _demandForecast;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == ViewState.loading;

  // ── Actions ───────────────────────────────────────────────────────────────

  /// Loads all dashboard data: KPIs, trends, and top donors.
  ///
  /// The Firestore queries run in parallel inside AnalyticsService.
  Future<void> loadDashboard() async {
    _clearError();
    _setState(ViewState.loading);
    try {
      // Start live stats updates
      startLiveDashboard();

      // Run stats + top donors in parallel
      final results = await Future.wait([
        _analyticsService.getDashboardStats(),
        _analyticsService.getTopDonors(limit: 5),
      ]);

      _stats = results[0] as DashboardStats;
      _topDonors = results[1] as List<UserModel>;

      _setState(ViewState.success);
    } on AppException catch (e) {
      _setError(e.message);
    } catch (_) {
      _setError('Could not load dashboard data. Please try again.');
    }
  }

  /// Computes next month's demand forecast per blood group.
  ///
  /// Fetches the last 6 months of request history by blood group and applies a
  /// 3-month simple moving average — fast, offline, and deterministic.
  Future<void> loadDemandForecast() async {
    _clearError();
    try {
      final history = await _analyticsService.getRequestHistoryByGroup(
        months: 6,
      );
      _demandForecast = _movingAverageForecast(history);
      if (!_disposed) notifyListeners();
    } on AppException catch (e) {
      _setError(e.message);
    } catch (_) {
      _setError('Forecast unavailable. Please try again later.');
    }
  }

  /// Simple 3-month moving average of recent demand per blood group.
  Map<String, int> _movingAverageForecast(
    Map<String, List<int>> historyByGroup,
  ) {
    return historyByGroup.map((group, history) {
      if (history.isEmpty) return MapEntry(group, 0);
      final window = history.length >= 3
          ? history.sublist(history.length - 3)
          : history;
      final avg = window.reduce((a, b) => a + b) / window.length;
      return MapEntry(group, avg.ceil());
    });
  }

  /// Refreshes only the stats (without regenerating the AI insight).
  ///
  /// Faster than [loadDashboard] — call this after a write operation
  /// (e.g. confirming a donation) to update the KPI numbers without
  /// triggering a full AI round-trip.
  Future<void> refreshStats() async {
    if (_refreshing) return; // skip if a refresh is already in flight
    _refreshing = true;
    try {
      _stats = await _analyticsService.getDashboardStats();
      if (!_disposed) notifyListeners();
    } catch (e) {
      debugPrint('Error refreshing stats: $e');
    } finally {
      _refreshing = false;
    }
  }

  // ── State helpers ─────────────────────────────────────────────────────────

  void _setState(ViewState s) {
    if (_disposed) return;
    _state = s;
    notifyListeners();
  }

  void _setError(String msg) {
    if (_disposed) return;
    _errorMessage = msg;
    _state = ViewState.error;
    notifyListeners();
  }

  void _clearError() {
    _errorMessage = null;
  }

  void startLiveDashboard() {
    _stopLiveDashboard();
    _usersSub = _analyticsService.watchUsers().listen(
      (_) => _scheduleRefresh(),
    );
    _requestsSub = _analyticsService.watchRequests().listen(
      (_) => _scheduleRefresh(),
    );
    _unitsSub = _analyticsService.watchUnits().listen(
      (_) => _scheduleRefresh(),
    );
  }

  /// Debounces refreshes so a burst of writes triggers a single stats reload
  /// instead of one expensive aggregation pass per changed row.
  void _scheduleRefresh() {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 800), () {
      if (!_disposed) refreshStats();
    });
  }

  void _stopLiveDashboard() {
    _refreshDebounce?.cancel();
    _usersSub?.cancel();
    _requestsSub?.cancel();
    _unitsSub?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopLiveDashboard();
    super.dispose();
  }
}
