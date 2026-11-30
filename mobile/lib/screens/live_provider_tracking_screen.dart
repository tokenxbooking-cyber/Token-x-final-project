// lib/screens/live_provider_tracking_screen.dart
//
// FLOW B — Live Provider Tracking.
// Shows customer + provider on a real MapLibre map with route polyline and ETA.

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:geolocator/geolocator.dart'; // for distance math

import '../globals.dart';
import '../models/tracking_location.dart';
import '../models/route_result.dart';
import '../services/location_service.dart';
import '../services/routing_service.dart';
import '../services/tracking_service.dart';
import '../services/map_config.dart';
import '../widgets/location_guard_dialog.dart';
import 'chat_interface_screen.dart';

class LiveProviderTrackingScreen extends StatefulWidget {
  final String providerId;
  final String bookingId;
  final String providerName;
  final String serviceName;
  final String providerCategory;

  /// Optional initial provider location. Will be updated via polling.
  final TrackingLocation? initialProviderLocation;

  const LiveProviderTrackingScreen({
    super.key,
    required this.providerId,
    required this.bookingId,
    required this.providerName,
    this.serviceName = 'Service',
    this.providerCategory = 'Provider',
    this.initialProviderLocation,
  });

  @override
  State<LiveProviderTrackingScreen> createState() =>
      _LiveProviderTrackingScreenState();
}

