import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/provider_model.dart';
import 'package:mobile/services/map_config.dart';

ProviderModel _makeProvider({
  required String id,
  required String businessName,
  required String category,
  String city = 'Raipur',
  String address = 'Main Road',
  bool isActive = true,
  bool isVerified = true,
  bool isOpen = false,
  bool tokensAvailable = true,
  List<dynamic>? services,
}) {
  return ProviderModel(
    id: id,
    businessName: businessName,
    category: category,
    phone: '9999999999',
    address: address,
    latitude: 21.2514,
    longitude: 81.6296,
    isActive: isActive,
    isVerified: isVerified,
    city: city,
    isOpen: isOpen,
    tokensAvailable: tokensAvailable,
    services: services,
  );
}

void main() {
  group('Map category marker styles', () {
    test('every category color is unique and distinct from current location blue', () {
      final colors = kMapCategoryLegend.map((s) => s.color).toSet();
      final hexes = kMapCategoryLegend.map((s) => s.hexColor).toSet();

      expect(colors.length, kMapCategoryLegend.length);
      expect(hexes.length, kMapCategoryLegend.length);
      expect(colors.contains(kCurrentLocationMarkerColor), isFalse);
      expect(hexes.contains(kCurrentLocationMarkerHex), isFalse);
    });

    test('categoryStyleFor maps registered platform categories to expected colors', () {
      expect(categoryStyleFor('Hospital'), kHospitalCategoryStyle);
      expect(categoryStyleFor('Clinic / Doctor'), kClinicCategoryStyle);
      expect(categoryStyleFor('Salon / Spa'), kSalonCategoryStyle);
      expect(categoryStyleFor('Diagnostic Lab'), kDiagnosticsCategoryStyle);
      expect(categoryStyleFor('Diagnostics'), kDiagnosticsCategoryStyle);
      expect(categoryStyleFor('Electrician'), kTradeCategoryStyle);
      expect(categoryStyleFor('Plumber & Repair'), kTradeCategoryStyle);
      expect(categoryStyleFor('General Store'), kOtherCategoryStyle);
    });
  });

  group('providerMatchesMapFilter', () {
    final salon = _makeProvider(
      id: 'salon-1',
      businessName: 'swati salon',
      category: 'Salon / Spa',
      city: 'Manendragarh',
      isActive: false,
      isOpen: false,
      tokensAvailable: false,
    );
    final clinic = _makeProvider(
      id: 'clinic-1',
      businessName: 'Care Clinic',
      category: 'Clinic / Doctor',
      isOpen: true,
      tokensAvailable: true,
    );
    final lab = _makeProvider(
      id: 'lab-1',
      businessName: 'Metro Pathology',
      category: 'Diagnostic Lab',
      isOpen: true,
      tokensAvailable: false,
    );
    final hospital = _makeProvider(
      id: 'hosp-1',
      businessName: 'City Hospital',
      category: 'Hospital',
    );
    final electrician = _makeProvider(
      id: 'elec-1',
      businessName: 'Manas Sharma',
      category: 'Electrician',
    );

    test('matches chip filters to canonical DB categories and availability', () {
      expect(providerMatchesMapFilter(salon, 'All'), isTrue);
      expect(providerMatchesMapFilter(electrician, 'All'), isTrue);

      expect(providerMatchesMapFilter(salon, 'Salon'), isTrue);
      expect(providerMatchesMapFilter(clinic, 'Salon'), isFalse);

      expect(providerMatchesMapFilter(clinic, 'Clinic'), isTrue);
      expect(providerMatchesMapFilter(hospital, 'Clinic'), isFalse);

      expect(providerMatchesMapFilter(lab, 'Diagnostics'), isTrue);
      expect(providerMatchesMapFilter(hospital, 'Hospital'), isTrue);

      expect(providerMatchesMapFilter(clinic, 'Open Now'), isTrue);
      expect(providerMatchesMapFilter(salon, 'Open Now'), isFalse);

      expect(providerMatchesMapFilter(clinic, 'Tokens Available'), isTrue);
      expect(providerMatchesMapFilter(lab, 'Tokens Available'), isFalse);
    });
  });

  group('searchRegisteredProviders', () {
    final swatiSalon = _makeProvider(
      id: '6d194c78-9dc6-4846-b5bc-e16ec508e58e',
      businessName: 'swati salon',
      category: 'Salon / Spa',
      city: 'Manendragarh',
      address: 'Sh8, Manendragarh, 497442, India',
      isActive: false,
      services: const [
        {'name': 'Haircut', 'price': 150},
      ],
    );
    final manasElectrician = _makeProvider(
      id: 'ed342ec7-4629-44fd-934e-1295d79df14e',
      businessName: 'Manas Sharma',
      category: 'Electrician',
      city: 'raipur',
      address: '12 sajan nagar',
      services: const [
        {'name': 'Wiring Check', 'price': 200},
      ],
    );
    final citySalon = _makeProvider(
      id: 'city-salon',
      businessName: 'Royal Swati Beauty Hub',
      category: 'Salon / Spa',
      city: 'Bilaspur',
      address: 'Link Road',
    );

    final all = [manasElectrician, citySalon, swatiSalon];

    test('returns all providers when query is blank', () {
      expect(searchRegisteredProviders(all, ''), equals(all));
      expect(searchRegisteredProviders(all, '   '), equals(all));
    });

    test('matches registered providers case-insensitively and ranks prefix first', () {
      final partial = searchRegisteredProviders(all, 'sw');
      expect(partial.map((p) => p.id).toList(), [
        swatiSalon.id,
        citySalon.id,
      ]);

      final exactCaseDiff = searchRegisteredProviders(all, 'Swati salon');
      expect(exactCaseDiff.single.id, swatiSalon.id);

      final manas = searchRegisteredProviders(all, 'manas');
      expect(manas.single.id, manasElectrician.id);
    });

    test('matches providers by service title, category, city, and address', () {
      expect(
        searchRegisteredProviders(all, 'Haircut').single.id,
        swatiSalon.id,
      );
      expect(
        searchRegisteredProviders(all, 'Electrician').single.id,
        manasElectrician.id,
      );
      expect(
        searchRegisteredProviders(all, 'Manendragarh').single.id,
        swatiSalon.id,
      );
      expect(
        searchRegisteredProviders(all, 'sajan nagar').single.id,
        manasElectrician.id,
      );
    });
  });

  group('MapAutoReloadTracker', () {
    const styles = [
      'https://tiles.openfreemap.org/styles/liberty',
      'https://tiles.openfreemap.org/styles/bright',
      'https://tiles.openfreemap.org/styles/positron',
    ];

    test('retries current style first, then cycles fallback styles up to maxAttempts', () {
      final tracker = MapAutoReloadTracker(maxAttempts: 2);
      expect(tracker.canAutoReload, isTrue);

      final first = tracker.consumeNextStyle(
        styles,
        currentStyleUrl: styles[0],
        switchStyle: false,
      );
      expect(first, styles[0]);
      expect(tracker.attempts, 1);
      expect(tracker.canAutoReload, isTrue);

      final second = tracker.consumeNextStyle(
        styles,
        currentStyleUrl: styles[0],
        switchStyle: true,
      );
      expect(second, styles[1]);
      expect(tracker.attempts, 2);
      expect(tracker.canAutoReload, isFalse);

      final third = tracker.consumeNextStyle(
        styles,
        currentStyleUrl: styles[1],
        switchStyle: true,
      );
      expect(third, isNull);
    });

    test('reset restores retry budget after successful render', () {
      final tracker = MapAutoReloadTracker(maxAttempts: 2);
      tracker.consumeNextStyle(styles, currentStyleUrl: styles[0], switchStyle: true);
      tracker.consumeNextStyle(styles, currentStyleUrl: styles[1], switchStyle: true);
      expect(tracker.canAutoReload, isFalse);

      tracker.reset();
      expect(tracker.attempts, 0);
      expect(tracker.canAutoReload, isTrue);
    });
  });

  group('buildGoogleMapsDirectionsUri', () {
    test('builds full Google Maps directions URL with origin and destination coords', () {
      final uri = buildGoogleMapsDirectionsUri(
        originLat: 21.2514,
        originLng: 81.6296,
        destLat: 21.1938,
        destLng: 81.3509,
        destAddress: 'Apex Clinic, Bhilai',
      );

      expect(uri, isNotNull);
      expect(uri!.scheme, 'https');
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/dir/');
      expect(uri.queryParameters['api'], '1');
      expect(uri.queryParameters['origin'], '21.251400,81.629600');
      expect(uri.queryParameters['destination'], '21.193800,81.350900');
      expect(uri.queryParameters['travelmode'], 'driving');
    });

    test('omits origin when user location is unavailable so Google Maps uses GPS', () {
      final uri = buildGoogleMapsDirectionsUri(
        destLat: 21.1938,
        destLng: 81.3509,
      );

      expect(uri, isNotNull);
      expect(uri!.queryParameters.containsKey('origin'), isFalse);
      expect(uri.queryParameters['destination'], '21.193800,81.350900');
    });

    test('falls back to address when destination coordinates are absent', () {
      final uri = buildGoogleMapsDirectionsUri(
        originLat: 21.2514,
        originLng: 81.6296,
        destAddress: '  City Care Clinic, Shankar Nagar, Raipur  ',
      );

      expect(uri, isNotNull);
      expect(
        uri!.queryParameters['destination'],
        'City Care Clinic, Shankar Nagar, Raipur',
      );
    });

    test('returns null when neither destination coords nor address are present', () {
      expect(
        buildGoogleMapsDirectionsUri(originLat: 21.2514, originLng: 81.6296),
        isNull,
      );
      expect(
        buildGoogleMapsDirectionsUri(destAddress: '   '),
        isNull,
      );
    });
  });
}
