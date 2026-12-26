// ============================================================================
// lib/providers/auth_provider.dart
//
// The most important provider in the app. It:
//   - Listens to Supabase Auth state changes and keeps the app in sync
//   - Holds the current UserModel (populated after login/register)
//   - Exposes login, register, logout, and password reset actions
//   - Drives the root navigator decision: show auth screens or the main app
//
// ARCHITECTURE: UI → AuthProvider → AuthService → Supabase
// The UI never calls AuthService directly.
// ============================================================================

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:bloodlink/core/enums/app_enums.dart';
import 'package:bloodlink/core/errors/app_exception.dart';
import 'package:bloodlink/core/models/geo_point.dart';
import 'package:bloodlink/models/donor_model.dart';
import 'package:bloodlink/models/user_model.dart';
import 'package:bloodlink/services/auth_service.dart';
import 'package:bloodlink/services/eligibility_service.dart';
import 'package:bloodlink/services/notification_service.dart';

/// Manages authentication state and exposes auth actions to the UI.
///
/// Listen to [currentUser] and [state] in the root widget to decide which
/// screen tree to show.
class AuthProvider extends ChangeNotifier {
  final AuthService _authService;
  final EligibilityService _eligibilityService;
  final NotificationService _notificationService;

  UserModel _currentUser = UserModel.empty();
  ViewState _state = ViewState.idle;
  String? _errorMessage;

  /// StreamSubscription so we can cancel it when this provider is disposed.
  StreamSubscription<dynamic>? _authSub;
  StreamSubscription<UserModel?>? _userDocSub;
  String? _lastInitializedUid;
  String? _subscribedUid;

  AuthProvider(
    this._authService,
    this._eligibilityService,
    this._notificationService,
  ) {
    // Supabase restores a persisted session synchronously on startup, so a
    // returning user is already known here and we can skip straight to loading
    // their profile rather than flashing the login screen first.
    final authUser = _authService.auth.currentUser;
    if (authUser != null) {
      _state = ViewState.loading;
      _subscribeToUserDoc(authUser.id);
    } else {
      _state = ViewState.idle;
    }
    _listenToAuthState();
  }

  // ── Getters ───────────────────────────────────────────────────────────────

  UserModel get currentUser => _currentUser;
  ViewState get state => _state;
  String? get errorMessage => _errorMessage;

  bool get isLoggedIn => _currentUser.isNotEmpty;
  bool get isLoading => _state == ViewState.loading;
  bool get isDonor => _currentUser.isDonor;
  bool get isStaff => _currentUser.isStaff;
  bool get isAdmin => _currentUser.isAdmin;

  // ── Auth state listener ───────────────────────────────────────────────────

  /// Subscribes to Supabase Auth state changes.
  ///
  /// When the stream emits a non-null user, we subscribe to their profile row
  /// and update [currentUser]. When it emits null, we clear the user.
  void _listenToAuthState() {
    _authSub = _authService.authStateChanges.listen((authUser) async {
      if (authUser == null) {
        _subscribedUid = null;
        _userDocSub?.cancel();
        _userDocSub = null;
        _currentUser = UserModel.empty();
        _lastInitializedUid = null;
        _setState(ViewState.idle);
        return;
      }

      _subscribeToUserDoc(authUser.id);
    }, onError: (_) => _setState(ViewState.idle));
  }

  /// Subscribes to the current user's profile row for real-time updates.
  void _subscribeToUserDoc(String uid) {
    if (_subscribedUid == uid && _userDocSub != null) return;
    _subscribedUid = uid;
    _userDocSub?.cancel();
    if (_currentUser.isEmpty || _currentUser.uid != uid) {
      _setState(ViewState.loading);
    }
    _userDocSub = _authService
        .streamUserDoc(uid)
        .listen(
          (user) async {
            if (user != null) {
              // Automatically log out if deactivated
              if (!user.isActive) {
                _subscribedUid = null;
                _userDocSub?.cancel();
                _userDocSub = null;
                await _authService.logout();
                _currentUser = UserModel.empty();
                _setState(ViewState.idle);
                return;
              }

              _currentUser = user;
              _setState(ViewState.success);

              // Initialise push notifications and register FCM token only if session changed
              if (_lastInitializedUid != user.uid) {
                _lastInitializedUid = user.uid;
                _notificationService.init(currentFcmToken: user.fcmToken);
              }
            } else {
              // Document deleted — sign out gracefully
              _subscribedUid = null;
              _userDocSub?.cancel();
              _userDocSub = null;
              await _authService.logout();
              _currentUser = UserModel.empty();
              _setState(ViewState.idle);
            }
          },
          onError: (Object err) {
            _setError('Could not stream user profile: $err');
          },
        );
  }

