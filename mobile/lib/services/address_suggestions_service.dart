import 'package:geolocator/geolocator.dart';

import '../globals.dart' as g;
import '../models/location_search_result.dart';
import '../models/provider_model.dart';
import 'geocoding_service.dart';
import 'location_service.dart';

class ProviderDistanceEntry {
  final ProviderModel provider;
  final double? distanceKm;

  const ProviderDistanceEntry({
    required this.provider,
    required this.distanceKm,
  });

  String get formattedDistance =>
      distanceKm == null ? 'Nearby' : formatDistance(distanceKm!);
}

class NearbyProvidersFilterResult {
  final List<ProviderDistanceEntry> entries;
  final bool usedFallbackBeyondRadius;
  final double radiusKm;

  const NearbyProvidersFilterResult({
    required this.entries,
    required this.usedFallbackBeyondRadius,
    required this.radiusKm,
  });
}

/// Coordinates address autocomplete suggestions (Nominatim + local Chhattisgarh hints),
/// live GPS address resolution, and 15 km nearby-provider filtering with fallback.
class AddressSuggestionsService {
  AddressSuggestionsService._();
  static final AddressSuggestionsService instance = AddressSuggestionsService._();

  static const double defaultRadiusKm = 15.0;

  static const List<LocationSearchResult> _chhattisgarhLocalPresets = [
    // ── Indore Highlights (Madhya Pradesh) ──
    LocationSearchResult(
      displayName: 'Robot Square, Ring Road, Indore, Madhya Pradesh 452010, India',
      shortName: 'Robot Square (Indore)',
      latitude: 22.7441,
      longitude: 75.8945,
      street: 'MR 9 / Ring Road',
      suburb: 'Robot Square',
      city: 'Indore',
      state: 'Madhya Pradesh',
      postcode: '452010',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Vijay Nagar, Indore, Madhya Pradesh 452010, India',
      shortName: 'Vijay Nagar (Indore)',
      latitude: 22.7533,
      longitude: 75.8937,
      street: 'AB Road / Scheme 54',
      suburb: 'Vijay Nagar',
      city: 'Indore',
      state: 'Madhya Pradesh',
      postcode: '452010',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Khajrana, Indore, Madhya Pradesh 452016, India',
      shortName: 'Khajrana (Indore)',
      latitude: 22.7350,
      longitude: 75.8990,
      street: 'Khajrana Main Road',
      suburb: 'Khajrana',
      city: 'Indore',
      state: 'Madhya Pradesh',
      postcode: '452016',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Palasia, Indore, Madhya Pradesh 452001, India',
      shortName: 'Palasia (Indore)',
      latitude: 22.7237,
      longitude: 75.8839,
      street: 'Old Palasia Road',
      suburb: 'Palasia',
      city: 'Indore',
      state: 'Madhya Pradesh',
      postcode: '452001',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Rajwada, Indore, Madhya Pradesh 452002, India',
      shortName: 'Rajwada (Indore)',
      latitude: 22.7196,
      longitude: 75.8577,
      street: 'MG Road',
      suburb: 'Rajwada',
      city: 'Indore',
      state: 'Madhya Pradesh',
      postcode: '452002',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Bhanwarkuan, Indore, Madhya Pradesh 452014, India',
      shortName: 'Bhanwarkuan (Indore)',
      latitude: 22.6926,
      longitude: 75.8676,
      street: 'Bhanwarkuan Main Road',
      suburb: 'Bhanwarkuan',
      city: 'Indore',
      state: 'Madhya Pradesh',
      postcode: '452014',
      country: 'India',
    ),
    // ── Raipur ──
    LocationSearchResult(
      displayName: 'Shankar Nagar, Raipur, Chhattisgarh 492007, India',
      shortName: 'Shankar Nagar',
      latitude: 21.2535,
      longitude: 81.6531,
      street: 'Shankar Nagar Main Road',
      suburb: 'Shankar Nagar',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492007',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Civil Lines, Raipur, Chhattisgarh 492001, India',
      shortName: 'Civil Lines',
      latitude: 21.2421,
      longitude: 81.6441,
      street: 'Civil Lines',
      suburb: 'Civil Lines',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492001',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Pandri, Raipur, Chhattisgarh 492004, India',
      shortName: 'Pandri',
      latitude: 21.2577,
      longitude: 81.6459,
      street: 'Pandri Road',
      suburb: 'Pandri',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492004',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Telibandha / Marine Drive, Raipur, Chhattisgarh 492001, India',
      shortName: 'Telibandha (Marine Drive)',
      latitude: 21.2403,
      longitude: 81.6626,
      street: 'GE Road, Telibandha',
      suburb: 'Telibandha',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492001',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'AIIMS Raipur, Tatibandh, Raipur, Chhattisgarh 492099, India',
      shortName: 'Tatibandh / AIIMS Raipur',
      latitude: 21.2568,
      longitude: 81.5790,
      street: 'GE Road, Tatibandh',
      suburb: 'Tatibandh',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492099',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Devendra Nagar, Raipur, Chhattisgarh 492004, India',
      shortName: 'Devendra Nagar',
      latitude: 21.2597,
      longitude: 81.6352,
      street: 'Sector 2, Devendra Nagar',
      suburb: 'Devendra Nagar',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492004',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Samta Colony, Raipur, Chhattisgarh 492001, India',
      shortName: 'Samta Colony',
      latitude: 21.2449,
      longitude: 81.6152,
      street: 'Samta Colony Main Road',
      suburb: 'Samta Colony',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492001',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Byron Bazar, Raipur, Chhattisgarh 492001, India',
      shortName: 'Byron Bazar',
      latitude: 21.2392,
      longitude: 81.6377,
      street: 'Byron Bazar Road',
      suburb: 'Byron Bazar',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492001',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Mowa, Vidhan Sabha Road, Raipur, Chhattisgarh 492007, India',
      shortName: 'Mowa / Vidhan Sabha Road',
      latitude: 21.2683,
      longitude: 81.6710,
      street: 'Vidhan Sabha Road, Mowa',
      suburb: 'Mowa',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492007',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Magneto The Mall, Labhandi, Raipur, Chhattisgarh 492012, India',
      shortName: 'Labhandi / Magneto Mall',
      latitude: 21.2412,
      longitude: 81.6857,
      street: 'GE Road, Labhandi',
      suburb: 'Labhandi',
      city: 'Raipur',
      state: 'Chhattisgarh',
      postcode: '492012',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Nava Raipur Atal Nagar, Chhattisgarh 492101, India',
      shortName: 'Nava Raipur (Atal Nagar)',
      latitude: 21.1645,
      longitude: 81.7736,
      street: 'Sector 19, Nava Raipur',
      suburb: 'Nava Raipur',
      city: 'Nava Raipur',
      state: 'Chhattisgarh',
      postcode: '492101',
      country: 'India',
    ),

    // ── Bhilai & Durg ──
    LocationSearchResult(
      displayName: 'Civic Centre, Sector 6, Bhilai, Durg, Chhattisgarh 490006, India',
      shortName: 'Civic Centre (Bhilai)',
      latitude: 21.1938,
      longitude: 81.3509,
      street: 'Central Avenue, Sector 6',
      suburb: 'Sector 6',
      city: 'Bhilai',
      state: 'Chhattisgarh',
      postcode: '490006',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Supela, Bhilai, Durg, Chhattisgarh 490023, India',
      shortName: 'Supela (Bhilai)',
      latitude: 21.2064,
      longitude: 81.3323,
      street: 'GE Road, Supela',
      suburb: 'Supela',
      city: 'Bhilai',
      state: 'Chhattisgarh',
      postcode: '490023',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Nehru Nagar, Bhilai, Chhattisgarh 490020, India',
      shortName: 'Nehru Nagar (Bhilai)',
      latitude: 21.2223,
      longitude: 81.3218,
      street: 'Nehru Nagar Main Road',
      suburb: 'Nehru Nagar',
      city: 'Bhilai',
      state: 'Chhattisgarh',
      postcode: '490020',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Station Road, Durg, Chhattisgarh 491001, India',
      shortName: 'Durg Railway Station',
      latitude: 21.1870,
      longitude: 81.2849,
      street: 'Station Road',
      suburb: 'Durg',
      city: 'Durg',
      state: 'Chhattisgarh',
      postcode: '491001',
      country: 'India',
    ),

    // ── Bilaspur ──
    LocationSearchResult(
      displayName: 'Vyapar Vihar, Bilaspur, Chhattisgarh 495001, India',
      shortName: 'Vyapar Vihar (Bilaspur)',
      latitude: 22.0797,
      longitude: 82.1409,
      street: 'Vyapar Vihar Road',
      suburb: 'Vyapar Vihar',
      city: 'Bilaspur',
      state: 'Chhattisgarh',
      postcode: '495001',
      country: 'India',
    ),
    LocationSearchResult(
      displayName: 'Link Road, Bilaspur, Chhattisgarh 495001, India',
      shortName: 'Link Road (Bilaspur)',
      latitude: 22.0833,
      longitude: 82.1500,
      street: 'Link Road',
      suburb: 'Bilaspur',
      city: 'Bilaspur',
      state: 'Chhattisgarh',
      postcode: '495001',
      country: 'India',
    ),

    // ── Korba ──
    LocationSearchResult(
      displayName: 'Transport Nagar, Korba, Chhattisgarh 495677, India',
      shortName: 'Transport Nagar (Korba)',
      latitude: 22.3595,
      longitude: 82.7501,
      street: 'TP Nagar Main Road',
      suburb: 'Transport Nagar',
      city: 'Korba',
      state: 'Chhattisgarh',
      postcode: '495677',
      country: 'India',
    ),

    // ── Rajnandgaon ──
    LocationSearchResult(
      displayName: 'G.E. Road, Rajnandgaon, Chhattisgarh 491441, India',
      shortName: 'Rajnandgaon Town',
      latitude: 21.0974,
      longitude: 81.0388,
      street: 'GE Road',
      suburb: 'Rajnandgaon',
      city: 'Rajnandgaon',
      state: 'Chhattisgarh',
      postcode: '491441',
      country: 'India',
    ),

    // ── Jagdalpur (Bastar) ──
    LocationSearchResult(
      displayName: 'Dharampura, Jagdalpur, Bastar, Chhattisgarh 494001, India',
      shortName: 'Jagdalpur (Bastar)',
      latitude: 19.0740,
      longitude: 82.0080,
      street: 'Dharampura Road',
      suburb: 'Dharampura',
      city: 'Jagdalpur',
      state: 'Chhattisgarh',
      postcode: '494001',
      country: 'India',
    ),

    // ── Raigarh ──
    LocationSearchResult(
      displayName: 'Dhimrapur Road, Raigarh, Chhattisgarh 496001, India',
      shortName: 'Raigarh City',
      latitude: 21.8974,
      longitude: 83.3950,
      street: 'Dhimrapur Road',
      suburb: 'Raigarh',
      city: 'Raigarh',
      state: 'Chhattisgarh',
      postcode: '496001',
      country: 'India',
    ),

    // ── Ambikapur (Surguja) ──
    LocationSearchResult(
      displayName: 'Gandhi Chowk, Ambikapur, Surguja, Chhattisgarh 497001, India',
      shortName: 'Ambikapur (Surguja)',
      latitude: 23.1186,
      longitude: 83.1979,
      street: 'Main Road, Gandhi Chowk',
      suburb: 'Ambikapur',
      city: 'Ambikapur',
      state: 'Chhattisgarh',
      postcode: '497001',
      country: 'India',
    ),

    // ── Dhamtari ──
    LocationSearchResult(
      displayName: 'Ratnabandha, Dhamtari, Chhattisgarh 493773, India',
      shortName: 'Dhamtari',
      latitude: 20.7071,
      longitude: 81.5495,
      street: 'Ratnabandha Road',
      suburb: 'Dhamtari',
      city: 'Dhamtari',
      state: 'Chhattisgarh',
      postcode: '493773',
      country: 'India',
    ),

    // ── Mahasamund ──
    LocationSearchResult(
      displayName: 'Station Road, Mahasamund, Chhattisgarh 493445, India',
      shortName: 'Mahasamund',
      latitude: 21.1084,
      longitude: 82.0967,
      street: 'Station Road',
      suburb: 'Mahasamund',
      city: 'Mahasamund',
      state: 'Chhattisgarh',
      postcode: '493445',
      country: 'India',
    ),
  ];

