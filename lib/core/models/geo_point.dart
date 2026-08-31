// ============================================================================
// lib/core/models/geo_point.dart
//
// BloodLink's own GeoPoint, replacing the one that used to come from
// cloud_firestore.
//
// WHY IT KEEPS THE SAME NAME AND SHAPE:
//   GeoPoint(lat, lng) with .latitude / .longitude appears in 36 places across
//   services, providers and views. Matching the old API exactly means the
//   migration off Firestore is a one-line import swap in each of those files
//   rather than 36 opportunities to transpose a latitude and a longitude.
//
// STORAGE FORMAT:
//   Serialised to a jsonb column as {"latitude": <double>, "longitude": <double>}.
//   No PostGIS is involved — distances are already computed in Dart by
//   LocationService.distanceKm(), so the database only ever needs to hand the
//   two numbers back.
// ============================================================================

/// A geographical point represented by latitude and longitude in degrees.
class GeoPoint {
  /// Latitude in degrees, between -90 and 90.
  final double latitude;

  /// Longitude in degrees, between -180 and 180.
  final double longitude;

  const GeoPoint(this.latitude, this.longitude);

  // ── Serialisation ─────────────────────────────────────────────────────────

  /// Reads a GeoPoint from a jsonb column value.
  ///
  /// Returns null for null, for a non-map value, or when either coordinate is
  /// missing or unparseable — a half-formed location is worse than none, since
  /// it would silently place a donor at the equator.
  static GeoPoint? fromJson(Object? value) {
    if (value is! Map) return null;

    final lat = _toDouble(value['latitude']);
    final lng = _toDouble(value['longitude']);
    if (lat == null || lng == null) return null;

    return GeoPoint(lat, lng);
  }

  /// The map written to a jsonb column.
  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
  };

  static double? _toDouble(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  // ── Value semantics ───────────────────────────────────────────────────────

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GeoPoint &&
          other.latitude == latitude &&
          other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'GeoPoint(lat: $latitude, lng: $longitude)';
}
