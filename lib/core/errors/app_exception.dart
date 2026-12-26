// ============================================================================
// lib/core/errors/app_exception.dart
//
// All Supabase errors are caught and re-thrown as AppException so the UI never
// displays a raw Postgres or GoTrue error to the user.
//
// Example: signing in with a bad password throws
//          AuthException("Invalid login credentials") →
//          AppException.fromAuth() converts it to
//          "Incorrect email or password." — which a donor can actually act on.
// ============================================================================

import 'package:supabase_flutter/supabase_flutter.dart';

/// A uniform error type used across every service in BloodLink.
///
/// The [message] field is always safe to display directly to the user.
/// The [code] and [originalError] fields are for debugging — do not show
/// them in the UI.
class AppException implements Exception {
  /// User-facing, plain-English error message.
  final String message;

  /// Optional machine-readable error code (e.g. 'invalid-credential').
  final String? code;

  /// The underlying error for debugging purposes. Never surface this to users.
  final Object? originalError;

  const AppException({required this.message, this.code, this.originalError});

  @override
  String toString() => 'AppException(code: $code, message: $message)';

  // ── Factory constructors ────────────────────────────────────────────────

  /// Translates a Supabase [AuthException] into a friendly [AppException].
  ///
  /// GoTrue reports failures as human-readable sentences rather than stable
  /// machine codes, so this matches on the message text. Matching is done on a
  /// lowercased substring so wording tweaks between Supabase releases (e.g.
  /// "Invalid login credentials" → "invalid login credentials") do not silently
  /// drop a case through to the generic fallback.
  factory AppException.fromAuth(AuthException e) {
    final raw = e.message.toLowerCase();

    final (String friendlyMessage, String code) = switch (raw) {
      // Sign-in failures
      _
          when raw.contains('invalid login credentials') ||
              raw.contains('invalid credentials') =>
        ('Incorrect email or password.', 'invalid-credential'),

      // The account exists but the confirmation link was never clicked. This
      // should not happen once email confirmation is disabled (see
      // SUPABASE_SETUP.md step 3), but a clear message beats a mystery if the
      // setting is ever switched back on.
      _ when raw.contains('email not confirmed') => (
        'Please confirm your email address before signing in.',
        'email-not-confirmed',
      ),

      // Registration failures
      _
          when raw.contains('already registered') ||
              raw.contains('already been registered') ||
              raw.contains('user already exists') =>
        ('This email is already registered.', 'email-already-in-use'),

      _
          when raw.contains('password should be') ||
              raw.contains('password is too short') ||
              raw.contains('weak password') =>
        ('Password is too weak. Use at least 6 characters.', 'weak-password'),

      _
          when raw.contains('invalid email') ||
              raw.contains('unable to validate email') =>
        ('Please enter a valid email address.', 'invalid-email'),

      // Network
      _
          when raw.contains('failed host lookup') ||
              raw.contains('socketexception') ||
              raw.contains('network') =>
        ('No internet connection. Please try again.', 'network-request-failed'),

      // Rate limiting
      _ when raw.contains('rate limit') || raw.contains('too many requests') =>
        (
          'Too many attempts. Please wait a moment and try again.',
          'too-many-requests',
        ),

      // Account state
      _ when raw.contains('user is banned') || raw.contains('disabled') => (
        'This account has been disabled. Please contact support.',
        'user-disabled',
      ),

      // Catch-all — never expose the raw message to users
      _ => ('Something went wrong. Please try again.', 'auth-error'),
    };

    return AppException(message: friendlyMessage, code: code, originalError: e);
  }

  /// Wraps a database (PostgREST/Postgres) error.
  ///
  /// A few Postgres conditions map to something the user can genuinely act on
  /// — a duplicate phone number, or being blocked by row level security. Those
  /// get a specific message; everything else gets the safe generic one, with
  /// [originalError] preserved for logging.
  factory AppException.fromDatabase(Object e) {
    if (e is AppException) return e;
    if (e is AuthException) return AppException.fromAuth(e);

    if (e is PostgrestException) {
      switch (e.code) {
        // unique_violation — phone or unique constraint
        case '23505':
          return AppException(
            message:
                'This phone number is already registered to another account.',
            code: 'phone-already-in-use',
            originalError: e,
          );

        // insufficient_privilege — raised by the RPC guards, and by RLS.
        case '42501':
          return AppException(
            message: 'You do not have permission to perform this action.',
            code: 'permission-denied',
            originalError: e,
          );

        // no_data_found — raised by respond_to_request or access code validation
        case 'P0002':
          return AppException(
            message: e.message.isNotEmpty
                ? e.message
                : 'Invalid access code or record not found.',
            code: 'not-found',
            originalError: e,
          );

        // PostgREST's own "row level security violated" code.
        case '42P01':
          return AppException(
            message: 'You do not have permission to view this data.',
            code: 'permission-denied',
            originalError: e,
          );
      }

      if (e.message.isNotEmpty) {
        return AppException(
          message: e.message,
          code: e.code ?? 'database-error',
          originalError: e,
        );
      }
    }

    return AppException(
      message:
          'A database error occurred. Please check your connection and try again.',
      code: 'database-error',
      originalError: e,
    );
  }

  /// Wraps a storage (file upload/download) error.
  factory AppException.fromStorage(Object e) {
    return AppException(
      message:
          'File upload failed. Please check your connection and try again.',
      code: 'storage-error',
      originalError: e,
    );
  }

  /// Wraps a network/HTTP error.
  factory AppException.fromNetwork(Object e, {String? details}) {
    return AppException(
      message: 'A network error occurred. Please check your connection.',
      code: 'network-error',
      originalError: e,
    );
  }

  /// Generic fallback for unexpected errors.
  factory AppException.unexpected(Object e) {
    return AppException(
      message: 'An unexpected error occurred. Please try again.',
      code: 'unexpected',
      originalError: e,
    );
  }
}
