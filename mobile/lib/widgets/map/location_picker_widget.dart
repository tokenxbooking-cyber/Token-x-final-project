// lib/widgets/map/location_picker_widget.dart
//
// Map + address picker used in provider registration and booking forms.
// Shows: current location auto-fill → search → map preview → confirm.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../models/location_search_result.dart';
import '../../services/geocoding_service.dart';
import '../../services/location_service.dart';
import '../../services/map_config.dart';
import '../../globals.dart';
import '../location_guard_dialog.dart';

class LocationPickerWidget extends StatefulWidget {
  final String? initialAddress;
  final LatLng? initialLatLng;

  /// Called when the user confirms a location.
  final void Function(LatLng latLng, String address) onLocationConfirmed;

  const LocationPickerWidget({
    super.key,
    this.initialAddress,
    this.initialLatLng,
    required this.onLocationConfirmed,
  });

  @override
  State<LocationPickerWidget> createState() => _LocationPickerWidgetState();
}

class _LocationPickerWidgetState extends State<LocationPickerWidget> {
  final _geocoder = NominatimGeocodingService.instance;
  final _locationSvc = GeolocatorLocationService.instance;

  final _searchController = TextEditingController();
  Timer? _debounce;
  List<LocationSearchResult> _suggestions = [];
  bool _isSearching = false;

  MapLibreMapController? _mapController;
  Circle? _pinHalo;
  Circle? _pinCircle;
  bool _styleLoaded = false;
  bool _hasMapRendered = false;
  Timer? _mapWatchdogTimer;
  Key _mapKey = UniqueKey();
  final MapAutoReloadTracker _reloadTracker = MapAutoReloadTracker(maxAttempts: 2);
  String _activeStyleUrl = kMapStyleUrl;
  late final List<String> _fallbackStyles = [
    kOpenFreeMapStyleUrl,
    'https://tiles.openfreemap.org/styles/bright',
    if (kMapboxAccessToken.isNotEmpty) kMapboxStreetsStyleUrl,
    'https://tiles.openfreemap.org/styles/positron',
  ];

  LatLng? _selectedLatLng;
  String _selectedAddress = '';

