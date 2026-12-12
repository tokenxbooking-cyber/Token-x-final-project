// lib/screens/provider_map_screen.dart
//
// FLOW A — Provider Discovery Map.
// Shows TokenX-registered providers as interactive markers on a MapLibre map.
// Supports search, filters, clustering, and provider bottom sheet.

import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../globals.dart';
import '../models/provider_model.dart';
import '../services/insforge_repository.dart';
import '../services/geocoding_service.dart';
import '../services/location_service.dart';
import '../services/map_config.dart';
import '../models/location_search_result.dart';
import '../widgets/location_guard_dialog.dart';
import '../widgets/map/provider_bottom_sheet.dart';
import 'service_selection_screen.dart';
import '../data/services_data.dart';

class ProviderMapScreen extends StatefulWidget {
  /// Pre-filter by category (e.g. 'Hospital'). Null = show all.
  final String? initialFilter;

  const ProviderMapScreen({super.key, this.initialFilter});

  @override
  State<ProviderMapScreen> createState() => _ProviderMapScreenState();
}

class _ProviderMapScreenState extends State<ProviderMapScreen> {
  // ── Map ──────────────────────────────────────────────────────────────────
  MapLibreMapController? _mapController;
  bool _styleLoaded = false;
  bool _hasMapRendered = false;

  // ── Location ─────────────────────────────────────────────────────────────
  final _locationSvc = GeolocatorLocationService.instance;
  LatLng? _userLocation;
  bool _locationLoading = false;

  // ── Providers ────────────────────────────────────────────────────────────
  List<ProviderModel> _providers = [];
  List<ProviderModel> _filtered = [];
  bool _providersLoaded = false;

  // ── Filters ──────────────────────────────────────────────────────────────
  String _activeFilter = 'All';
  final _filters = ['All', 'Hospital', 'Clinic', 'Salon', 'Diagnostics', 'Open Now', 'Tokens Available'];

  // ── Search ───────────────────────────────────────────────────────────────
  final _geocoder = NominatimGeocodingService.instance;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  Timer? _searchDebounce;
  List<ProviderModel> _providerSuggestions = [];
  List<LocationSearchResult> _searchSuggestions = [];
  bool _searchLoading = false;

  // ── User location & Provider map annotation tracking ─────────────────────
  Circle? _userLocationHalo;
  Circle? _userLocationDot;
  Symbol? _userLocationSymbol;
  List<Circle> _providerHaloCircles = [];
  List<Circle> _providerMarkerCircles = [];
  List<Symbol> _providerNameSymbols = [];
  int _markerSyncSeq = 0;

  // ── Empty State & Legend ─────────────────────────────────────────────────
  bool _showEmptyBanner = false;
  bool _slideOutEmptyBanner = false;
  Timer? _emptyBannerTimer;
  bool _showColorLegend = false;

  // ── Network Quality & Auto-Reload Watchdog ───────────────────────────────
  bool _isSlowNetwork = false;
  Timer? _slowNetworkTimer;
  Timer? _postStyleCheckTimer;
  final MapAutoReloadTracker _reloadTracker = MapAutoReloadTracker(maxAttempts: 2);
  Key _mapKey = UniqueKey();

  // ── Map Style & Hybrid Switcher ──────────────────────────────────────────
  String _activeMapStyle = kMapStyleUrl;
  late final List<Map<String, String>> _mapStyles = [
    {
      'id': 'liberty',
      'name': 'OpenFreeMap Liberty',
      'icon': '🌍',
      'url': kOpenFreeMapStyleUrl,
      'description': 'Crisp vector roads & 3D buildings'
    },
    {
      'id': 'bright',
      'name': 'OpenFreeMap Bright',
      'icon': '☀️',
      'url': 'https://tiles.openfreemap.org/styles/bright',
      'description': 'High-contrast bright street view'
    },
    if (kMapboxAccessToken.isNotEmpty)
      {
        'id': 'mapbox_streets',
        'name': 'Mapbox Streets',
        'icon': '🗺️',
        'url': kMapboxStreetsStyleUrl,
        'description': 'High-speed Mapbox vector streets'
      },
    {
      'id': 'positron',
      'name': 'OpenFreeMap Positron',
      'icon': '🏙️',
      'url': 'https://tiles.openfreemap.org/styles/positron',
      'description': 'Clean light minimal aesthetic'
    },
  ];

  // ── Active Navigation Route ──────────────────────────────────────────────
  Line? _activeRouteLine;
  List<LatLng> _currentRoutePoints = [];
  String? _routeDistanceText;
  String? _routeDurationText;
  String? _routedProviderName;

  // ── User location source/layer IDs ───────────────────────────────────────
  static const _userSourceId = 'tokenx-user-location';
  static const _userPulseLayerId = 'tokenx-user-pulse';
  static const _userDotLayerId = 'tokenx-user-dot';

  @override
  void initState() {
    super.initState();
    if (widget.initialFilter != null) {
      _activeFilter = widget.initialFilter!;
    }
    _searchFocusNode.addListener(_onSearchFocusChanged);
    _startSlowNetworkWatchdog();
    _initLocation();
    _loadProviders();
  }

  void _onSearchFocusChanged() {
    if (!mounted) return;
    if (_searchFocusNode.hasFocus) {
      if (_searchController.text.trim().isEmpty) {
        setState(() {
          _providerSuggestions = _providers.take(5).toList();
          _searchSuggestions = [];
        });
      }
    }
  }

