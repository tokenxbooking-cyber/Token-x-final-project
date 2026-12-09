import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/data/services_data.dart';
import 'package:mobile/models/provider_model.dart';
import 'package:mobile/screens/browse_categories_screen.dart';
import 'package:mobile/screens/search_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AppServicesData category rules', () {
    test('marks home-visit healthcare services as coming soon and inactive', () {
      final allServices = AppServicesData.allServices;

      final homeVisitDoctor =
          allServices.firstWhere((s) => s.id == 'srv_doctor_home');
      final nurseAtHome =
          allServices.firstWhere((s) => s.id == 'srv_nurse_home');

      expect(homeVisitDoctor.title, 'Home Visit By Doctor');
      expect(homeVisitDoctor.isComingSoon, isTrue);
      expect(
        AppServicesData.isCategoryOrServiceActive(homeVisitDoctor.title),
        isFalse,
      );

      expect(nurseAtHome.title, 'Nurse At Home');
      expect(nurseAtHome.isComingSoon, isTrue);
      expect(
        AppServicesData.isCategoryOrServiceActive(nurseAtHome.title),
        isFalse,
      );

      for (final service in allServices) {
        final lower = service.title.toLowerCase();
        if (lower.contains('home')) {
          expect(service.isComingSoon, isTrue,
              reason: '${service.title} should be marked coming soon');
          expect(
            AppServicesData.isCategoryOrServiceActive(service.title),
            isFalse,
            reason: '${service.title} should not be active for booking yet',
          );
        }
      }
    });

    test('removes Salon At Home, GF/BF Rental, and VIP Instant OPD options',
        () {
      final allTitles = AppServicesData.allServiceNames;
      final subDescriptions = AppServicesData.categories
          .expand((c) => c.subCategories)
          .map((s) => '${s.name} ${s.description}')
          .toList();

      expect(allTitles, contains('Salon Booking'));
      expect(allTitles, contains('Doctor OPD Bookings'));
      expect(allTitles, contains('Medical tests / lab tests'));

      for (final title in allTitles) {
        final lower = title.toLowerCase();
        expect(lower, isNot(contains('salon at home')));
        expect(lower, isNot(contains('gf')));
        expect(lower, isNot(contains('bf')));
        expect(lower, isNot(contains('vip')));
      }

      for (final text in subDescriptions) {
        expect(text.toLowerCase(), isNot(contains('vip opd')));
        expect(text.toLowerCase(), isNot(contains('gf')));
      }

      expect(
        AppServicesData.isCategoryOrServiceActive('Salon Booking'),
        isTrue,
      );
      expect(
        AppServicesData.isCategoryOrServiceActive('Doctor OPD Bookings'),
        isTrue,
      );
    });
  });

  testWidgets(
      'BrowseCategoriesScreen shows Coming Soon for home services and hides removed items',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const MaterialApp(
        home: BrowseCategoriesScreen(),
      ),
    );
    await tester.pump();

    // Removed offerings must not appear anywhere on Browse Categories
    expect(find.text('GF / BF Rental Booking'), findsNothing);
    expect(find.text('VIP Instant OPD Bookings'), findsNothing);
    expect(find.text('Tests & VIP OPD'), findsNothing);
    expect(find.text('Salon At Home / Salon Booking'), findsNothing);
    expect(find.text('Salon At Home'), findsNothing);

    // Retained offerings appear accurately
    expect(find.text('Salon Booking'), findsOneWidget);
    expect(find.text('Doctor OPD Bookings'), findsOneWidget);
    expect(find.text('Home Visit By Doctor'), findsOneWidget);
    expect(find.text('Nurse At Home'), findsOneWidget);

    // Verify expected count of Coming Soon pills across all inactive services
    final expectedComingSoonCount = AppServicesData.allServices
        .where((s) =>
            s.isComingSoon ||
            !AppServicesData.isCategoryOrServiceActive(s.title))
        .length;
    expect(find.text('Coming Soon'), findsNWidgets(expectedComingSoonCount));

    // Tapping Home Visit By Doctor must open Coming Soon dialog
    final homeDoctorFinder = find.text('Home Visit By Doctor');
    await tester.ensureVisible(homeDoctorFinder);
    await tester.tap(homeDoctorFinder);
    await tester.pumpAndSettle();

    expect(find.text('Coming Soon! 🚀'), findsOneWidget);
    expect(find.textContaining('Home Visit By Doctor'), findsWidgets);
    await tester.tap(find.text('Got It'));
    await tester.pumpAndSettle();

    // Tapping Nurse At Home must open Coming Soon dialog
    final nurseFinder = find.text('Nurse At Home');
    await tester.ensureVisible(nurseFinder);
    await tester.tap(nurseFinder);
    await tester.pumpAndSettle();

    expect(find.text('Coming Soon! 🚀'), findsOneWidget);
    expect(find.textContaining('Nurse At Home'), findsWidgets);
    await tester.tap(find.text('Got It'));
    await tester.pumpAndSettle();
  });

  group('BrowseCategoriesScreen real provider navigation (no demo profiles)',
      () {
    final registeredProviders = [
      const ProviderModel(
        id: 'prov-elec-1',
        businessName: 'Manas Sharma Electrician',
        category: 'Electrician',
        phone: '+91 9876543210',
        city: 'Raipur',
        address: 'Raipur, Chhattisgarh',
        latitude: 21.2514,
        longitude: 81.6296,
        isActive: true,
        isVerified: true,
        rating: 4.5,
      ),
      const ProviderModel(
        id: 'prov-salon-1',
        businessName: 'Swati Salon',
        category: 'Salon / Spa',
        phone: '+91 9876543211',
        city: 'Raipur',
        address: 'Raipur, Chhattisgarh',
        latitude: 21.2520,
        longitude: 81.6300,
        isActive: true,
        isVerified: true,
        hourlyRate: 500,
        rating: 5.0,
      ),
    ];

    testWidgets(
        'Doctor OPD Bookings opens real SearchScreen with zero demo profiles and allows viewing all listed providers',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: BrowseCategoriesScreen(
            providersLoader: () async => registeredProviders,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Doctor OPD Bookings'));
      await tester.pumpAndSettle();

      expect(find.byType(SearchScreen), findsOneWidget);
      // Never renders hardcoded demo profile
      expect(find.text('City General Hospital'), findsNothing);
      expect(find.text('Schedule Advance Slot'), findsNothing);

      expect(
        find.text('No registered providers in Healthcare Services yet'),
        findsOneWidget,
      );
      expect(find.text('Show All Listed Providers (2)'), findsOneWidget);

      await tester.tap(find.text('Show All Listed Providers (2)'));
      await tester.pumpAndSettle();

      expect(find.text('Manas Sharma Electrician'), findsOneWidget);
      expect(find.text('Swati Salon'), findsOneWidget);
    });

    testWidgets(
        'Salon Booking opens real SearchScreen filtered to registered salons without demo Style Studio',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: BrowseCategoriesScreen(
            providersLoader: () async => registeredProviders,
          ),
        ),
      );
      await tester.pump();

      final salonFinder = find.text('Salon Booking');
      await tester.ensureVisible(salonFinder);
      await tester.tap(salonFinder);
      await tester.pumpAndSettle();

      expect(find.byType(SearchScreen), findsOneWidget);
      expect(find.text('Style Studio'), findsNothing);
      expect(find.text('Swati Salon'), findsOneWidget);
      expect(find.text('Manas Sharma Electrician'), findsNothing);
    });
  });
}
