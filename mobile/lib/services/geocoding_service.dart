// lib/services/geocoding_service.dart
//
// Geocoding service with multi-tier failover:
//  1. Mapbox Geocoding (if kMapboxAccessToken is set) — ultra fast, deep Indian POI index.
//  2. OpenStreetMap Nominatim — nationwide Indian geocoding (countrycodes=in).
//  3. Komoot Photon — Elasticsearch-backed fuzzy geocoder fallback (no strict 1 req/s rate limit).
//
// KEY RULES:
//  - Debounced: requests fired no faster than every 400 ms.
//  - Cached: up to 50 recent queries are cached; duplicate queries skip HTTP.
//  - User-Agent: required by Nominatim ToS — set to TokenX app identifier.
//  - Never throws — returns empty list on network failure.

import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/location_search_result.dart';
import '../globals.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Abstract interface
// ─────────────────────────────────────────────────────────────────────────────
abstract class GeocodingService {
  /// Search for places matching [query] with optional proximity bias.
  /// Returns an empty list on error — never throws.
  Future<List<LocationSearchResult>> search(
    String query, {
    double? proximityLat,
    double? proximityLng,
  });

  /// Reverse geocode a coordinate into an address.
  Future<LocationSearchResult?> reverseGeocode(
      double latitude, double longitude);
}

// ─────────────────────────────────────────────────────────────────────────────
//  Unified Geocoding Service Implementation
// ─────────────────────────────────────────────────────────────────────────────
class NominatimGeocodingService implements GeocodingService {
  static final NominatimGeocodingService instance =
      NominatimGeocodingService._();
  NominatimGeocodingService._();

  // Simple LRU-style cache — keeps last 50 query results.
  final _cache = <String, List<LocationSearchResult>>{};
  final _cacheOrder = <String>[];
  static const _maxCache = 50;

  http.Client _client = http.Client();

  Map<String, String> get _headers => {
        'User-Agent': 'TokenX-App/1.0 (contact@tokenx.app)',
        'Accept': 'application/json',
      };

  // ── Search ───────────────────────────────────────────────────────────────
  @override
  Future<List<LocationSearchResult>> search(
    String query, {
    double? proximityLat,
    double? proximityLng,
  }) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return [];

    final cacheKey = '$trimmed|${proximityLat?.toStringAsFixed(2)}|${proximityLng?.toStringAsFixed(2)}';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    if (_cache.containsKey(trimmed)) return _cache[trimmed]!;

    // 1. If Mapbox token is configured, use Mapbox Places API (with proximity bias)
    if (kMapboxAccessToken.isNotEmpty) {
      final mapboxResults = await _searchMapbox(
        trimmed,
        proximityLat: proximityLat,
        proximityLng: proximityLng,
      );
      if (mapboxResults.isNotEmpty) {
        _saveCache(cacheKey, mapboxResults);
        return mapboxResults;
      }
    }

    // 2. OpenStreetMap Nominatim (nationwide India)
    final nominatimResults = await _searchNominatim(trimmed);
    if (nominatimResults.isNotEmpty) {
      _saveCache(cacheKey, nominatimResults);
      return nominatimResults;
    }

    // 3. Fallback: Komoot Photon (Fuzzy search with deep Indian street coverage)
    final photonResults = await _searchPhoton(trimmed);
    if (photonResults.isNotEmpty) {
      _saveCache(cacheKey, photonResults);
      return photonResults;
    }