  @override
  void dispose() {
    _slowNetworkTimer?.cancel();
    _postStyleCheckTimer?.cancel();
    _emptyBannerTimer?.cancel();
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  LatLng get _cameraTarget =>
      _userLocation ?? LatLng(kDefaultCity.latitude, kDefaultCity.longitude);

  double get _cameraZoom =>
      _userLocation != null ? 15.0 : kDefaultCity.defaultZoom;

  void _clearAnnotationRefs() {
    _userLocationHalo = null;
    _userLocationDot = null;
    _userLocationSymbol = null;
    _activeRouteLine = null;
    _providerHaloCircles = [];
    _providerMarkerCircles = [];
    _providerNameSymbols = [];
  }

  List<String> get _styleUrls =>
      _mapStyles.map((s) => s['url']!).toList(growable: false);

  void _startSlowNetworkWatchdog() {
    _slowNetworkTimer?.cancel();
    _slowNetworkTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted || _styleLoaded) return;
      setState(() => _isSlowNetwork = true);
      if (_reloadTracker.canAutoReload) {
        _triggerAutoReload(switchStyle: _reloadTracker.attempts > 0);
      }
    });
  }

  void _startPostStyleRenderWatchdog() {
    _postStyleCheckTimer?.cancel();
    _postStyleCheckTimer = Timer(const Duration(milliseconds: 1500), () async {
      if (!mounted || _hasMapRendered) return;
      await _syncCameraToCurrentTarget(nudge: true);
      if (_userLocation != null) {
        await _updateUserLocationMarker();
      }
      if (_providersLoaded) {
        await _syncProviderMarkers();
      }
      if (!mounted || _hasMapRendered) return;
      _postStyleCheckTimer = Timer(const Duration(seconds: 3), () {
        if (!mounted || _hasMapRendered) return;
        if (_reloadTracker.canAutoReload) {
          _triggerAutoReload(switchStyle: true);
        } else {
          setState(() => _isSlowNetwork = true);
        }
      });
    });
  }

  Future<void> _syncCameraToCurrentTarget({bool nudge = false}) async {
    final controller = _mapController;
    if (controller == null || !mounted) return;
    final target = _cameraTarget;
    final zoom = _cameraZoom;
    try {
      if (nudge) {
        // Replicate a quick micro-recenter so MapLibre GL wakes up tile rendering.
        await controller.moveCamera(
          CameraUpdate.newLatLngZoom(target, zoom + 0.01),
        );
      }
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(target, zoom),
      );
    } catch (e) {
      debugPrint('Map camera sync error: $e');
    }
  }

  void _triggerAutoReload({bool switchStyle = false}) {
    final nextStyle = _reloadTracker.consumeNextStyle(
      _styleUrls,
      currentStyleUrl: _activeMapStyle,
      switchStyle: switchStyle,
    );
    if (nextStyle == null || !mounted) return;
    _remountMap(styleUrl: nextStyle, showSlowBanner: true);
  }

  void _retryMapLoading() {
    _reloadTracker.reset();
    _remountMap(styleUrl: _activeMapStyle, showSlowBanner: false);
  }

  void _remountMap({
    required String styleUrl,
    required bool showSlowBanner,
  }) {
    _slowNetworkTimer?.cancel();
    _postStyleCheckTimer?.cancel();
    setState(() {
      _activeMapStyle = styleUrl;
      _isSlowNetwork = showSlowBanner;
      _styleLoaded = false;
      _hasMapRendered = false;
      _clearAnnotationRefs();
      _mapKey = UniqueKey();
    });
    _startSlowNetworkWatchdog();
  }

  // ── Location ─────────────────────────────────────────────────────────────
  Future<void> _initLocation() async {
    if (!mounted) return;
    final state = await LocationGuard.ensureLocationReady(
      context,
      reason:
          'Turn on your device GPS location so TokenX can show your location mark on the map and calculate distance to nearby verified providers.',
    );
    if (!mounted || state != LocationPermissionState.granted) return;

    final loc = await _locationSvc.getCurrentLocation();
    if (mounted && loc != null) {
      setState(() => _userLocation = loc);
      if (_styleLoaded && _mapController != null) {
        await _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(loc, 15.0),
        );
        await _updateUserLocationMarker();
      }
    }
  }

  Future<void> _recenterOnUser() async {
    if (!mounted) return;
    final state = await LocationGuard.ensureLocationReady(
      context,
      reason:
          'Turn on your device GPS location to recenter the map on your current position.',
    );
    if (!mounted || state != LocationPermissionState.granted) return;

    setState(() => _locationLoading = true);
    final loc = await _locationSvc.getCurrentLocation();
    if (!mounted) return;
    setState(() => _locationLoading = false);
    if (loc != null) {
      setState(() => _userLocation = loc);
      _mapController?.animateCamera(
          CameraUpdate.newLatLngZoom(loc, 15.5));
      if (_styleLoaded) {
        await _updateUserLocationMarker();
      }
    }
  }

  Future<void> _updateUserLocationMarker() async {
    if (_mapController == null || !_styleLoaded || _userLocation == null) return;

    // 1. Cross-platform MapLibre circle + label annotations (Guaranteed on Web & Android)
    try {
      if (_userLocationHalo == null) {
        _userLocationHalo = await _mapController!.addCircle(
          CircleOptions(
            geometry: _userLocation,
            circleColor: kCurrentLocationMarkerHex,
            circleRadius: 18.0,
            circleOpacity: 0.22,
            circleStrokeWidth: 1.5,
            circleStrokeColor: kCurrentLocationMarkerHex,
            circleStrokeOpacity: 0.45,
          ),
        );
      } else {
        await _mapController!.updateCircle(
          _userLocationHalo!,
          CircleOptions(geometry: _userLocation),
        );
      }

      if (_userLocationDot == null) {
        _userLocationDot = await _mapController!.addCircle(
          CircleOptions(
            geometry: _userLocation,
            circleColor: kCurrentLocationMarkerHex,
            circleRadius: 8.5,
            circleOpacity: 1.0,
            circleStrokeWidth: 3.0,
            circleStrokeColor: '#FFFFFF',
          ),
        );
      } else {
        await _mapController!.updateCircle(
          _userLocationDot!,
          CircleOptions(geometry: _userLocation),
        );
      }

      if (_userLocationSymbol == null) {
        _userLocationSymbol = await _mapController!.addSymbol(
          SymbolOptions(
            geometry: _userLocation,
            textField: 'You',
            fontNames: const ['Noto Sans Bold'],
            textSize: 11.5,
            textColor: kCurrentLocationMarkerHex,
            textHaloColor: '#FFFFFF',
            textHaloWidth: 2.0,
            textOffset: const Offset(0, 1.45),
            textAnchor: 'top',
          ),
        );
      } else {
        await _mapController!.updateSymbol(
          _userLocationSymbol!,
          SymbolOptions(geometry: _userLocation),
        );
      }
    } catch (e) {
      debugPrint('Could not update user location annotation: $e');
    }

    // 2. Hardware-accelerated GeoJSON layer backup
    final userGeoJson = {
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [_userLocation!.longitude, _userLocation!.latitude],
          },
          'properties': {'title': 'My Location'},
        }
      ],
    };

    try {
      await _mapController!.setGeoJsonSource(_userSourceId, userGeoJson);
    } catch (_) {
      try {
        await _mapController!.addSource(
          _userSourceId,
          GeojsonSourceProperties(data: userGeoJson),
        );
        await _mapController!.addCircleLayer(
          _userSourceId,
          _userPulseLayerId,
          CircleLayerProperties(
            circleColor: kCurrentLocationMarkerHex,
            circleRadius: 18,
            circleOpacity: 0.22,
            circleStrokeWidth: 1.5,
            circleStrokeColor: kCurrentLocationMarkerHex,
            circleStrokeOpacity: 0.45,
          ),
        );
        await _mapController!.addCircleLayer(
          _userSourceId,
          _userDotLayerId,
          CircleLayerProperties(
            circleColor: kCurrentLocationMarkerHex,
            circleRadius: 8.5,
            circleOpacity: 1.0,
            circleStrokeWidth: 2.5,
            circleStrokeColor: '#FFFFFF',
          ),
        );
      } catch (e) {
        debugPrint('Could not add user location layer: $e');
      }
    }
  }

  // ── Load Providers ────────────────────────────────────────────────────────
  Future<void> _loadProviders() async {
    try {
      final data = await ProviderRepository().getAll();
      final List<ProviderModel> providers =
          data.map(ProviderModel.fromJson).toList();

      if (!mounted) return;
      // Publish registered providers immediately so markers & search appear without waiting for geocoding
      setState(() {
        _providers = providers;
        _providersLoaded = true;
      });
      _applyFilter();
      _refreshAutocompleteForCurrentText();

      // Background-resolve any provider missing lat/lng coordinates
      bool anyResolved = false;
      for (int i = 0; i < providers.length; i++) {
        final p = providers[i];
        if (p.latitude == null || p.longitude == null) {
          final resolved = await _resolveProviderCoords(p);
          if (resolved != null && mounted) {
            providers[i] = resolved;
            anyResolved = true;
            try {
              ProviderRepository().updateProvider(p.id, {
                'latitude': resolved.latitude,
                'longitude': resolved.longitude,
              });
            } catch (_) {}
          }
        }
      }

      if (anyResolved && mounted) {
        setState(() {
          _providers = List<ProviderModel>.from(providers);
        });
        _applyFilter();
        _refreshAutocompleteForCurrentText();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _providers = [];
          _providersLoaded = true;
        });
        _applyFilter();
      }
    }
  }

  Future<ProviderModel?> _resolveProviderCoords(ProviderModel p) async {
    try {
      // 1. Full address + city
      final query = [p.address, p.city].where((s) => s.trim().isNotEmpty).join(', ');
      if (query.isNotEmpty) {
        final results = await _geocoder.search(query);
        if (results.isNotEmpty) {
          return p.copyWith(
            latitude: results.first.latitude,
            longitude: results.first.longitude,
          );
        }
      }

      // 2. City search
      if (p.city.isNotEmpty) {
        final cityResults = await _geocoder.search(p.city);
        if (cityResults.isNotEmpty) {
          final hash = p.id.hashCode.abs();
          final offsetLat = ((hash % 100) - 50) * 0.00018;
          final offsetLng = (((hash ~/ 100) % 100) - 50) * 0.00018;
          return p.copyWith(
            latitude: cityResults.first.latitude + offsetLat,
            longitude: cityResults.first.longitude + offsetLng,
          );
        }
      }

      // 3. User location or active default
      final baseLat = _userLocation?.latitude ?? activeSearchLat;
      final baseLng = _userLocation?.longitude ?? activeSearchLng;
      final hash = p.id.hashCode.abs();
      final offsetLat = ((hash % 100) - 50) * 0.00018;
      final offsetLng = (((hash ~/ 100) % 100) - 50) * 0.00018;
      return p.copyWith(
        latitude: baseLat + offsetLat,
        longitude: baseLng + offsetLng,
      );
    } catch (_) {
      return null;
    }
  }

  void _triggerEmptyBannerAutoDismiss() {
    _emptyBannerTimer?.cancel();
    if (_providersLoaded && _filtered.isEmpty) {
      _showEmptyBanner = true;
      _slideOutEmptyBanner = false;
      _emptyBannerTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) {
          setState(() {
            _slideOutEmptyBanner = true;
          });
          Future.delayed(const Duration(milliseconds: 400), () {
            if (mounted && _slideOutEmptyBanner) {
              setState(() {
                _showEmptyBanner = false;
              });
            }
          });
        }
      });
    } else {
      _showEmptyBanner = false;
      _slideOutEmptyBanner = false;
    }
  }

  void _applyFilter() {
    setState(() {
      _filtered = _providers
          .where((p) => providerMatchesMapFilter(p, _activeFilter))
          .toList();
      _triggerEmptyBannerAutoDismiss();
    });

    if (_styleLoaded && _providersLoaded) {
      _syncProviderMarkers();
    }
  }

  // ── Map callbacks ─────────────────────────────────────────────────────────
  void _onMapCreated(MapLibreMapController controller) {
    _mapController = controller;
    controller.onCircleTapped.add(_onCircleTapped);
    controller.onSymbolTapped.add(_onSymbolTapped);
  }

  Future<void> _onStyleLoaded() async {
    _slowNetworkTimer?.cancel();
    _postStyleCheckTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _styleLoaded = true;
      _hasMapRendered = false;
      _isSlowNetwork = false;
    });
    _clearAnnotationRefs();

    // Always force a camera sync once style loads so tiles & user focus render
    // immediately without waiting for the user to press Recenter.
    await _syncCameraToCurrentTarget(nudge: true);

    if (_userLocation != null) {
      await _updateUserLocationMarker();
    }
    if (_providersLoaded) {
      await _syncProviderMarkers();
    }
    if (_currentRoutePoints.isNotEmpty) {
      await _drawRouteLine();
    }
    _startPostStyleRenderWatchdog();
  }

  void _onMapRenderedIdle() {
    _slowNetworkTimer?.cancel();
    _postStyleCheckTimer?.cancel();
    _reloadTracker.reset();
    if (!mounted) return;
    if (!_hasMapRendered || _isSlowNetwork) {
      setState(() {
        _hasMapRendered = true;
        _isSlowNetwork = false;
      });
    }
  }

  /// Synchronizes category-colored markers and name labels for all visible
  /// registered providers onto the MapLibre map without GeoJSON race conditions.
  Future<void> _syncProviderMarkers() async {
    final controller = _mapController;
    if (controller == null || !_styleLoaded || !_providersLoaded || !mounted) {
      return;
    }
    final seq = ++_markerSyncSeq;

    // Remove previous provider markers & labels (preserving user's GPS location annotations)
    if (_providerHaloCircles.isNotEmpty) {
      final oldHalos = List<Circle>.from(_providerHaloCircles);
      _providerHaloCircles = [];
      try {
        await controller.removeCircles(oldHalos);
      } catch (_) {}
    }
    if (_providerMarkerCircles.isNotEmpty) {
      final oldDots = List<Circle>.from(_providerMarkerCircles);
      _providerMarkerCircles = [];
      try {
        await controller.removeCircles(oldDots);
      } catch (_) {}
    }
    if (_providerNameSymbols.isNotEmpty) {
      final oldLabels = List<Symbol>.from(_providerNameSymbols);
      _providerNameSymbols = [];
      try {
        await controller.removeSymbols(oldLabels);
      } catch (_) {}
    }

    if (seq != _markerSyncSeq || !mounted || _mapController != controller) return;

    final visible = _filtered
        .where((p) => p.latitude != null && p.longitude != null)
        .toList();
    if (visible.isEmpty) return;

    final haloOptions = <CircleOptions>[];
    final haloData = <Map<String, dynamic>>[];
    final dotOptions = <CircleOptions>[];
    final dotData = <Map<String, dynamic>>[];
    final symbolOptions = <SymbolOptions>[];
    final symbolData = <Map<String, dynamic>>[];

    for (final p in visible) {
      final catStyle = categoryStyleFor(p.category);
      final pos = LatLng(p.latitude!, p.longitude!);
      final payload = {'provider_id': p.id};

      haloOptions.add(
        CircleOptions(
          geometry: pos,
          circleColor: catStyle.hexColor,
          circleRadius: 18.0,
          circleOpacity: 0.24,
          circleStrokeWidth: 1.5,
          circleStrokeColor: catStyle.hexColor,
          circleStrokeOpacity: 0.55,
        ),
      );
      haloData.add(payload);

      dotOptions.add(
        CircleOptions(
          geometry: pos,
          circleColor: catStyle.hexColor,
          circleRadius: 10.5,
          circleOpacity: 1.0,
          circleStrokeWidth: 2.5,
          circleStrokeColor: '#FFFFFF',
        ),
      );
      dotData.add(payload);

      symbolOptions.add(
        SymbolOptions(
          geometry: pos,
          textField: p.businessName,
          fontNames: const ['Noto Sans Bold'],
          textSize: 12.0,
          textColor: '#111827',
          textHaloColor: '#FFFFFF',
          textHaloWidth: 2.0,
          textOffset: const Offset(0, 1.55),
          textAnchor: 'top',
          textMaxWidth: 12.0,
        ),
      );
      symbolData.add(payload);
    }

    try {
      final halos = await controller.addCircles(haloOptions, haloData);
      final markers = await controller.addCircles(dotOptions, dotData);
      final symbols = await controller.addSymbols(symbolOptions, symbolData);

      if (seq != _markerSyncSeq || !mounted) {
        try {
          await controller.removeCircles([...halos, ...markers]);
          await controller.removeSymbols(symbols);
        } catch (_) {}
        return;
      }

      _providerHaloCircles = halos;
      _providerMarkerCircles = markers;
      _providerNameSymbols = symbols;

      if (_userLocation != null) {
        await _updateUserLocationMarker();
      }
    } catch (e) {
      debugPrint('Error syncing provider markers: $e');
    }
  }

  void _onCircleTapped(Circle circle) {
    final pid = circle.data?['provider_id']?.toString();
    if (pid != null && pid.isNotEmpty) {
      _openProviderById(pid);
    }
  }

  void _onSymbolTapped(Symbol symbol) {
    final pid = symbol.data?['provider_id']?.toString();
    if (pid != null && pid.isNotEmpty) {
      _openProviderById(pid);
    }
  }

  void _openProviderById(String providerId) {
    for (final p in _providers) {
      if (p.id == providerId) {
        _showProviderBottomSheet(p);
        return;
      }
    }
  }

  void _showProviderBottomSheet(ProviderModel provider) {
    ProviderBottomSheet.show(
      context,
      provider,
      userLocation: _userLocation,
      onGetToken: () => _navigateToBooking(provider),
      onDirections: () => _showDirections(provider),
    );
  }

  void _navigateToBooking(ProviderModel provider) {
    final serviceItem = ServiceItemModel(
      id: provider.id,
      title: provider.category,
      providerName: provider.businessName,
      categoryId: provider.category,
      startingPrice: provider.hourlyRate ?? 250.0,
      price: provider.hourlyRate ?? 250.0,
      rating: provider.rating,
      isFoodService: false,
      icon: Icons.store,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ServiceSelectionScreen(
                provider: provider,
                selectedService: serviceItem,
              )),
    );
  }

  Future<void> _showDirections(ProviderModel provider) async {
    if (provider.latitude == null || provider.longitude == null) return;

    if (_userLocation == null) {
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(
          LatLng(provider.latitude!, provider.longitude!), 16));
      return;
    }

    try {
      final fromLng = _userLocation!.longitude;
      final fromLat = _userLocation!.latitude;
      final toLng = provider.longitude!;
      final toLat = provider.latitude!;

      List<LatLng> points = [];
      String distanceStr = '';
      String durationStr = '';

      // 1. Try Mapbox Directions API
      if (kMapboxAccessToken.isNotEmpty) {
        try {
          final uri = Uri.parse(
            'https://api.mapbox.com/directions/v5/mapbox/driving/$fromLng,$fromLat;$toLng,$toLat'
            '?geometries=geojson&overview=full&access_token=$kMapboxAccessToken',
          );
          final resp = await http.get(uri).timeout(const Duration(seconds: 5));
          if (resp.statusCode == 200) {
            final json = jsonDecode(resp.body) as Map<String, dynamic>;
            final routes = (json['routes'] as List<dynamic>?) ?? [];
            if (routes.isNotEmpty) {
              final r = routes.first as Map<String, dynamic>;
              final distM = (r['distance'] as num?)?.toDouble() ?? 0.0;
              final durS = (r['duration'] as num?)?.toDouble() ?? 0.0;
              distanceStr = '${(distM / 1000).toStringAsFixed(1)} km';
              final mins = (durS / 60).round();
              durationStr = '$mins min${mins == 1 ? '' : 's'}';

              final geom = r['geometry'] as Map<String, dynamic>? ?? {};
              final coords = (geom['coordinates'] as List<dynamic>?) ?? [];
              for (final c in coords) {
                if (c is List && c.length >= 2) {
                  points.add(LatLng(
                    double.parse(c[1].toString()),
                    double.parse(c[0].toString()),
                  ));
                }
              }
            }
          }
        } catch (_) {}
      }

      // 2. Fallback: OpenStreetMap OSRM Routing
      if (points.isEmpty) {
        try {
          final uri = Uri.parse(
            '$kRoutingBaseUrl/route/v1/driving/$fromLng,$fromLat;$toLng,$toLat'
            '?overview=full&geometries=geojson',
          );
          final resp = await http.get(uri).timeout(const Duration(seconds: 5));
          if (resp.statusCode == 200) {
            final json = jsonDecode(resp.body) as Map<String, dynamic>;
            final routes = (json['routes'] as List<dynamic>?) ?? [];
            if (routes.isNotEmpty) {
              final r = routes.first as Map<String, dynamic>;
              final distM = (r['distance'] as num?)?.toDouble() ?? 0.0;
              final durS = (r['duration'] as num?)?.toDouble() ?? 0.0;
              distanceStr = '${(distM / 1000).toStringAsFixed(1)} km';
              final mins = (durS / 60).round();
              durationStr = '$mins min${mins == 1 ? '' : 's'}';

              final geom = r['geometry'] as Map<String, dynamic>? ?? {};
              final coords = (geom['coordinates'] as List<dynamic>?) ?? [];
              for (final c in coords) {
                if (c is List && c.length >= 2) {
                  points.add(LatLng(
                    double.parse(c[1].toString()),
                    double.parse(c[0].toString()),
                  ));
                }
              }
            }
          }
        } catch (_) {}
      }

      // 3. Fallback direct line if offline
      if (points.isEmpty) {
        points = [_userLocation!, LatLng(toLat, toLng)];
        final d = Geolocator.distanceBetween(fromLat, fromLng, toLat, toLng);
        distanceStr = '${(d / 1000).toStringAsFixed(1)} km';
        durationStr = '${((d / 1000) / 25 * 60).round()} mins';
      }

      setState(() {
        _currentRoutePoints = points;
        _routeDistanceText = distanceStr;
        _routeDurationText = durationStr;
        _routedProviderName = provider.businessName;
      });

      await _drawRouteLine();

      final minLat = fromLat < toLat ? fromLat : toLat;
      final maxLat = fromLat > toLat ? fromLat : toLat;
      final minLng = fromLng < toLng ? fromLng : toLng;
      final maxLng = fromLng > toLng ? fromLng : toLng;

      _mapController?.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(minLat, minLng),
            northeast: LatLng(maxLat, maxLng),
          ),
          left: 50,
          right: 50,
          top: 140,
          bottom: 160,
        ),
      );
    } catch (e) {
      debugPrint('Directions error: $e');
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(
          LatLng(provider.latitude!, provider.longitude!), 16));
    }
  }

  Future<void> _drawRouteLine() async {
    if (_mapController == null || _currentRoutePoints.isEmpty) return;
    try {
      if (_activeRouteLine != null) {
        await _mapController!.removeLine(_activeRouteLine!);
        _activeRouteLine = null;
      }
      _activeRouteLine = await _mapController!.addLine(
        LineOptions(
          geometry: _currentRoutePoints,
          lineColor: '#0052CC',
          lineWidth: 5.5,
          lineOpacity: 0.9,
          lineJoin: 'round',
        ),
      );
    } catch (e) {
      debugPrint('Draw route error: $e');
    }
  }

  void _clearRoute() {
    if (_activeRouteLine != null) {
      _mapController?.removeLine(_activeRouteLine!);
      _activeRouteLine = null;
    }
    setState(() {
      _currentRoutePoints = [];
      _routeDistanceText = null;
      _routeDurationText = null;
      _routedProviderName = null;
    });
  }

  void _showMapStyleSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.layers_rounded, color: Color(0xFF0052CC), size: 22),
                const SizedBox(width: 8),
                Text(
                  'Map Style & Layers',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1B1C1C),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Mapbox + OSM Hybrid',
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0052CC),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _mapStyles.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final s = _mapStyles[i];
                final isSelected = s['url'] == _activeMapStyle;
                return InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    _switchMapStyle(s['url']!);
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF0052CC).withValues(alpha: 0.08) : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF0052CC) : Colors.grey.shade200,
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(s['icon']!, style: const TextStyle(fontSize: 22)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s['name']!,
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected ? const Color(0xFF0052CC) : const Color(0xFF1B1C1C),
                                ),
                              ),
                              Text(
                                s['description']!,
                                style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685)),
                              ),
          
                  ],
                          ),
                        ),
                        if (isSelected)
                          const Icon(Icons.check_circle_rounded, color: Color(0xFF0052CC), size: 20),
    
                  ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _switchMapStyle(String newStyleUrl) {
    if (newStyleUrl == _activeMapStyle) return;
    _reloadTracker.reset();
    _remountMap(styleUrl: newStyleUrl, showSlowBanner: false);
  }

  // ── Search ────────────────────────────────────────────────────────────────
  void _dismissSearchOverlay() {
    if (_providerSuggestions.isNotEmpty ||
        _searchSuggestions.isNotEmpty ||
        _searchFocusNode.hasFocus) {
      setState(() {
        _providerSuggestions = [];
        _searchSuggestions = [];
      });
      _searchFocusNode.unfocus();
    }
  }

  void _refreshAutocompleteForCurrentText() {
    if (!mounted) return;
    final trimmed = _searchController.text.trim();
    if (trimmed.isNotEmpty) {
      setState(() {
        _providerSuggestions =
            searchRegisteredProviders(_providers, trimmed).take(6).toList();
      });
    } else if (_searchFocusNode.hasFocus) {
      setState(() {
        _providerSuggestions = _providers.take(5).toList();
      });
    }
  }

  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    final trimmed = query.trim();

    if (trimmed.isEmpty) {
      setState(() {
        _providerSuggestions =
            _searchFocusNode.hasFocus ? _providers.take(5).toList() : [];
        _searchSuggestions = [];
        _searchLoading = false;
      });
      return;
    }

    // Suggest matching registered TokenX providers immediately from character 1
    final directMatches =
        searchRegisteredProviders(_providers, trimmed).take(6).toList();
    setState(() {
      _providerSuggestions = directMatches;
      if (trimmed.length < 3) {
        _searchSuggestions = [];
        _searchLoading = false;
      }
    });

    if (trimmed.length < 3) return;

    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      setState(() => _searchLoading = true);

      // Append address/area geocoding results cleanly beneath registered providers
      final results = await _geocoder.search(
        trimmed,
        proximityLat: _userLocation?.latitude,
        proximityLng: _userLocation?.longitude,
      );
      if (mounted) {
        setState(() {
          _providerSuggestions =
              searchRegisteredProviders(_providers, trimmed).take(6).toList();
          _searchSuggestions = results;
          _searchLoading = false;
        });
      }
    });
  }

  Future<void> _selectRegisteredProvider(ProviderModel p) async {
    _searchController.text = p.businessName;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: p.businessName.length),
    );
    final needsFilterReset = !providerMatchesMapFilter(p, _activeFilter);
    setState(() {
      _providerSuggestions = [];
      _searchSuggestions = [];
      if (needsFilterReset) {
        _activeFilter = 'All';
      }
    });
    _searchFocusNode.unfocus();

    var target = p;
    if (target.latitude == null || target.longitude == null) {
      final resolved = await _resolveProviderCoords(target);
      if (resolved != null && mounted) {
        target = resolved;
        final idx = _providers.indexWhere((x) => x.id == target.id);
        if (idx >= 0) _providers[idx] = target;
      }
    }

    if (mounted) {
      _applyFilter();
    }

    if (target.latitude != null && target.longitude != null) {
      await _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(target.latitude!, target.longitude!),
          16.0,
        ),
      );
    }
    if (mounted) {
      _showProviderBottomSheet(target);
    }
  }

  void _selectSearchResult(LocationSearchResult r) {
    _searchController.text = r.shortName;
    setState(() {
      _providerSuggestions = [];
      _searchSuggestions = [];
    });
    _mapController?.animateCamera(CameraUpdate.newLatLngZoom(
        LatLng(r.latitude, r.longitude), 15));
    _searchFocusNode.unfocus();
  }

  String? _formatDistanceFromUser(ProviderModel p) {
    if (_userLocation == null || p.latitude == null || p.longitude == null) {
      return null;
    }
    final km = haversineKm(
      _userLocation!,
      LatLng(p.latitude!, p.longitude!),
    );
    return formatDistance(km);
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      body: Stack(
        children: [
          // ── Map ───────────────────────────────────────────────────────────
          Positioned.fill(
            child: MapLibreMap(
              key: _mapKey,
              styleString: _activeMapStyle,
              initialCameraPosition: CameraPosition(
                target: _userLocation ??
                    LatLng(kDefaultCity.latitude, kDefaultCity.longitude),
                zoom: _userLocation != null ? 15.0 : kDefaultCity.defaultZoom,
              ),
              onMapCreated: _onMapCreated,
              onStyleLoadedCallback: _onStyleLoaded,
              onMapIdle: _onMapRenderedIdle,
              onCameraIdle: _onMapRenderedIdle,
              onMapClick: (_, __) => _dismissSearchOverlay(),
              myLocationEnabled: !kIsWeb,
              myLocationRenderMode: MyLocationRenderMode.normal,
              myLocationTrackingMode: MyLocationTrackingMode.none,
              compassEnabled: true,
              rotateGesturesEnabled: true,
              tiltGesturesEnabled: true,
            ),
          ),

          // ── Attribution ───────────────────────────────────────────────────
          Positioned(
            bottom: 90,
            right: 4,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              color: Colors.white.withValues(alpha: 0.8),
              child: Text(kMapAttribution,
                  style: const TextStyle(fontSize: 9)),
            ),
          ),

          // ── Top overlay: back + search + filters + user location pill ─────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Search bar
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 12,
                              offset: const Offset(0, 4)),
                        ],
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back,
                                color: Color(0xFF1B1C1C)),
                            onPressed: () => Navigator.pop(context),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              focusNode: _searchFocusNode,
                              onChanged: _onSearchChanged,
                              textAlignVertical: TextAlignVertical.center,
                              decoration: InputDecoration(
                                hintText:
                                    'Search registered providers, salons, clinics…',
                                hintStyle: GoogleFonts.poppins(
                                    fontSize: 13,
                                    color: const Color(0xFF737685)),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    vertical: 12),
                              ),
                              style: GoogleFonts.poppins(fontSize: 13),
                            ),
                          ),
                          if (_searchLoading)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2)),
                            )
                          else if (_searchController.text.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.close,
                                  color: Color(0xFF737685), size: 20),
                              onPressed: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                            )
                          else
                            const Padding(
                              padding: EdgeInsets.only(right: 12),
                              child: Icon(Icons.search,
                                  color: Color(0xFF737685)),
                            ),
                        ],
                      ),
                    ),

                    // Registered provider + location search suggestions
                    if (_providerSuggestions.isNotEmpty ||
                        _searchSuggestions.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 6),
                        constraints: const BoxConstraints(maxHeight: 280),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 10,
                                offset: const Offset(0, 4)),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            children: [
                              if (_providerSuggestions.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      14, 4, 14, 4),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.verified,
                                          size: 13, color: Color(0xFF0052CC)),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Registered TokenX Providers',
                                        style: GoogleFonts.poppins(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF0052CC),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                ..._providerSuggestions.map((p) {
                                  final catStyle =
                                      categoryStyleFor(p.category);
                                  final dist = _formatDistanceFromUser(p);
                                  final subtitle = [
                                    p.category,
                                    if (p.city.isNotEmpty)
                                      formatCityName(p.city)
                                    else if (p.address.isNotEmpty)
                                      p.address,
                                    if (dist != null) dist,
                                  ].join(' · ');
                                  return ListTile(
                                    dense: true,
                                    leading: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: catStyle.color
                                            .withValues(alpha: 0.14),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: catStyle.color,
                                          width: 1.4,
                                        ),
                                      ),
                                      child: Icon(
                                        catStyle.icon,
                                        color: catStyle.color,
                                        size: 17,
                                      ),
                                    ),
                                    title: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            p.businessName,
                                            style: GoogleFonts.poppins(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: const Color(0xFF1B1C1C),
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (p.isVerified) ...[
                                          const SizedBox(width: 4),
                                          const Icon(Icons.verified,
                                              size: 13,
                                              color: Color(0xFF0052CC)),
                                        ],
                                      ],
                                    ),
                                    subtitle: Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.poppins(
                                        fontSize: 11,
                                        color: const Color(0xFF737685),
                                      ),
                                    ),
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: p.isOpen
                                            ? const Color(0xFFDCFCE7)
                                            : const Color(0xFFF3F4F6),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        p.isOpen ? 'Open' : 'Closed',
                                        style: GoogleFonts.poppins(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w600,
                                          color: p.isOpen
                                              ? const Color(0xFF166534)
                                              : const Color(0xFF6B7280),
                                        ),
                                      ),
                                    ),
                                    onTap: () => _selectRegisteredProvider(p),
                                  );
                                }),
                              ],
                              if (_providerSuggestions.isNotEmpty &&
                                  _searchSuggestions.isNotEmpty)
                                const Divider(height: 8),
                              if (_searchSuggestions.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      14, 4, 14, 4),
                                  child: Text(
                                    'Locations & Areas',
                                    style: GoogleFonts.poppins(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF737685),
                                    ),
                                  ),
                                ),
                                ..._searchSuggestions.take(4).map((r) {
                                  return ListTile(
                                    dense: true,
                                    leading: const Icon(
                                        Icons.location_on_outlined,
                                        color: Color(0xFF737685),
                                        size: 18),
                                    title: Text(r.shortName,
                                        style:
                                            GoogleFonts.poppins(fontSize: 13)),
                                    subtitle: Text(
                                      r.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.poppins(
                                        fontSize: 11,
                                        color: const Color(0xFF737685),
                                      ),
                                    ),
                                    onTap: () => _selectSearchResult(r),
                                  );
                                }),
                              ],
                            ],
                          ),
                        ),
                      ),

                    const SizedBox(height: 8),

                    // Filter chips with matching category marker colors
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _filters.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final f = _filters[i];
                          final selected = f == _activeFilter;
                          final Color? dotColor = (f == 'Hospital' ||
                                  f == 'Clinic' ||
                                  f == 'Salon' ||
                                  f == 'Diagnostics')
                              ? categoryStyleFor(f).color
                              : null;
                          return GestureDetector(
                            onTap: () {
                              setState(() => _activeFilter = f);
                              _applyFilter();
                            },
                            child: Container(
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14),
                              decoration: BoxDecoration(
                                color: selected
                                    ? const Color(0xFF001F5C)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black
                                          .withValues(alpha: 0.08),
                                      blurRadius: 6),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (dotColor != null) ...[
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: dotColor,
                                        shape: BoxShape.circle,
                                        border: selected
                                            ? Border.all(
                                                color: Colors.white,
                                                width: 1.2)
                                            : null,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    f,
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: selected
                                          ? Colors.white
                                          : const Color(0xFF1B1C1C),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    // Floating GPS location indicator + Marker Color Key toggle
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (_userLocation != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: kCurrentLocationMarkerColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Your Location Marked',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: const Color(0xFF1B1C1C),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: _recenterOnUser,
                                    child: Text(
                                      'Recenter',
                                      style: GoogleFonts.poppins(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: kCurrentLocationMarkerColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          GestureDetector(
                            onTap: () => setState(
                                () => _showColorLegend = !_showColorLegend),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: _showColorLegend
                                    ? const Color(0xFF001F5C)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.palette_outlined,
                                    size: 13,
                                    color: _showColorLegend
                                        ? Colors.white
                                        : const Color(0xFF0052CC),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Marker Colors',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: _showColorLegend
                                          ? Colors.white
                                          : const Color(0xFF1B1C1C),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (_showColorLegend)
                      Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            _legendDot(
                              color: kCurrentLocationMarkerColor,
                              label: 'Your Location',
                            ),
                            ...kMapCategoryLegend.map(
                              (s) => _legendDot(color: s.color, label: s.label),
                            ),
                          ],
                        ),
                      ),

                    // Floating Slow Network / Map Auto-Reload alert pill
                    if (_isSlowNetwork && (!_styleLoaded || !_hasMapRendered))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFFFB74D), width: 1.2),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 8, offset: const Offset(0, 3)),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFFFB74D)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Refreshing map tiles...',
                                  style: GoogleFonts.poppins(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w500),
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: _retryMapLoading,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFB74D),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text('Reload', style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // ── Empty State if no registered providers in this area ──────────
          if (_showEmptyBanner)
            Positioned(
              bottom: 85,
              left: 16,
              right: 76,
              child: AnimatedSlide(
                offset: _slideOutEmptyBanner ? const Offset(-1.3, 0) : Offset.zero,
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeInOutCubic,
                child: AnimatedOpacity(
                  opacity: _slideOutEmptyBanner ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 350),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
    
                  ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.storefront_outlined,
                              color: Color(0xFF0052CC), size: 18),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'No TokenX partners registered here yet',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF1B1C1C),
                                ),
                              ),
                              Text(
                                'Only verified registered businesses are shown.',
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  color: const Color(0xFF737685),
                                ),
                              ),
          
                  ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            setState(() => _slideOutEmptyBanner = true);
                            Future.delayed(const Duration(milliseconds: 400), () {
                              if (mounted && _slideOutEmptyBanner) {
                                setState(() => _showEmptyBanner = false);
                              }
                            });
                          },
                          child: const Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Icon(Icons.close, size: 16, color: Color(0xFF737685)),
                          ),
                        ),
    
                  ],
                    ),
                  ),
                ),
              ),
            ),

          // ── Map Controls: Reload, Layer Switcher & Recenter ───────────────
          Positioned(
            bottom: _routeDistanceText != null ? 95 : 24,
            right: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Manual Map Reload Button
                FloatingActionButton(
                  mini: true,
                  heroTag: 'map_reload',
                  tooltip: 'Reload map',
                  backgroundColor: Colors.white,
                  onPressed: _retryMapLoading,
                  child: const Icon(Icons.refresh_rounded, color: Color(0xFF0052CC)),
                ),
                const SizedBox(height: 10),
                // Style Switcher Button (Mapbox & OSM Hybrid)
                FloatingActionButton(
                  mini: true,
                  heroTag: 'map_layer_switcher',
                  backgroundColor: Colors.white,
                  onPressed: _showMapStyleSheet,
                  child: const Icon(Icons.layers_rounded, color: Color(0xFF0052CC)),
                ),
                const SizedBox(height: 10),
                // Recenter Button
                FloatingActionButton(
                  mini: true,
                  heroTag: 'map_recenter',
                  backgroundColor: Colors.white,
                  onPressed: _recenterOnUser,
                  child: _locationLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.my_location,
                          color: Color(0xFF0052CC)),
                ),
              ],
            ),
          ),

          // ── Active Navigation Route Banner ────────────────────────────────
          if (_routeDistanceText != null)
            Positioned(
              bottom: 18,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF001F5C),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),

                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.directions_car_rounded,
                          color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _routedProviderName ?? 'Direct Route',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            '$_routeDurationText • $_routeDistanceText (Mapbox Fast Route)',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
      
                  ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white, size: 20),
                      onPressed: _clearRoute,
                    ),

                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _legendDot({required Color color, required String label}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.black12, width: 0.5),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF1B1C1C),
          ),
        ),
      ],
    );
  }
}

