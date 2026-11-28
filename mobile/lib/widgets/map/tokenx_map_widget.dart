// lib/widgets/map/tokenx_map_widget.dart
//
// Core reusable MapLibre map wrapper.
// All other map widgets should compose this one rather than creating
// MapLibreMap directly, so the tile provider can be changed in one place.

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../globals.dart';

export 'package:maplibre_gl/maplibre_gl.dart'
    show MapLibreMapController, LatLng, CameraPosition, CameraUpdate;

typedef MapCreatedCallback = void Function(MapLibreMapController controller);

class TokenXMapWidget extends StatelessWidget {
  /// Initial camera position. Defaults to Raipur city centre.
  final CameraPosition initialCameraPosition;

  /// Called when the underlying MapLibreMap is ready.
  final MapCreatedCallback? onMapCreated;

  /// Called when the map style has fully loaded (safe to add layers/sources).
  final VoidCallback? onStyleLoaded;

  final bool myLocationEnabled;
  final bool trackCameraPosition;

  const TokenXMapWidget({
    super.key,
    this.initialCameraPosition = const CameraPosition(
      target: LatLng(21.2514, 81.6296), // Raipur default
      zoom: 13.0,
    ),
    this.onMapCreated,
    this.onStyleLoaded,
    this.myLocationEnabled = false,
    this.trackCameraPosition = false,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MapLibreMap(
          styleString: kMapStyleUrl,
          initialCameraPosition: initialCameraPosition,
          onMapCreated: onMapCreated,
          onStyleLoadedCallback: onStyleLoaded,
          myLocationEnabled: myLocationEnabled,
          trackCameraPosition: trackCameraPosition,
          compassEnabled: true,
          rotateGesturesEnabled: true,
          tiltGesturesEnabled: false,
          annotationOrder: const [
            AnnotationType.line,
            AnnotationType.symbol,
            AnnotationType.circle,
            AnnotationType.fill,
          ],
        ),

        // ── OSM Attribution ───────────────────────────────────────────────
        // Required by OpenFreeMap and OpenStreetMap.
        Positioned(
          bottom: 4,
          right: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              kMapAttribution,
              style: const TextStyle(fontSize: 9, color: Color(0xFF555555)),
            ),
          ),
        ),
      ],
    );
  }
}
