// lib/models/location_search_result.dart

/// A single result from a geocoding / place-search query.
class LocationSearchResult {
  final String displayName; // Full formatted address
  final String shortName;   // Short label (e.g. "AIIMS Raipur")
  final double latitude;
  final double longitude;
  final String? street;
  final String? suburb;
  final String? city;
  final String? state;
  final String? postcode;
  final String? country;

  const LocationSearchResult({
    required this.displayName,
    required this.shortName,
    required this.latitude,
    required this.longitude,
    this.street,
    this.suburb,
    this.city,
    this.state,
    this.postcode,
    this.country,
  });

  String get formattedStreet {
    final parts = <String>[
      if (street != null && street!.trim().isNotEmpty) street!.trim(),
      if (suburb != null && suburb!.trim().isNotEmpty && suburb!.trim() != street?.trim())
        suburb!.trim(),
    ];
    if (parts.isNotEmpty) return parts.join(', ');
    return shortName;
  }

  factory LocationSearchResult.fromNominatim(Map<String, dynamic> json) {
    final address = json['address'] as Map<String, dynamic>? ?? {};
    final name = json['name'] as String? ?? '';
    final display = json['display_name'] as String? ?? '';

    final houseNumber = address['house_number']?.toString().trim() ?? '';
    final road = address['road']?.toString().trim() ??
        address['pedestrian']?.toString().trim() ??
        address['residential']?.toString().trim() ??
        '';
    final suburb = address['suburb']?.toString().trim() ??
        address['neighbourhood']?.toString().trim() ??
        address['quarter']?.toString().trim() ??
        address['city_district']?.toString().trim();

    final combinedRoad = [if (houseNumber.isNotEmpty) houseNumber, if (road.isNotEmpty) road].join(' ');
    final street = combinedRoad.isNotEmpty
        ? combinedRoad
        : (name.isNotEmpty ? name : null);

    // Build a short name: prefer OSM name, otherwise first part of display_name
    final shortName = name.isNotEmpty ? name : display.split(',').first.trim();

    return LocationSearchResult(
      displayName: display,
      shortName: shortName,
      latitude: double.tryParse(json['lat']?.toString() ?? '') ?? 0,
      longitude: double.tryParse(json['lon']?.toString() ?? '') ?? 0,
      street: street,
      suburb: suburb,
      city: (address['city'] ?? address['town'] ?? address['village'] ?? address['state_district'])?.toString(),
      state: address['state']?.toString(),
      postcode: address['postcode']?.toString(),
      country: address['country']?.toString(),
    );
  }

  factory LocationSearchResult.fromPhoton(Map<String, dynamic> feature) {
    final geometry = feature['geometry'] as Map<String, dynamic>? ?? {};
    final coords = (geometry['coordinates'] as List<dynamic>?) ?? [0.0, 0.0];
    final lng = (coords.isNotEmpty ? double.tryParse(coords[0].toString()) : null) ?? 0.0;
    final lat = (coords.length > 1 ? double.tryParse(coords[1].toString()) : null) ?? 0.0;

    final props = feature['properties'] as Map<String, dynamic>? ?? {};
    final name = props['name']?.toString().trim() ?? '';
    final street = props['street']?.toString().trim();
    final district = props['district']?.toString().trim();
    final city = (props['city'] ?? props['town'] ?? props['county'])?.toString().trim();
    final state = props['state']?.toString().trim();
    final postcode = props['postcode']?.toString().trim();
    final country = props['country']?.toString().trim();

    final parts = <String>[
      if (name.isNotEmpty) name,
      if (street != null && street.isNotEmpty && street != name) street,
      if (district != null && district.isNotEmpty && district != name) district,
      if (city != null && city.isNotEmpty && city != name) city,
      if (state != null && state.isNotEmpty) state,
      if (postcode != null && postcode.isNotEmpty) postcode,
      if (country != null && country.isNotEmpty) country,
    ];
    final displayName = parts.isNotEmpty ? parts.join(', ') : 'Selected Location';
    final shortName = name.isNotEmpty
        ? name
        : (street != null && street.isNotEmpty ? street : (city ?? displayName));

    return LocationSearchResult(
      displayName: displayName,
      shortName: shortName,
      latitude: lat,
      longitude: lng,
      street: street,
      suburb: district,
      city: city,
      state: state,
      postcode: postcode,
      country: country,
    );
  }

  factory LocationSearchResult.fromMapbox(Map<String, dynamic> feature) {
    final center = (feature['center'] as List<dynamic>?) ?? [0.0, 0.0];
    final lng = (center.isNotEmpty ? double.tryParse(center[0].toString()) : null) ?? 0.0;
    final lat = (center.length > 1 ? double.tryParse(center[1].toString()) : null) ?? 0.0;

    final placeName = feature['place_name']?.toString() ?? '';
    final text = feature['text']?.toString() ?? '';
    final properties = feature['properties'] as Map<String, dynamic>? ?? {};

    String? street = properties['address']?.toString();
    String? suburb;
    String? city;
    String? state;
    String? postcode;

    final context = (feature['context'] as List<dynamic>?) ?? [];
    for (final c in context) {
      if (c is Map<String, dynamic>) {
        final id = c['id']?.toString() ?? '';
        if (id.startsWith('neighborhood') || id.startsWith('locality')) {
          suburb ??= c['text']?.toString();
        } else if (id.startsWith('place') || id.startsWith('district')) {
          city ??= c['text']?.toString();
        } else if (id.startsWith('region')) {
          state = c['text']?.toString();
        } else if (id.startsWith('postcode')) {
          postcode = c['text']?.toString();
        }
      }
    }

    final placeType = (feature['place_type'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
    if (placeType.contains('address') && street == null) {
      street = text;
    }

    return LocationSearchResult(
      displayName: placeName.isNotEmpty ? placeName : text,
      shortName: text.isNotEmpty ? text : placeName,
      latitude: lat,
      longitude: lng,
      street: street,
      suburb: suburb,
      city: city,
      state: state,
      postcode: postcode,
      country: 'India',
    );
  }
}