  @override
  void initState() {
    super.initState();
    _selectedLatLng = widget.initialLatLng;
    _selectedAddress = widget.initialAddress ?? '';
    _searchController.text = _selectedAddress;
    _startMapWatchdog();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _mapWatchdogTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _startMapWatchdog() {
    _mapWatchdogTimer?.cancel();
    _mapWatchdogTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted || (_styleLoaded && _hasMapRendered)) return;
      final nextStyle = _reloadTracker.consumeNextStyle(
        _fallbackStyles,
        currentStyleUrl: _activeStyleUrl,
        switchStyle: _reloadTracker.attempts > 0 || _styleLoaded,
      );
      if (nextStyle == null) return;
      setState(() {
        _activeStyleUrl = nextStyle;
        _styleLoaded = false;
        _hasMapRendered = false;
        _pinHalo = null;
        _pinCircle = null;
        _mapKey = UniqueKey();
      });
      _startMapWatchdog();
    });
  }

  // ── Search ──────────────────────────────────────────────────────────────
  void _onSearchChanged(String query) {
    _debounce?.cancel();
    if (query.length < 3) {
      setState(() => _suggestions = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      setState(() => _isSearching = true);
      final results = await _geocoder.search(query);
      if (mounted) {
        setState(() {
          _suggestions = results;
          _isSearching = false;
        });
      }
    });
  }

  void _selectResult(LocationSearchResult result) {
    _searchController.text = result.displayName;
    setState(() {
      _selectedLatLng = LatLng(result.latitude, result.longitude);
      _selectedAddress = result.displayName;
      _suggestions = [];
    });
    _moveMapToSelected();
    FocusScope.of(context).unfocus();
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _isSearching = true);
    final permState = await LocationGuard.ensureLocationReady(
      context,
      reason:
          'Turn on device location and grant permission to pick your exact GPS spot on the map.',
    );
    if (!mounted) return;
    if (permState != LocationPermissionState.granted) {
      setState(() => _isSearching = false);
      return;
    }
    final loc = await _locationSvc.getCurrentLocation();
    if (loc == null || !mounted) {
      if (mounted) {
        setState(() => _isSearching = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not fetch GPS location right now. Please try again.'),
          ),
        );
      }
      return;
    }
    final result = await _geocoder.reverseGeocode(loc.latitude, loc.longitude);
    if (!mounted) return;
    setState(() {
      _selectedLatLng = loc;
      _selectedAddress = result?.displayName ?? 'Current Location';
      _searchController.text = _selectedAddress;
      _suggestions = [];
      _isSearching = false;
    });
    _moveMapToSelected();
  }

  Future<void> _moveMapToSelected({bool nudge = false}) async {
    if (_mapController == null) return;
    final target = _selectedLatLng ??
        LatLng(kDefaultCity.latitude, kDefaultCity.longitude);
    final zoom = _selectedLatLng != null ? 16.0 : kDefaultCity.defaultZoom;
    if (nudge) {
      await _mapController!.moveCamera(
        CameraUpdate.newLatLngZoom(target, zoom + 0.01),
      );
    }
    await _mapController!.animateCamera(
      CameraUpdate.newLatLngZoom(target, zoom),
    );
    if (_styleLoaded && _selectedLatLng != null) {
      await _updatePin(_selectedLatLng!);
    }
  }

  Future<void> _updatePin(LatLng latLng) async {
    if (_mapController == null || !_styleLoaded) return;
    if (_pinHalo != null) {
      await _mapController!.removeCircle(_pinHalo!);
      _pinHalo = null;
    }
    if (_pinCircle != null) {
      await _mapController!.removeCircle(_pinCircle!);
      _pinCircle = null;
    }
    _pinHalo = await _mapController!.addCircle(CircleOptions(
      geometry: latLng,
      circleColor: '#0052CC',
      circleRadius: 16.0,
      circleOpacity: 0.2,
    ));
    _pinCircle = await _mapController!.addCircle(CircleOptions(
      geometry: latLng,
      circleColor: '#0052CC',
      circleRadius: 8.0,
      circleOpacity: 1.0,
      circleStrokeWidth: 2.5,
      circleStrokeColor: '#FFFFFF',
    ));
  }

  // ── Build ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ── Search field ───────────────────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF4F6FA),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const SizedBox(width: 12),
              const Icon(Icons.search, color: Color(0xFF737685)),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Search address or place…',
                    hintStyle: GoogleFonts.poppins(
                        fontSize: 13, color: const Color(0xFF737685)),
                    border: InputBorder.none,
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 14),
                  ),
                  style: GoogleFonts.poppins(fontSize: 13),
                ),
              ),
              if (_isSearching)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                      width: 16,
                      height: 16,
                      child:
                          CircularProgressIndicator(strokeWidth: 2)),
                ),
              // Current location button
              IconButton(
                icon: const Icon(Icons.my_location,
                    color: Color(0xFF0052CC)),
                onPressed: _useCurrentLocation,
                tooltip: 'Use current location',
              ),
            ],
          ),
        ),

        // ── Suggestions ────────────────────────────────────────────────────
        if (_suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 200),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 4)),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: Color(0xFFF0EDED)),
              itemBuilder: (_, i) {
                final r = _suggestions[i];
                return ListTile(
                  dense: true,
                  leading: const Icon(Icons.location_on_outlined,
                      color: Color(0xFF737685), size: 18),
                  title: Text(r.shortName,
                      style: GoogleFonts.poppins(
                          fontSize: 13, fontWeight: FontWeight.w500)),
                  subtitle: Text(r.displayName,
                      style: GoogleFonts.poppins(
                          fontSize: 11, color: const Color(0xFF737685)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  onTap: () => _selectResult(r),
                );
              },
            ),
          ),

        const SizedBox(height: 12),

        // ── Map preview ────────────────────────────────────────────────────
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 220,
            child: Stack(
              children: [
                MapLibreMap(
                  key: _mapKey,
                  styleString: _activeStyleUrl,
                  initialCameraPosition: CameraPosition(
                    target: _selectedLatLng ??
                        LatLng(kDefaultCity.latitude, kDefaultCity.longitude),
                    zoom: _selectedLatLng != null ? 16 : kDefaultCity.defaultZoom,
                  ),
                  onMapCreated: (controller) {
                    _mapController = controller;
                  },
                  onStyleLoadedCallback: () async {
                    if (!mounted) return;
                    setState(() => _styleLoaded = true);
                    _pinHalo = null;
                    _pinCircle = null;
                    await _moveMapToSelected(nudge: true);
                    _startMapWatchdog();
                  },
                  onMapIdle: () {
                    _mapWatchdogTimer?.cancel();
                    _reloadTracker.reset();
                    if (mounted && !_hasMapRendered) {
                      setState(() => _hasMapRendered = true);
                    }
                  },
                  compassEnabled: false,
                  scrollGesturesEnabled: false,
                  zoomGesturesEnabled: false,
                  rotateGesturesEnabled: false,
                ),
                // Attribution
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    color: Colors.white.withValues(alpha: 0.8),
                    child: Text(kMapAttribution,
                        style: const TextStyle(fontSize: 9)),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // ── Confirm button ─────────────────────────────────────────────────
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _selectedLatLng != null
                ? () => widget.onLocationConfirmed(
                    _selectedLatLng!, _selectedAddress)
                : null,
            icon: const Icon(Icons.check_circle_outline),
            label: Text(
              'Confirm Location',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF001F5C),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ],
    );
  }
}
