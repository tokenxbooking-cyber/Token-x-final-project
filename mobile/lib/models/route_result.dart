// lib/models/route_result.dart

import 'package:maplibre_gl/maplibre_gl.dart';

/// The result of a routing query.
class RouteResult {
  /// Straight-road distance in kilometres.
  final double distanceKm;

  /// Estimated travel duration in minutes.
  final int durationMinutes;

  /// Ordered list of coordinates forming the route polyline.
  final List<LatLng> polylinePoints;

  const RouteResult({
    required this.distanceKm,
    required this.durationMinutes,
    required this.polylinePoints,
  });
}