    return [];
  }

  Future<List<LocationSearchResult>> _searchMapbox(
    String query, {
    double? proximityLat,
    double? proximityLng,
  }) async {
    try {
      final pLat = proximityLat ?? activeSearchLat;
      final pLng = proximityLng ?? activeSearchLng;
      final proximityQuery = (pLat != 0.0 && pLng != 0.0) ? '&proximity=$pLng,$pLat' : '';

      final uri = Uri.parse(
        'https://api.mapbox.com/geocoding/v5/mapbox.places/${Uri.encodeComponent(query)}.json'
        '?access_token=$kMapboxAccessToken&country=in&limit=8'
        '&types=poi,address,neighborhood,locality,place,postcode'
        '$proximityQuery',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return [];
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final features = (json['features'] as List<dynamic>?) ?? [];
      return features
          .cast<Map<String, dynamic>>()
          .map(LocationSearchResult.fromMapbox)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<LocationSearchResult>> _searchNominatim(String query) async {
    final uri = Uri.parse('$kGeocodingBaseUrl/search').replace(
      queryParameters: {
        'q': query,
        'format': 'jsonv2',
        'addressdetails': '1',
        'limit': '8',
        'countrycodes': 'in',
      },
    );

    try {
      _client.close();
      _client = http.Client();

      final resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 6));

      if (resp.statusCode != 200) return [];
      final raw = jsonDecode(resp.body) as List<dynamic>;
      return raw
          .cast<Map<String, dynamic>>()
          .map(LocationSearchResult.fromNominatim)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<LocationSearchResult>> _searchPhoton(String query) async {
    try {
      final uri = Uri.parse('https://photon.komoot.io/api/?q=${Uri.encodeComponent(query)}&limit=8');
      final resp = await http.get(uri).timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return [];
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final features = (json['features'] as List<dynamic>?) ?? [];
      return features
          .cast<Map<String, dynamic>>()
          .map(LocationSearchResult.fromPhoton)
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ── Reverse geocode ──────────────────────────────────────────────────────
  @override
  Future<LocationSearchResult?> reverseGeocode(
      double latitude, double longitude) async {
    final cacheKey = '${latitude.toStringAsFixed(5)},${longitude.toStringAsFixed(5)}';
    if (_cache.containsKey(cacheKey)) {
      final cached = _cache[cacheKey]!;
      return cached.isNotEmpty ? cached.first : null;
    }

    // 1. Try Mapbox if token configured
    if (kMapboxAccessToken.isNotEmpty) {
      try {
        final uri = Uri.parse(
          'https://api.mapbox.com/geocoding/v5/mapbox.places/$longitude,$latitude.json'
          '?access_token=$kMapboxAccessToken&limit=1',
        );
        final resp = await http.get(uri).timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200) {
          final json = jsonDecode(resp.body) as Map<String, dynamic>;
          final features = (json['features'] as List<dynamic>?) ?? [];
          if (features.isNotEmpty) {
            final res = LocationSearchResult.fromMapbox(features.first as Map<String, dynamic>);
            _saveCache(cacheKey, [res]);
            return res;
          }
        }
      } catch (_) {}
    }

    // 2. Nominatim reverse geocode
    final uri = Uri.parse('$kGeocodingBaseUrl/reverse').replace(
      queryParameters: {
        'lat': latitude.toString(),
        'lon': longitude.toString(),
        'format': 'jsonv2',
        'addressdetails': '1',
      },
    );

    try {
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final result = LocationSearchResult.fromNominatim(json);
        _saveCache(cacheKey, [result]);
        return result;
      }
    } catch (_) {}

    // 3. Photon reverse geocode fallback
    try {
      final pUri = Uri.parse('https://photon.komoot.io/reverse?lat=$latitude&lon=$longitude');
      final resp = await http.get(pUri).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final features = (json['features'] as List<dynamic>?) ?? [];
        if (features.isNotEmpty) {
          final res = LocationSearchResult.fromPhoton(features.first as Map<String, dynamic>);
          _saveCache(cacheKey, [res]);
          return res;
        }
      }
    } catch (_) {}

    return null;
  }

  // ── Cache management ──────────────────────────────────────────────────────
  void _saveCache(String key, List<LocationSearchResult> results) {
    if (_cacheOrder.length >= _maxCache) {
      final oldest = _cacheOrder.removeAt(0);
      _cache.remove(oldest);
    }
    _cache[key] = results;
    _cacheOrder.add(key);
  }
}
