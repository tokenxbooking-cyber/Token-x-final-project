// lib/services/map_config.dart
//
// City configuration & unified category marker styles for TokenX.
// Add future cities or marker styles here without touching map widgets.

import 'package:flutter/material.dart';
import '../models/provider_model.dart';

/// Represents a TokenX service city.
class ServiceCity {
  final String id;
  final String name;
  final String state;
  final String country;
  final double latitude;
  final double longitude;
  final double defaultZoom;

  const ServiceCity({
    required this.id,
    required this.name,
    required this.state,
    required this.country,
    required this.latitude,
    required this.longitude,
    required this.defaultZoom,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
//  Registered Cities
// ─────────────────────────────────────────────────────────────────────────────

/// TokenX service cities across Chhattisgarh state.
const ServiceCity kRaipurCity = ServiceCity(
  id: 'raipur',
  name: 'Raipur',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 21.2514,
  longitude: 81.6296,
  defaultZoom: 13.0,
);

const ServiceCity kBhilaiCity = ServiceCity(
  id: 'bhilai',
  name: 'Bhilai - Durg',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 21.1938,
  longitude: 81.3509,
  defaultZoom: 13.0,
);

const ServiceCity kBilaspurCity = ServiceCity(
  id: 'bilaspur',
  name: 'Bilaspur',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 22.0797,
  longitude: 82.1409,
  defaultZoom: 13.0,
);

const ServiceCity kKorbaCity = ServiceCity(
  id: 'korba',
  name: 'Korba',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 22.3595,
  longitude: 82.7501,
  defaultZoom: 13.0,
);

const ServiceCity kRajnandgaonCity = ServiceCity(
  id: 'rajnandgaon',
  name: 'Rajnandgaon',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 21.0974,
  longitude: 81.0388,
  defaultZoom: 13.0,
);

const ServiceCity kJagdalpurCity = ServiceCity(
  id: 'jagdalpur',
  name: 'Jagdalpur (Bastar)',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 19.0740,
  longitude: 82.0080,
  defaultZoom: 13.0,
);

const ServiceCity kRaigarhCity = ServiceCity(
  id: 'raigarh',
  name: 'Raigarh',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 21.8974,
  longitude: 83.3950,
  defaultZoom: 13.0,
);

const ServiceCity kAmbikapurCity = ServiceCity(
  id: 'ambikapur',
  name: 'Ambikapur (Surguja)',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 23.1186,
  longitude: 83.1979,
  defaultZoom: 13.0,
);

const ServiceCity kDhamtariCity = ServiceCity(
  id: 'dhamtari',
  name: 'Dhamtari',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 20.7071,
  longitude: 81.5495,
  defaultZoom: 13.0,
);

const ServiceCity kMahasamundCity = ServiceCity(
  id: 'mahasamund',
  name: 'Mahasamund',
  state: 'Chhattisgarh',
  country: 'India',
  latitude: 21.1084,
  longitude: 82.0967,
  defaultZoom: 13.0,
);

/// All supported cities across Chhattisgarh state. Add new cities as TokenX expands.
const List<ServiceCity> kAllCities = [
  kRaipurCity,
  kBhilaiCity,
  kBilaspurCity,
  kKorbaCity,
  kRajnandgaonCity,
  kJagdalpurCity,
  kRaigarhCity,
  kAmbikapurCity,
  kDhamtariCity,
  kMahasamundCity,
];

/// Target state for TokenX operations.
const String kTargetState = 'Chhattisgarh';

/// Default / fallback city when location is unavailable.
const ServiceCity kDefaultCity = kRaipurCity;

/// Formats a city name so every word starts with a capital letter.
/// E.g. "raipur" -> "Raipur", "nava raipur" -> "Nava Raipur".
String formatCityName(String? city) {
  if (city == null) return '';
  final trimmed = city.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.split(RegExp(r'\s+')).map((w) {
    if (w.isEmpty) return '';
    if (w.length == 1) return w.toUpperCase();
    return w[0].toUpperCase() + w.substring(1).toLowerCase();
  }).join(' ');
}

/// Checks whether a given coordinate or address string is located within Chhattisgarh.
bool isLocationInsideChhattisgarh({
  required double lat,
  required double lng,
  String? address,
}) {
  if (address != null && address.trim().isNotEmpty) {
    final lower = address.toLowerCase();
    if (lower.contains('chhattisgarh') ||
        lower.contains(', cg') ||
        lower.contains(' cg ') ||
        lower.contains('cg-') ||
        lower.contains('cg 4')) {
      return true;
    }
    const cgKeywords = [
      'raipur', 'bhilai', 'durg', 'bilaspur', 'korba', 'rajnandgaon',
      'jagdalpur', 'raigarh', 'ambikapur', 'dhamtari', 'mahasamund',
      'kanker', 'kondagaon', 'bastar', 'dantewada', 'sukma', 'bijapur',
      'narayanpur', 'kawardha', 'kabirdham', 'bemetara', 'balod',
      'gariaband', 'baloda bazar', 'janjgir', 'champa', 'sakti',
      'mungeli', 'gaurela', 'pendra', 'korea', 'surajpur', 'balrampur',
      'jashpur', 'sarangarh', 'manendragarh', 'mohla'
    ];
    for (final kw in cgKeywords) {
      if (lower.contains(kw)) return true;
    }
  }

  // Geographic bounding box for Chhattisgarh:
  // Lat: ~17.75°N to ~24.15°N, Lng: ~80.20°E to ~84.45°E
  if (lat >= 17.75 && lat <= 24.15 && lng >= 80.20 && lng <= 84.45) {
    return true;
  }

  return false;
}

/// Extracts a clean readable city or area name from an address or label.
String extractCityName(String? addressOrLabel) {
  if (addressOrLabel == null || addressOrLabel.trim().isEmpty) return 'your location';
  final raw = addressOrLabel.trim();
  final parts = raw.split(',');
  if (parts.length >= 2) {
    final candidate = parts[parts.length - 2].trim();
    if (candidate.isNotEmpty && !candidate.toLowerCase().contains('india')) {
      return formatCityName(candidate);
    }
  }
  return formatCityName(parts.first.trim());
}

// ─────────────────────────────────────────────────────────────────────────────
//  Category Marker Colors & Registered Provider Discovery Helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Dedicated Electric Blue reserved exclusively for the customer's live GPS dot.
const String kCurrentLocationMarkerHex = '#0052CC';
const Color kCurrentLocationMarkerColor = Color(0xFF0052CC);

/// Visual marker styling for a provider category across maps, search, and sheets.
class ProviderCategoryStyle {
  final String key;
  final String label;
  final String hexColor;
  final Color color;
  final IconData icon;

  const ProviderCategoryStyle({
    required this.key,
    required this.label,
    required this.hexColor,
    required this.color,
    required this.icon,
  });
}

const ProviderCategoryStyle kHospitalCategoryStyle = ProviderCategoryStyle(
  key: 'Hospital',
  label: 'Hospital',
  hexColor: '#DC2626',
  color: Color(0xFFDC2626),
  icon: Icons.local_hospital,
);

const ProviderCategoryStyle kClinicCategoryStyle = ProviderCategoryStyle(
  key: 'Clinic',
  label: 'Clinic / Doctor',
  hexColor: '#0D9488',
  color: Color(0xFF0D9488),
  icon: Icons.medical_services,
);

const ProviderCategoryStyle kSalonCategoryStyle = ProviderCategoryStyle(
  key: 'Salon',
  label: 'Salon / Spa',
  hexColor: '#DB2777',
  color: Color(0xFFDB2777),
  icon: Icons.content_cut,
);

const ProviderCategoryStyle kDiagnosticsCategoryStyle = ProviderCategoryStyle(
  key: 'Diagnostics',
  label: 'Diagnostics',
  hexColor: '#7C3AED',
  color: Color(0xFF7C3AED),
  icon: Icons.biotech,
);

const ProviderCategoryStyle kTradeCategoryStyle = ProviderCategoryStyle(
  key: 'Trade',
  label: 'Home & Trade',
  hexColor: '#D97706',
  color: Color(0xFFD97706),
  icon: Icons.handyman,
);

const ProviderCategoryStyle kOtherCategoryStyle = ProviderCategoryStyle(
  key: 'Other',
  label: 'Other',
  hexColor: '#16A34A',
  color: Color(0xFF16A34A),
  icon: Icons.storefront,
);

/// Ordered list of category marker styles for UI legends.
const List<ProviderCategoryStyle> kMapCategoryLegend = [
  kHospitalCategoryStyle,
  kClinicCategoryStyle,
  kSalonCategoryStyle,
  kDiagnosticsCategoryStyle,
  kTradeCategoryStyle,
  kOtherCategoryStyle,
];

/// Resolves the distinct color and icon style for any provider [category] string.
ProviderCategoryStyle categoryStyleFor(String category) {
  final cat = category.toLowerCase().trim();
  if (cat.contains('hospital')) return kHospitalCategoryStyle;
  if (cat.contains('clinic') || cat.contains('doctor')) {
    return kClinicCategoryStyle;
  }
  if (cat.contains('salon') ||
      cat.contains('spa') ||
      cat.contains('beauty') ||
      cat.contains('hair') ||
      cat.contains('parlour')) {
    return kSalonCategoryStyle;
  }
  if (cat.contains('diagnos') ||
      cat.contains('lab') ||
      cat.contains('patholog')) {
    return kDiagnosticsCategoryStyle;
  }
  if (cat.contains('electric') ||
      cat.contains('plumb') ||
      cat.contains('repair') ||
      cat.contains('mechanic') ||
      cat.contains('carpent') ||
      cat.contains('clean')) {
    return kTradeCategoryStyle;
  }
  return kOtherCategoryStyle;
}

/// Evaluates whether [provider] matches a map chip [filter].
bool providerMatchesMapFilter(ProviderModel provider, String filter) {
  final cat = provider.category.toLowerCase();
  switch (filter) {
    case 'Hospital':
      return cat.contains('hospital');
    case 'Clinic':
      return cat.contains('clinic') || cat.contains('doctor');
    case 'Salon':
      return cat.contains('salon') ||
          cat.contains('spa') ||
          cat.contains('beauty') ||
          cat.contains('hair') ||
          cat.contains('parlour');
    case 'Diagnostics':
      return cat.contains('diagnos') || cat.contains('lab');
    case 'Open Now':
      return provider.isOpen;
    case 'Tokens Available':
      return provider.isOpen && provider.tokensAvailable;
    default:
      return true;
  }
}

/// Searches registered TokenX [providers] by name, category, city, address,
/// and listed service titles, ranked with businessName prefix/exact matches first.
List<ProviderModel> searchRegisteredProviders(
  List<ProviderModel> providers,
  String rawQuery,
) {
  final query = rawQuery.trim().toLowerCase();
  if (query.isEmpty) return providers;

  final scored = <({ProviderModel provider, int score})>[];
  for (final p in providers) {
    final name = p.businessName.toLowerCase();
    final cat = p.category.toLowerCase();
    final city = p.city.toLowerCase();
    final addr = p.address.toLowerCase();

    var serviceMatch = false;
    if (p.services != null) {
      for (final item in p.services!) {
        final sName = item is Map
            ? (item['name']?.toString().toLowerCase() ?? '')
            : item.toString().toLowerCase();
        if (sName.contains(query)) {
          serviceMatch = true;
          break;
        }
      }
    }

    int? score;
    if (name == query) {
      score = 0;
    } else if (name.startsWith(query)) {
      score = 1;
    } else if (name.contains(query)) {
      score = 2;
    } else if (serviceMatch) {
      score = 3;
    } else if (cat.contains(query)) {
      score = 4;
    } else if (city.contains(query) || addr.contains(query)) {
      score = 5;
    }

    if (score != null) {
      scored.add((provider: p, score: score));
    }
  }

  scored.sort((a, b) {
    final c = a.score.compareTo(b.score);
    if (c != 0) return c;
    return a.provider.businessName
        .toLowerCase()
        .compareTo(b.provider.businessName.toLowerCase());
  });
  return scored.map((e) => e.provider).toList();
}

/// Manages bounded automatic map-reload and style-fallback attempts when
/// MapLibre fails to finish loading or rendering tiles on initial open.
class MapAutoReloadTracker {
  final int maxAttempts;
  int _attempts = 0;

  MapAutoReloadTracker({this.maxAttempts = 2});

  int get attempts => _attempts;

  bool get canAutoReload => _attempts < maxAttempts;

  /// Records an automatic reload attempt and returns the style URL to try
  /// next from [styleUrls], or `null` if automatic retries are exhausted.
  String? consumeNextStyle(
    List<String> styleUrls, {
    required String currentStyleUrl,
    bool switchStyle = false,
  }) {
    if (!canAutoReload || styleUrls.isEmpty) return null;
    _attempts += 1;
    if (!switchStyle || styleUrls.length == 1) {
      return currentStyleUrl;
    }
    final currentIdx = styleUrls.indexOf(currentStyleUrl);
    final nextIdx = currentIdx < 0 ? 0 : (currentIdx + 1) % styleUrls.length;
    return styleUrls[nextIdx];
  }

  /// Resets the retry counter once the map renders cleanly.
  void reset() {
    _attempts = 0;
  }
}

/// Builds a Google Maps turn-by-turn directions URI from the user's current
/// location ([originLat], [originLng]) to a provider ([destLat], [destLng]) or
/// fallback [destAddress].
///
/// When [originLat] or [originLng] is omitted, Google Maps automatically uses
/// the device's current location. Returns `null` if neither destination
/// coordinates nor a non-empty address is available.
Uri? buildGoogleMapsDirectionsUri({
  double? originLat,
  double? originLng,
  double? destLat,
  double? destLng,
  String? destAddress,
}) {
  String? destination;
  if (destLat != null && destLng != null) {
    destination =
        '${destLat.toStringAsFixed(6)},${destLng.toStringAsFixed(6)}';
  } else if (destAddress != null && destAddress.trim().isNotEmpty) {
    destination = destAddress.trim();
  }
  if (destination == null) return null;

  final queryParameters = <String, String>{
    'api': '1',
    'destination': destination,
    'travelmode': 'driving',
  };
  if (originLat != null && originLng != null) {
    queryParameters['origin'] =
        '${originLat.toStringAsFixed(6)},${originLng.toStringAsFixed(6)}';
  }

  return Uri.https('www.google.com', '/maps/dir/', queryParameters);
}


