// ============================================================================
// lib/services/location_service.dart
//
// GPS-based distance utilities for the donor matching flow.
//
// ── NOTHING HERE COSTS MONEY ────────────────────────────────────────────────
//   `geolocator` reads the device's own GPS chip through the OS. There is no
//   Google Maps API key, no Places call, no billing account involved — so the
//   move off Firebase's pay-as-you-go plan does not affect location at all.
//   Reverse geocoding (coordinates → street address) is done in the UI layer
//   via OpenStreetMap's free Nominatim service, and the only Google reference
//   left in the app is a plain maps.google.com/dir link, which is just a URL.
//
// WHY CLIENT-SIDE FILTERING (not a database geo-query):
//   We fetch candidates by blood group first (a cheap indexed query) and then
//   filter by distance in Dart — perfectly adequate for the donor counts a
//   blood bank would realistically have.
//
//   In a production system with tens of thousands of donors, the recommended
//   approach is the PostGIS extension (available in Supabase) for the initial
//   geo-filter, then sort by exact distance in Dart.
// ============================================================================

import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';
import 'package:bloodlink/core/models/geo_point.dart';

/// GPS and distance utilities for the donor matching flow.
class LocationService {
  // ── Permission ────────────────────────────────────────────────────────────

  /// Requests location permission from the OS.
  ///
  /// Returns true if permission is granted (while-in-use or always).
  /// Returns false for denied or permanently denied — never throws.
  Future<bool> requestPermission() async {
    try {
      var status = await Geolocator.checkPermission();

      if (status == LocationPermission.denied) {
        status = await Geolocator.requestPermission();
      }

      if (status == LocationPermission.deniedForever) {
        // User has permanently denied — open App Settings so they can grant permission
        debugPrint(
          'LocationService: location permission permanently denied. Prompting to open app settings...',
        );
        await Geolocator.openAppSettings();
        return false;
      }

      return status == LocationPermission.whileInUse ||
          status == LocationPermission.always;
    } catch (e, stack) {
      // Location service may not be available on all devices/simulators.
      debugPrint('LocationService.requestPermission exception: $e\n$stack');
      return false;
    }
  }

  // ── Position ──────────────────────────────────────────────────────────────

  /// Whether device location services (GPS) are switched on.
  ///
  /// Never throws — treats an unavailable check as "off".
  Future<bool> isServiceEnabled() async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  /// Gets the device's current GPS position.
  ///
  /// Returns null if location services are off, permission is denied, or the
  /// position cannot be obtained in time. On mobile, falls back to the last
  /// known position when a fresh fix times out (better than nothing for
  /// distance estimates).
  Future<Position?> getCurrentPosition() async {
    // 1. Device-level check: GPS switched off. If off, open settings to let user enable it.
    if (!await isServiceEnabled()) {
      debugPrint(
        'LocationService: device location services are disabled. Prompting to enable...',
      );
      await Geolocator.openLocationSettings();

      // Wait a brief moment for user to potentially toggle it
      await Future.delayed(const Duration(milliseconds: 1500));

      if (!await isServiceEnabled()) {
        debugPrint(
          'LocationService: device location services are still disabled.',
        );
        return null;
      }
    }

    // 2. App-level permission check and request
    final hasPermission = await requestPermission();
    if (!hasPermission) return null;

    // 3. Fresh fix, with last-known fallback on mobile
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy:
              LocationAccuracy.medium, // saves battery for non-emergency use
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (e, stack) {
      debugPrint('LocationService.getCurrentPosition exception: $e\n$stack');
      // getLastKnownPosition is not supported on web.
      if (kIsWeb) return null;
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  /// Gets the current position as a [GeoPoint].
  ///
  /// Returns null when location is unavailable or permission is denied.
  Future<GeoPoint?> getCurrentGeoPoint() async {
    final position = await getCurrentPosition();
    if (position == null) return null;
    return GeoPoint(position.latitude, position.longitude);
  }

  // ── Distance ──────────────────────────────────────────────────────────────

  /// Calculates the straight-line distance between two [GeoPoint]s in km.
  ///
  /// Uses the Haversine formula via Geolocator, rounded to one decimal place.
  double distanceKm(GeoPoint a, GeoPoint b) {
    final metres = Geolocator.distanceBetween(
      a.latitude,
      a.longitude,
      b.latitude,
      b.longitude,
    );
    // Round to 1 decimal place for clean display
    return (metres / 1000 * 10).roundToDouble() / 10;
  }

  // NOTE: filterByRadius() was removed as dead code. Proximity filtering and
  // ranking both live in MatchingService.rank(), which scores distance rather
  // than applying a hard radius cut-off — a second, unused implementation of
  // the same idea was only ever going to drift from it.
}
