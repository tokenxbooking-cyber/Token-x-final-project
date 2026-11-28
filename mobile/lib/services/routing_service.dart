// lib/services/routing_service.dart
//
// Abstract routing interface + OSRM implementation.
//
// KEY RULES (OSRM demo endpoint compliance):
//  - Throttled: minimum 3 seconds between route requests for the same pair.
//  - Not used on every GPS update — only when origin/destination change >50 m.
//  - The endpoint is configurable via kRoutingBaseUrl so production can use
//    a different provider without touching any widget code.

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';
import '../models/route_result.dart';
import '../globals.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Abstract interface
// ─────────────────────────────────────────────────────────────────────────────
abstract class RoutingService {
  /// Calculates a route from [origin] to [destination].
  /// Returns null on network failure or if the route cannot be found.
  Future<RouteResult?> getRoute({
    required LatLng origin,
    required LatLng destination,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
//  OSRM implementation
// ─────────────────────────────────────────────────────────────────────────────
class OsrmRoutingService implements RoutingService {
  static final OsrmRoutingService instance = OsrmRoutingService._();
  OsrmRoutingService._();

  // Throttle state: skip repeat requests for the same points within 3 s
  LatLng? _lastOrigin;
  LatLng? _lastDest;
  RouteResult? _lastResult;
  DateTime? _lastRequestTime;
  static const _throttleSeconds = 3;

  @override
  Future<RouteResult?> getRoute({
    required LatLng origin,
    required LatLng destination,
  }) async {
    // Skip if called too recently for essentially the same route
    if (_shouldSkip(origin, destination)) return _lastResult;

    final coord = '${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}';

    // 1. Try Mapbox Directions API if access token is configured
    if (kMapboxAccessToken.isNotEmpty) {
      final mapboxUri = Uri.parse(
          'https://api.mapbox.com/directions/v5/mapbox/driving/$coord'
          '?geometries=geojson&overview=full&steps=false&access_token=$kMapboxAccessToken');
      try {
        final resp = await http.get(mapboxUri).timeout(const Duration(seconds: 10));
        if (resp.statusCode == 200) {
          final json = jsonDecode(resp.body) as Map<String, dynamic>;
          if (json['code'] == 'Ok') {
            final routes = json['routes'] as List<dynamic>;
            if (routes.isNotEmpty) {
              final route = routes.first as Map<String, dynamic>;
              final distanceM = (route['distance'] as num).toDouble();
              final durationS = (route['duration'] as num).toDouble();
              final geometry = route['geometry'] as Map<String, dynamic>;
              final coordinates =
                  (geometry['coordinates'] as List<dynamic>).cast<List<dynamic>>();
              final polyline = coordinates
                  .map((c) => LatLng(
                        (c[1] as num).toDouble(),
                        (c[0] as num).toDouble(),
                      ))
                  .toList();
              final result = RouteResult(
                distanceKm: distanceM / 1000,
                durationMinutes: (durationS / 60).ceil(),
                polylinePoints: polyline,
              );
              _lastOrigin = origin;
              _lastDest = destination;
              _lastResult = result;
              _lastRequestTime = DateTime.now();
              return result;
            }
          }
        }
      } catch (_) {
        // Fall back to OSRM
      }
    }

    // 2. Fall back to OSRM
    final uri = Uri.parse(
        '$kRoutingBaseUrl/route/v1/driving/$coord'
        '?overview=full&geometries=geojson&steps=false');

    try {
      final resp =
          await http.get(uri).timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return null;

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      if (json['code'] != 'Ok') return null;

      final routes = json['routes'] as List<dynamic>;
      if (routes.isEmpty) return null;

      final route = routes.first as Map<String, dynamic>;
      final distanceM = (route['distance'] as num).toDouble();
      final durationS = (route['duration'] as num).toDouble();

      // Parse GeoJSON geometry coordinates
      final geometry = route['geometry'] as Map<String, dynamic>;
      final coordinates =
          (geometry['coordinates'] as List<dynamic>).cast<List<dynamic>>();
      final polyline = coordinates
          .map((c) => LatLng(
                (c[1] as num).toDouble(),
                (c[0] as num).toDouble(),
              ))
          .toList();

      final result = RouteResult(
        distanceKm: distanceM / 1000,
        durationMinutes: (durationS / 60).ceil(),
        polylinePoints: polyline,
      );

      _lastOrigin = origin;
      _lastDest = destination;
      _lastResult = result;
      _lastRequestTime = DateTime.now();

      return result;
    } catch (_) {
      return null;
    }
  }

  bool _shouldSkip(LatLng origin, LatLng destination) {
    if (_lastResult == null ||
        _lastOrigin == null ||
        _lastDest == null ||
        _lastRequestTime == null) {
      return false;
    }
    final elapsed =
        DateTime.now().difference(_lastRequestTime!).inSeconds;
    if (elapsed < _throttleSeconds) {
      // Also check that origin/destination haven't moved significantly
      if (_approxEqual(origin, _lastOrigin!) &&
          _approxEqual(destination, _lastDest!)) {
        return true;
      }
    }
    return false;
  }

  /// Returns true if two points are within ~50 m of each other.
  bool _approxEqual(LatLng a, LatLng b) {
    return (a.latitude - b.latitude).abs() < 0.0005 &&
        (a.longitude - b.longitude).abs() < 0.0005;
  }
}