  /// Searches live addresses across India (via Nominatim) with local preset matches merged in.
  Future<List<LocationSearchResult>> search(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.length < 2) return [];

    final remote = await NominatimGeocodingService.instance.search(query);
    final qLower = query.toLowerCase();
    final localMatches = _chhattisgarhLocalPresets.where((p) {
      return p.displayName.toLowerCase().contains(qLower) ||
          p.shortName.toLowerCase().contains(qLower) ||
          (p.postcode?.contains(qLower) ?? false);
    }).toList();

    final combined = <LocationSearchResult>[...remote];
    for (final preset in localMatches) {
      final alreadyPresent = combined.any((r) =>
          (r.latitude - preset.latitude).abs() < 0.005 &&
          (r.longitude - preset.longitude).abs() < 0.005);
      if (!alreadyPresent) {
        combined.add(preset);
      }
    }
    return combined.take(8).toList();
  }

  /// Resolves the device's current GPS coordinates & readable address if
  /// location permission is granted, updating global search state when not overridden
  /// by a custom searched address (unless [forceUseGps] is true).
  Future<LocationSearchResult?> resolveAndSyncCurrentGps({
    bool forceUseGps = false,
  }) async {
    if (!forceUseGps && g.isCustomSearchAddress) {
      return LocationSearchResult(
        displayName: g.activeSearchAddress,
        shortName: g.activeSearchShortLabel,
        latitude: g.activeSearchLat,
        longitude: g.activeSearchLng,
      );
    }

    try {
      final perm = await GeolocatorLocationService.instance.checkPermission();
      if (perm == LocationPermissionState.denied) {
        await GeolocatorLocationService.instance.requestPermission();
      }
      final afterPerm = await GeolocatorLocationService.instance.checkPermission();
      if (afterPerm == LocationPermissionState.granted) {
        // Fast-path 1: Query last known cached position from Android OS (0-20ms)
        Position? activePos = await Geolocator.getLastKnownPosition();
        final lastKnown = activePos;

        if (activePos != null) {
          final distFromCurrent = Geolocator.distanceBetween(
            g.activeSearchLat,
            g.activeSearchLng,
            activePos.latitude,
            activePos.longitude,
          );

          // If the cached location is already within 150m and we have a valid label, use it immediately
          if (distFromCurrent < 150 &&
              g.activeSearchAddress.isNotEmpty &&
              !g.activeSearchShortLabel.contains('Detecting') &&
              !g.activeSearchShortLabel.contains('Raipur')) {
            return LocationSearchResult(
              displayName: g.activeSearchAddress,
              shortName: g.activeSearchShortLabel,
              latitude: activePos.latitude,
              longitude: activePos.longitude,
            );
          }
        }

        // Fast-path 2: If no last known position, request current position with 3-second limit
        activePos ??= await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 3),
          ),
        );

        final pos = activePos;
        final rev = await NominatimGeocodingService.instance
            .reverseGeocode(pos.latitude, pos.longitude);
        final address = rev?.displayName ??
            'Current GPS Location (${pos.latitude.toStringAsFixed(3)}, ${pos.longitude.toStringAsFixed(3)})';
        final shortLabel = (rev?.shortName.isNotEmpty == true)
            ? '${rev!.shortName}${rev.city != null && rev.city != rev.shortName ? ', ${rev.city}' : ''}'
            : (rev?.city ?? 'Current Location');

        g.setActiveSearchLocation(
          lat: pos.latitude,
          lng: pos.longitude,
          address: address,
          shortLabel: shortLabel,
          isCustom: false,
        );

        // If we used lastKnown, smoothly refine with fresh satellite lock in the background without blocking UI
        if (activePos == lastKnown) {
          Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 4),
            ),
          ).then((freshPos) async {
            final freshDist = Geolocator.distanceBetween(
              pos.latitude,
              pos.longitude,
              freshPos.latitude,
              freshPos.longitude,
            );
            if (freshDist > 200) {
              final freshRev = await NominatimGeocodingService.instance
                  .reverseGeocode(freshPos.latitude, freshPos.longitude);
              if (freshRev != null) {
                final freshAddress = freshRev.displayName;
                final freshShort = (freshRev.shortName.isNotEmpty == true)
                    ? '${freshRev.shortName}${freshRev.city != null && freshRev.city != freshRev.shortName ? ', ${freshRev.city}' : ''}'
                    : (freshRev.city ?? 'Current Location');
                g.setActiveSearchLocation(
                  lat: freshPos.latitude,
                  lng: freshPos.longitude,
                  address: freshAddress,
                  shortLabel: freshShort,
                  isCustom: false,
                );
              }
            }
          }).catchError((_) {});
        }

        return LocationSearchResult(
          displayName: address,
          shortName: shortLabel,
          latitude: pos.latitude,
          longitude: pos.longitude,
          street: rev?.street,
          suburb: rev?.suburb,
          city: rev?.city,
          state: rev?.state,
          postcode: rev?.postcode,
          country: rev?.country,
        );
      }
    } catch (_) {
      // Fall back to default coordinates gracefully
    }
    return null;
  }

  /// Filters providers within [radiusKm] (15 km by default), sorted nearest-first.
  /// If no providers exist inside [radiusKm], automatically returns all providers
  /// sorted nearest-first with [usedFallbackBeyondRadius] = true.
  NearbyProvidersFilterResult filterAndSortProviders(
    List<ProviderModel> providers, {
    required double userLat,
    required double userLon,
    double radiusKm = defaultRadiusKm,
  }) {
    final origin = LatLng(userLat, userLon);

    final withDistances = providers.map((p) {
      final double? km = (p.latitude != null &&
              p.longitude != null &&
              (p.latitude != 0 || p.longitude != 0))
          ? haversineKm(origin, LatLng(p.latitude!, p.longitude!))
          : null;
      return ProviderDistanceEntry(provider: p, distanceKm: km);
    }).toList();

    withDistances.sort((a, b) {
      if (a.distanceKm == null && b.distanceKm == null) return 0;
      if (a.distanceKm == null) return 1;
      if (b.distanceKm == null) return -1;
      return a.distanceKm!.compareTo(b.distanceKm!);
    });

    final withinRadius = withDistances
        .where((e) => e.distanceKm != null && e.distanceKm! <= radiusKm)
        .toList();

    if (withinRadius.isNotEmpty) {
      return NearbyProvidersFilterResult(
        entries: withinRadius,
        usedFallbackBeyondRadius: false,
        radiusKm: radiusKm,
      );
    }

    // Fallback: no providers within 15 km -> show further providers sorted by distance.
    return NearbyProvidersFilterResult(
      entries: withDistances,
      usedFallbackBeyondRadius: withDistances.isNotEmpty,
      radiusKm: radiusKm,
    );
  }
}

