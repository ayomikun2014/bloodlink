// ============================================================================
// lib/core/utils/db_parse.dart
//
// Conversion helpers between Postgres/PostgREST JSON values and Dart types.
//
// Postgres timestamptz columns arrive over PostgREST as ISO8601 strings
// ("2026-08-13T09:41:22.104512+00:00"), where Firestore used to hand back a
// Timestamp object. Every model's fromMap() runs through these helpers so the
// parsing rule — and the fallback when a value is missing or malformed — is
// written once instead of forty times.
// ============================================================================

/// Parsers for values coming back from Supabase/PostgREST.
abstract final class Db {
  // ── Dates ─────────────────────────────────────────────────────────────────

  /// Parses a timestamptz value into a local [DateTime], or null.
  ///
  /// Accepts an ISO8601 string (what PostgREST sends) or a [DateTime] (what an
  /// in-memory model round-trip can produce). Anything else yields null rather
  /// than throwing, so one bad row cannot take down a whole list screen.
  static DateTime? date(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value.toLocal();
    if (value is String) {
      if (value.isEmpty) return null;
      return DateTime.tryParse(value)?.toLocal();
    }
    return null;
  }

  /// Like [date], but falls back to [fallback] when the value is absent.
  static DateTime dateOr(Object? value, DateTime fallback) =>
      date(value) ?? fallback;

  /// Formats a [DateTime] for a timestamptz column, or null.
  ///
  /// Always sent as UTC so the value is unambiguous regardless of the device's
  /// timezone. Postgres converts it back on the way in.
  static String? iso(DateTime? value) => value?.toUtc().toIso8601String();

  // ── Scalars ───────────────────────────────────────────────────────────────

  /// Reads an integer column, tolerating the string form PostgREST can return
  /// for wide numeric types.
  static int intOr(Object? value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  /// Reads a double precision column.
  static double doubleOr(Object? value, double fallback) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? fallback;
    return fallback;
  }

  /// Reads a boolean column.
  static bool boolOr(Object? value, bool fallback) {
    if (value is bool) return value;
    if (value is String) {
      if (value == 'true' || value == 't') return true;
      if (value == 'false' || value == 'f') return false;
    }
    return fallback;
  }

  /// Reads a nullable boolean column (for tri-state fields such as
  /// scheduledTestIsPaid, where null means "no test scheduled").
  static bool? boolOrNull(Object? value) {
    if (value is bool) return value;
    if (value is String) {
      if (value == 'true' || value == 't') return true;
      if (value == 'false' || value == 'f') return false;
    }
    return null;
  }

  // ── Collections ───────────────────────────────────────────────────────────

  /// Reads a text[] column into a `List<String>`.
  static List<String> stringList(Object? value) {
    if (value is List) return value.map((e) => '$e').toList();
    return const [];
  }

  /// Reads a jsonb object column into a `Map<String, dynamic>`.
  static Map<String, dynamic> jsonMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }
}
