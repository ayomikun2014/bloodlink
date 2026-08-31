// ============================================================================
// lib/providers/access_code_provider.dart
//
// Manages the admin's access-code list: generating, revoking, reactivating,
// and deleting the codes that let hospital staff self-register.
// ============================================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/models/access_code_model.dart';
import 'package:bloodlink/services/access_code_service.dart';

/// Manages the list of staff access codes for the admin panel.
class AccessCodeProvider extends ChangeNotifier {
  final AccessCodeService _service;

  List<AccessCodeModel> _codes = [];
  ViewState _state = ViewState.idle;
  String? _errorMessage;

  StreamSubscription<List<AccessCodeModel>>? _codesSub;

  AccessCodeProvider(this._service);

  // ── Getters ───────────────────────────────────────────────────────────────

  List<AccessCodeModel> get codes => _codes;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _state == ViewState.loading;

  // ── Streams ───────────────────────────────────────────────────────────────

  void startListening() {
    _codesSub?.cancel();
    _setState(ViewState.loading);
    _codesSub = _service.streamCodes().listen((codes) {
      _codes = codes;
      _setState(ViewState.success);
    }, onError: (_) => _setError('Could not load access codes.'));
  }

  void stopListening() {
    _codesSub?.cancel();
    _codes = [];
    _setState(ViewState.idle);
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  /// Generates a new access code. Returns the generated code string on
  /// success so the caller can show it to the admin right away, or null on
  /// failure (check [errorMessage]).
  Future<String?> generateCode({String? label}) async {
    _clearError();
    try {
      final created = await _service.generateCode(label: label);
      return created.code;
    } on AppException catch (e) {
      _setError(e.message);
      return null;
    } catch (_) {
      _setError('Could not generate an access code.');
      return null;
    }
  }

  Future<bool> revokeCode(String id) async {
    _clearError();
    try {
      await _service.revokeCode(id);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not revoke the access code.');
      return false;
    }
  }

  Future<bool> reactivateCode(String id) async {
    _clearError();
    try {
      await _service.reactivateCode(id);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not reactivate the access code.');
      return false;
    }
  }

  Future<bool> deleteCode(String id) async {
    _clearError();
    try {
      await _service.deleteCode(id);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not delete the access code.');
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
    _codesSub?.cancel();
    super.dispose();
  }
}