class _LiveProviderTrackingScreenState
    extends State<LiveProviderTrackingScreen>
    with TickerProviderStateMixin {
  // ── Animation ─────────────────────────────────────────────────────────────
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  AnimationController? _markerAnimController;

  // ── Map ──────────────────────────────────────────────────────────────────
  MapLibreMapController? _mapController;
  bool _styleLoaded = false;
  static const _routeSourceId = 'tracking-route';
  static const _routeLayerId = 'tracking-route-line';

  // ── Location ─────────────────────────────────────────────────────────────
  final _locationSvc = GeolocatorLocationService.instance;
  final _router = OsrmRoutingService.instance;
  final _trackingSvc = TrackingService.instance;
  
  LatLng? _userLatLng;
  TrackingLocation? _providerLocation;
  StreamSubscription<TrackingLocation>? _trackingSub;

  // ── Route / ETA ───────────────────────────────────────────────────────────
  RouteResult? _route;
  LatLng? _lastRoutedProviderPos;

  // ── Markers ───────────────────────────────────────────────────────────────
  Symbol? _providerMarker;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1500))
      ..repeat(reverse: true);
    _pulseAnimation =
        Tween<double>(begin: 0.8, end: 1.2).animate(_pulseController);

    _providerLocation = widget.initialProviderLocation;
    _initTracking();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _markerAnimController?.dispose();
    _trackingSub?.cancel();
    super.dispose();
  }

  // ── Init ──────────────────────────────────────────────────────────────────
  Future<void> _initTracking() async {
    final permState = await LocationGuard.ensureLocationReady(
      context,
      reason:
          'Turn on device location so TokenX can show your live position alongside the provider.',
    );
    final loc = (permState == LocationPermissionState.granted)
        ? await _locationSvc.getCurrentLocation()
        : null;
    if (!mounted) return;
    setState(() => _userLatLng = loc);

    // Initial route fetch
    if (_providerLocation != null) {
      await _fetchRoute(LatLng(_providerLocation!.latitude, _providerLocation!.longitude));
    }

    // Subscribe to REALTIME GPS stream from Supabase
    _trackingSub = _trackingSvc.subscribeToProvider(widget.providerId).listen((location) async {
      if (!mounted) return;
      
      final isFirstLoad = _providerLocation == null;
      setState(() => _providerLocation = location);
      
      if (isFirstLoad) {
        await _updateProviderMarker();
        await _fetchRoute(LatLng(location.latitude, location.longitude));
        _fitBounds();
      } else {
        await _animateProviderMarker(location);
        await _checkRouteRecalculation(location);
      }
    });
  }

  Future<void> _animateProviderMarker(TrackingLocation newLoc) async {
    if (_mapController == null || _providerMarker == null) {
      await _updateProviderMarker();
      return;
    }

    final oldPos = _providerMarker!.options.geometry;
    final newPos = LatLng(newLoc.latitude, newLoc.longitude);
    if (oldPos == null || (oldPos.latitude == newPos.latitude && oldPos.longitude == newPos.longitude)) {
      return;
    }

    _markerAnimController?.dispose();
    _markerAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    final tween = Tween<double>(begin: 0.0, end: 1.0);

    _markerAnimController!.addListener(() async {
      final t = tween.evaluate(_markerAnimController!);
      final lat = oldPos.latitude + (newPos.latitude - oldPos.latitude) * t;
      final lng = oldPos.longitude + (newPos.longitude - oldPos.longitude) * t;
      
      try {
        await _mapController!.updateSymbol(
          _providerMarker!,
          SymbolOptions(geometry: LatLng(lat, lng)),
        );
      } catch (_) {}
    });

    _markerAnimController!.forward();
  }

  Future<void> _checkRouteRecalculation(TrackingLocation newLoc) async {
    if (_userLatLng == null) return;
    if (_lastRoutedProviderPos == null) {
       await _fetchRoute(LatLng(newLoc.latitude, newLoc.longitude));
       return;
    }
    
    // Recalculate route if provider moved > threshold
    final dist = Geolocator.distanceBetween(
      _lastRoutedProviderPos!.latitude,
      _lastRoutedProviderPos!.longitude,
      newLoc.latitude,
      newLoc.longitude,
    );
    
    if (dist > kRouteMinMovementMeters) {
      await _fetchRoute(LatLng(newLoc.latitude, newLoc.longitude));
    }
  }

  Future<void> _fetchRoute(LatLng origin) async {
    if (_userLatLng == null) return;
    final result = await _router.getRoute(
      origin: origin,
      destination: _userLatLng!,
    );
    if (!mounted) return;
    
    setState(() {
      _route = result;
      _lastRoutedProviderPos = origin;
    });
    
    if (_styleLoaded && result != null) await _drawRoute(result);
  }

  // ── Map ───────────────────────────────────────────────────────────────────
  void _onMapCreated(MapLibreMapController controller) {
    _mapController = controller;
  }

  Future<void> _onStyleLoaded() async {
    setState(() => _styleLoaded = true);
    await _addRouteSource();
    if (_providerLocation != null) await _updateProviderMarker();
    if (_route != null) await _drawRoute(_route!);
    _fitBounds();
  }

  Future<void> _addRouteSource() async {
    if (_mapController == null) return;
    await _mapController!.addSource(
      _routeSourceId,
      GeojsonSourceProperties(data: '{"type":"FeatureCollection","features":[]}'),
    );
    await _mapController!.addLineLayer(
      _routeSourceId,
      _routeLayerId,
      LineLayerProperties(
        lineColor: '#0052CC',
        lineWidth: 4.0,
        lineOpacity: 0.85,
        lineCap: 'round',
        lineJoin: 'round',
      ),
    );
  }

  Future<void> _drawRoute(RouteResult route) async {
    if (_mapController == null) return;
    final coords = route.polylinePoints
        .map((p) => [p.longitude, p.latitude])
        .toList();
    final geojson =
        '{"type":"FeatureCollection","features":[{"type":"Feature","geometry":{"type":"LineString","coordinates":${coords.toString().replaceAll('(', '[').replaceAll(')', ']')}}}]}';
    try {
      await _mapController!.setGeoJsonSource(_routeSourceId, jsonDecode(geojson) as Map<String, dynamic>);
    } catch (_) {}
  }

  Future<void> _updateProviderMarker() async {
    if (_mapController == null || _providerLocation == null) return;
    final pos = LatLng(_providerLocation!.latitude, _providerLocation!.longitude);
    if (_providerMarker != null) {
      await _mapController!
          .updateSymbol(_providerMarker!, SymbolOptions(geometry: pos));
    } else {
      _providerMarker = await _mapController!.addSymbol(SymbolOptions(
        geometry: pos,
        iconImage: 'maplibre-marker',
        iconSize: 1.4,
        iconColor: '#C62828',
        textField: widget.providerName.split(' ').first,
        textOffset: const Offset(0, 1.8),
        textSize: 11,
        textColor: '#C62828',
      ));
    }
  }

  void _fitBounds() {
    if (_mapController == null) return;
    if (_userLatLng == null && _providerLocation == null) return;
    final locs = <LatLng>[];
    if (_userLatLng != null) locs.add(_userLatLng!);
    if (_providerLocation != null) {
      locs.add(
          LatLng(_providerLocation!.latitude, _providerLocation!.longitude));
    }
    if (locs.length < 2) {
      _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(locs.first, 15));
      return;
    }
    final minLat =
        locs.map((l) => l.latitude).reduce((a, b) => a < b ? a : b);
    final maxLat =
        locs.map((l) => l.latitude).reduce((a, b) => a > b ? a : b);
    final minLng =
        locs.map((l) => l.longitude).reduce((a, b) => a < b ? a : b);
    final maxLng =
        locs.map((l) => l.longitude).reduce((a, b) => a > b ? a : b);
    _mapController!.animateCamera(CameraUpdate.newLatLngBounds(
        LatLngBounds(
            southwest: LatLng(minLat - 0.005, minLng - 0.005),
            northeast: LatLng(maxLat + 0.005, maxLng + 0.005)),
        left: 40,
        top: 40,
        right: 40,
        bottom: 260));
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final etaMins = _route?.durationMinutes ?? 0;
    final distKm = _route != null
        ? _route!.distanceKm.toStringAsFixed(1)
        : '—';
        
    final isStale = _providerLocation != null && 
        DateTime.now().difference(_providerLocation!.timestamp).inSeconds > kRouteMaxAgeSeconds;
    final statusColor = isStale ? Colors.orange : const Color(0xFF0052CC);
    final statusText = isStale ? 'Location Stale' : 'En Route';

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Live Tracking',
          style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold),
        ),
      ),
      body: Stack(
        children: [
          // ── Map ───────────────────────────────────────────────────────────
          Positioned.fill(
            child: MapLibreMap(
              styleString: kMapStyleUrl,
              initialCameraPosition: CameraPosition(
                target: _userLatLng ??
                    LatLng(kDefaultCity.latitude, kDefaultCity.longitude),
                zoom: 14.0,
              ),
              onMapCreated: _onMapCreated,
              onStyleLoadedCallback: _onStyleLoaded,
              myLocationEnabled: true,
              compassEnabled: false,
            ),
          ),

          // ── Attribution ───────────────────────────────────────────────────
          Positioned(
            bottom: 240,
            right: 4,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              color: Colors.white.withValues(alpha: 0.8),
              child: Text(kMapAttribution,
                  style: const TextStyle(fontSize: 9)),
            ),
          ),

          // ── Bottom Panel ──────────────────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ETA Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border(
                            top: BorderSide(
                                color: statusColor, width: 4)),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 12,
                              offset: const Offset(0, 4)),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment:
                                    CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    etaMins > 0
                                        ? '$etaMins'
                                        : '—',
                                    style: GoogleFonts.poppins(
                                        fontSize: 32,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF1B1C1C)),
                                  ),
                                  const SizedBox(width: 4),
                                  if (etaMins > 0)
                                    Text(
                                      'mins',
                                      style: GoogleFonts.poppins(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600,
                                          color:
                                              const Color(0xFF737685)),
                                    ),
                                ],
                              ),
                              Text(
                                'Estimated Arrival · $distKm km',
                                style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: const Color(0xFF434654)),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!isStale)
                                  ScaleTransition(
                                    scale: _pulseAnimation,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: statusColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                if (!isStale) const SizedBox(width: 6),
                                Text(
                                  statusText,
                                  style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: statusColor),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Provider card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 12,
                              offset: const Offset(0, 4)),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE3F2FD),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.store,
                                color: Color(0xFF0052CC), size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(widget.providerName,
                                    style: GoogleFonts.poppins(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color:
                                            const Color(0xFF1B1C1C))),
                                Text(widget.serviceName,
                                    style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        color:
                                            const Color(0xFF434654))),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        ChatInterfaceScreen(
                                      providerName: widget.providerName,
                                    ),
                                  ),
                                ),
                                icon: const Icon(Icons.chat_outlined,
                                    color: Color(0xFF0052CC)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
