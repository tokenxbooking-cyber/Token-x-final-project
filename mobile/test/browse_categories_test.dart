import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/data/services_data.dart';
import 'package:mobile/screens/browse_categories_screen.dart';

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
}