  /// Manually pulls the latest user profile row from the database.
  Future<void> refreshUser() async {
    if (_currentUser.isEmpty) return;
    try {
      final user = await _authService.fetchCurrentUser();
      if (user != null) {
        _currentUser = user;
        notifyListeners();
      }
    } catch (_) {
      // Ignore errors on manual refresh to avoid breaking the UI flow
    }
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  /// Registers a new donor account.
  ///
  /// Returns true on success. On failure, sets [errorMessage] and returns false.
  Future<bool> registerDonor({
    required String fullName,
    required String email,
    required String password,
    required String phone,
    required String bloodGroup,
    required Gender gender,
    required DateTime dateOfBirth,
    required double weightKg,
    required String address,
    GeoPoint? location,
    File? bloodTestFile,
    Uint8List? bloodTestBytes,
  }) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      try {
        await _notificationService.init();
      } catch (e) {
        debugPrint(
          'Non-fatal error initializing notifications during registration: $e',
        );
      }

      var user = await _authService.registerDonor(
        fullName: fullName,
        email: email,
        password: password,
        phone: phone,
        bloodGroup: bloodGroup,
        gender: gender,
        dateOfBirth: dateOfBirth,
        weightKg: weightKg,
        address: address,
        location: location,
        bloodTestUrl: null,
      );

      if (bloodTestBytes != null) {
        final testUrl = await _authService.uploadBloodTestBytes(
          user.uid,
          bloodTestBytes,
        );
        await _authService.updateUserFields(user.uid, {
          'bloodTestUrl': testUrl,
        });
        user = user.copyWith(bloodTestUrl: testUrl);
      } else if (bloodTestFile != null) {
        final testUrl = await _authService.uploadBloodTestDocument(
          user.uid,
          bloodTestFile,
        );
        await _authService.updateUserFields(user.uid, {
          'bloodTestUrl': testUrl,
        });
        user = user.copyWith(bloodTestUrl: testUrl);
      }

      // Immediately compute eligibility after registration so the donor
      // sees the correct status on their first screen.
      await _computeAndSaveEligibility(user, weightKg: weightKg);

      // Trigger registration notifications
      try {
        await _notificationService.send(
          userId: user.uid,
          title: 'Welcome to BloodLink! ❤️',
          body:
              'Thank you for registering, $fullName. Your profile is currently pending review.',
          type: NotificationType.system,
        );

        await _notificationService.sendToRole(
          role: UserRole.admin,
          title: 'New Donor Registered ✨',
          body:
              '$fullName ($bloodGroup) has registered and is pending verification.',
          type: NotificationType.system,
          data: {'userId': user.uid},
        );
      } catch (e) {
        debugPrint('Error triggering registration notifications: $e');
      }

      _currentUser = user;
      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Registration failed. Please try again.');
      return false;
    }
  }

  /// Registers a new hospital staff account using an access code.
  ///
  /// Returns true on success. On failure, sets [errorMessage] and returns false.
  Future<bool> registerStaff({
    required String fullName,
    required String email,
    required String password,
    required String phone,
    required String bloodGroup,
    required Gender gender,
    required DateTime dateOfBirth,
    required String hospital,
    GeoPoint? hospitalLocation,
    required String accessCode,
  }) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      try {
        await _notificationService.init();
      } catch (e) {
        debugPrint(
          'Non-fatal error initializing notifications during registration: $e',
        );
      }

      final user = await _authService.registerStaff(
        fullName: fullName,
        email: email,
        password: password,
        phone: phone,
        bloodGroup: bloodGroup,
        gender: gender,
        dateOfBirth: dateOfBirth,
        hospital: hospital,
        hospitalLocation: hospitalLocation,
        accessCode: accessCode,
      );

      // Trigger registration notifications
      try {
        await _notificationService.send(
          userId: user.uid,
          title: 'Welcome to BloodLink! ❤️',
          body:
              'Thank you for registering, $fullName. Your staff account at $hospital is active.',
          type: NotificationType.system,
        );

        await _notificationService.sendToRole(
          role: UserRole.admin,
          title: 'New Staff Registered ✨',
          body:
              '$fullName has self-registered as staff at $hospital using an access code.',
          type: NotificationType.system,
          data: {'userId': user.uid},
        );
      } catch (e) {
        debugPrint('Error triggering registration notifications: $e');
      }

      _currentUser = user;
      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Registration failed. Please try again.');
      return false;
    }
  }

  /// Checks whether [code] is a currently valid staff access code.
  Future<bool> isAccessCodeValid(String code) =>
      _authService.isAccessCodeValid(code);

  /// Checks if a phone number is already registered.
  Future<bool> isPhoneRegistered(String phone) =>
      _authService.isPhoneRegistered(phone);

  /// Checks if an email is already registered.
  ///
  /// The old version also called fetchSignInMethodsForEmail as a fallback.
  /// Supabase has no client-side equivalent — and by design: an endpoint that
  /// confirms whether an arbitrary email has an account is an account
  /// enumeration vector. The single database check covers every account,
  /// because a profile row is created in the same transaction as the sign-up.
  Future<bool> isEmailRegistered(String email) =>
      _authService.isEmailRegistered(email);

  /// Uploads a blood test document to storage and updates verification details.
  Future<bool> uploadBloodTestResult(File file) async {
    _errorMessage = null;
    try {
      final uid = _currentUser.uid;
      final storageUrl = await _authService.uploadBloodTestDocument(uid, file);

      final updatedUser = _currentUser.copyWith(
        verificationStatus: 'pending',
        bloodTestUrl: storageUrl,
        clearScheduledTest: true,
      );

      await _authService.updateUserFields(uid, updatedUser.toMap());

      // Update local state cache
      _currentUser = updatedUser;
      notifyListeners();
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Failed to upload blood test result: $e';
      notifyListeners();
      return false;
    }
  }

  /// Signs in with email and password.
  ///
  /// Returns true on success. On failure, sets [errorMessage] and returns false.
  ///
  /// We load the Firestore profile here (rather than relying on the async
  /// auth-state listener) so that by the time this returns, [currentUser] is
  /// populated and [state] is success. The caller can then route straight to
  /// the correct shell without the AuthGate flashing a "loading" screen.
  /// The listener recognises the already-loaded user and skips a refetch.
  Future<bool> login(String email, String password) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      await _authService.login(email, password);
      final user = await _authService.fetchCurrentUser();
      if (user == null) {
        // Auth succeeded but the profile row is missing — sign back out.
        await _authService.logout();
        _setError('We could not load your profile. Please contact support.');
        return false;
      }
      _currentUser = user;
      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Login failed. Please try again.');
      return false;
    }
  }

  /// Signs out and clears all local state.
  Future<void> logout() async {
    _setState(ViewState.loading);
    try {
      final uid = _currentUser.uid;
      if (uid.isNotEmpty) {
        // Clear FCM token on logout to prevent other users on this device from receiving their notifications
        await _authService.saveFcmToken(uid, null);
      }
    } catch (e) {
      debugPrint('Error clearing FCM token during logout: $e');
    }
    _subscribedUid = null;
    _userDocSub?.cancel();
    _userDocSub = null;
    await _authService.logout();
    _currentUser = UserModel.empty();
    _lastInitializedUid = null;
    _setState(ViewState.idle);
  }

  /// Sends a password reset email.
  ///
  /// Returns true on success. Sets [errorMessage] on failure.
  Future<bool> sendPasswordReset(String email) async {
    _clearError();
    _setState(ViewState.loading);
    try {
      await _authService.sendPasswordReset(email);
      _setState(ViewState.success);
      return true;
    } on AppException catch (e) {
      _setError(e.message);
      return false;
    } catch (_) {
      _setError('Could not send reset email. Please try again.');
      return false;
    }
  }

  /// Updates the locally cached [currentUser] without a database round-trip.
  ///
  /// Call this from other providers (e.g. UserProvider) after a profile update
  /// so the header/avatar refresh immediately.
  void updateCachedUser(UserModel updated) {
    _currentUser = updated;
    notifyListeners();
  }

  // ── Eligibility helper ────────────────────────────────────────────────────

  /// Computes and writes initial eligibility for a newly registered donor.
  ///
  /// This runs ONCE right after registration so the donor's screen shows the
  /// correct eligibility status from the very first load, rather than waiting
  /// for EligibilityService to be triggered by a later action.
  Future<void> _computeAndSaveEligibility(
    UserModel user, {
    required double weightKg,
  }) async {
    try {
      // Build a minimal DonorModel to pass to EligibilityService
      final tempDonor = DonorModel.initial(
        uid: user.uid,
        weightKg: weightKg,
        address: '',
      );
      final result = _eligibilityService.check(user: user, donor: tempDonor);

      // Go through AuthService — never write raw table names outside a service.
      await _authService.updateDonorFields(user.uid, {
        'isEligible': result.isEligible,
        'ineligibilityReason': result.reason,
      });
    } catch (_) {
      // Non-fatal — EligibilityService will correct this on next profile load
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
    _authSub?.cancel();
    _userDocSub?.cancel();
    super.dispose();
  }
}
