// lib/services/location_service.dart
//
// Abstraction over device GPS.
// Uses maplibre_gl's LatLng throughout for consistency.

import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

// Re-export LatLng so callers can import from here if needed
export 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

// ─────────────────────────────────────────────────────────────────────────────
//  Haversine helper (pure — no device access)
// ─────────────────────────────────────────────────────────────────────────────

/// Calculates the straight-line distance between two points in kilometres.
double haversineKm(LatLng a, LatLng b) {
  const R = 6371.0;
  final dLat = _toRad(b.latitude - a.latitude);
  final dLon = _toRad(b.longitude - a.longitude);
  final h = _hav(dLat) +
      math.cos(_toRad(a.latitude)) *
          math.cos(_toRad(b.latitude)) *
          _hav(dLon);
  return R * 2 * math.asin(math.sqrt(h));
}

double _toRad(double deg) => deg * math.pi / 180;
double _hav(double r) {
  final s = math.sin(r / 2);
  return s * s;
}

/// Formats distance as a human-readable string (e.g. "2.4 km", "450 m").
String formatDistance(double km) {
  if (km < 1) return '${(km * 1000).round()} m';
  return '${km.toStringAsFixed(1)} km';
}

// ─────────────────────────────────────────────────────────────────────────────
//  Permission state enum
// ─────────────────────────────────────────────────────────────────────────────
enum LocationPermissionState {
  granted,
  denied,
  permanentlyDenied,
  serviceDisabled,
}

// ─────────────────────────────────────────────────────────────────────────────
//  Abstract interface
// ─────────────────────────────────────────────────────────────────────────────
abstract class LocationService {
  Future<LatLng?> getCurrentLocation();
  Stream<LatLng?> getLocationStream();
  Future<LocationPermissionState> checkPermission();
  Future<LocationPermissionState> requestPermission();
}

// ─────────────────────────────────────────────────────────────────────────────
//  Concrete implementation using geolocator
// ─────────────────────────────────────────────────────────────────────────────
class GeolocatorLocationService implements LocationService {
  static final GeolocatorLocationService instance =
      GeolocatorLocationService._();
  GeolocatorLocationService._();

  @override
  Future<LocationPermissionState> checkPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return LocationPermissionState.serviceDisabled;
    return _mapPerm(await Geolocator.checkPermission());
  }

  @override
  Future<LocationPermissionState> requestPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return LocationPermissionState.serviceDisabled;

    final current = await Geolocator.checkPermission();
    if (current == LocationPermission.deniedForever) {
      return LocationPermissionState.permanentlyDenied;
    }

    return _mapPerm(await Geolocator.requestPermission());
  }

  @override
  Future<LatLng?> getCurrentLocation() async {
    try {
      final state = await requestPermission();
      if (state != LocationPermissionState.granted) {
        return null;
      }

      // 1. Try instant last known position first (<10ms on native)
      if (!kIsWeb) {
        try {
          final lastPos = await Geolocator.getLastKnownPosition();
          if (lastPos != null) {
            return LatLng(lastPos.latitude, lastPos.longitude);
          }
        } catch (_) {}
      }

      // 2. Fetch fresh position (high accuracy first, then balanced fallback)
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        return LatLng(pos.latitude, pos.longitude);
      } catch (_) {
        final fallbackPos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 5),
          ),
        );
        return LatLng(fallbackPos.latitude, fallbackPos.longitude);
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<LatLng?> getLocationStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    )
        .map<LatLng?>((pos) => LatLng(pos.latitude, pos.longitude))
        .handleError((_) => null);
  }

  LocationPermissionState _mapPerm(LocationPermission p) {
    switch (p) {
      case LocationPermission.always:
      case LocationPermission.whileInUse:
        return LocationPermissionState.granted;
      case LocationPermission.deniedForever:
        return LocationPermissionState.permanentlyDenied;
      default:
        return LocationPermissionState.denied;
    }
  }
}
