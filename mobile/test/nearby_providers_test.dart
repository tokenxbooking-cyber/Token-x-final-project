import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/location_search_result.dart';
import 'package:mobile/models/provider_model.dart';
import 'package:mobile/services/address_suggestions_service.dart';
import 'package:mobile/services/map_config.dart';

ProviderModel _makeProvider({
  required String id,
  required String name,
  double? lat,
  double? lng,
}) {
  return ProviderModel.fromJson({
    'id': id,
    'business_name': name,
    'category': 'Healthcare Services',
    'phone': '9999999999',
    'address': name,
    'latitude': lat,
    'longitude': lng,
    'is_active': true,
    'is_verified': true,
    'rating': 4.8,
  });
}

void main() {
  group('AddressSuggestionsService.filterAndSortProviders', () {
    // Origin: Raipur City Centre (21.2514, 81.6296)
    const originLat = 21.2514;
    const originLng = 81.6296;

    test('returns only providers within 15 km sorted nearest-first', () {
      final providers = [
        _makeProvider(id: 'far', name: 'Bhilai Clinic (~32 km)', lat: 21.1938, lng: 81.3509),
        _makeProvider(id: 'mid', name: 'Tatibandh (~5 km)', lat: 21.2568, lng: 81.5790),
        _makeProvider(id: 'near', name: 'Civil Lines (~1.8 km)', lat: 21.2421, lng: 81.6441),
      ];

      final res = AddressSuggestionsService.instance.filterAndSortProviders(
        providers,
        userLat: originLat,
        userLon: originLng,
        radiusKm: 15.0,
      );

      expect(res.usedFallbackBeyondRadius, isFalse);
      expect(res.entries.map((e) => e.provider.id).toList(), ['near', 'mid']);
      expect(res.entries.first.distanceKm!, lessThan(res.entries.last.distanceKm!));
    });

    test('falls back to further providers sorted by distance when none within 15 km', () {
      final providers = [
        _makeProvider(id: 'bilaspur', name: 'Bilaspur (~110 km)', lat: 22.0797, lng: 82.1409),
        _makeProvider(id: 'bhilai', name: 'Bhilai (~32 km)', lat: 21.1938, lng: 81.3509),
      ];

      final res = AddressSuggestionsService.instance.filterAndSortProviders(
        providers,
        userLat: originLat,
        userLon: originLng,
        radiusKm: 15.0,
      );

      expect(res.usedFallbackBeyondRadius, isTrue);
      expect(res.entries.map((e) => e.provider.id).toList(), ['bhilai', 'bilaspur']);
    });
  });

  group('LocationSearchResult.fromNominatim', () {
    test('extracts street, suburb, city, state and postcode', () {
      final res = LocationSearchResult.fromNominatim({
        'name': 'Shankar Nagar Main Road',
        'display_name': 'Shankar Nagar Main Road, Shankar Nagar, Raipur, Chhattisgarh, 492007, India',
        'lat': '21.2535',
        'lon': '81.6531',
        'address': {
          'road': 'Shankar Nagar Main Road',
          'suburb': 'Shankar Nagar',
          'city': 'Raipur',
          'state': 'Chhattisgarh',
          'postcode': '492007',
          'country': 'India',
        },
      });

      expect(res.street, 'Shankar Nagar Main Road');
      expect(res.suburb, 'Shankar Nagar');
      expect(res.city, 'Raipur');
      expect(res.state, 'Chhattisgarh');
      expect(res.postcode, '492007');
      expect(res.formattedStreet, 'Shankar Nagar Main Road, Shankar Nagar');
    });
  });

  group('Chhattisgarh Statewide Coverage Tests', () {
    test('kAllCities contains major Chhattisgarh cities and targets Chhattisgarh state', () {
      expect(kTargetState, 'Chhattisgarh');
      final cityNames = kAllCities.map((c) => c.name).toList();
      expect(cityNames, contains('Raipur'));
      expect(cityNames, contains('Bhilai - Durg'));
      expect(cityNames, contains('Bilaspur'));
      expect(cityNames, contains('Korba'));
      expect(cityNames, contains('Rajnandgaon'));
      expect(cityNames, contains('Jagdalpur (Bastar)'));
      for (final city in kAllCities) {
        expect(city.state, 'Chhattisgarh');
      }
    });

    test('AddressSuggestionsService finds presets across Chhattisgarh cities', () async {
      final resultsBhilai = await AddressSuggestionsService.instance.search('Bhilai');
      expect(resultsBhilai.any((r) => r.city == 'Bhilai' || r.displayName.contains('Bhilai')), isTrue);

      final resultsBilaspur = await AddressSuggestionsService.instance.search('Bilaspur');
      expect(resultsBilaspur.any((r) => r.city == 'Bilaspur' || r.displayName.contains('Bilaspur')), isTrue);
    });
  });
}

