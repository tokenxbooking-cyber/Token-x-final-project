import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/data/services_data.dart';
import 'package:mobile/models/provider_model.dart';
import 'package:mobile/screens/service_selection_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('ServiceSelectionScreen booking date restrictions', () {
    test(
        'buildAllowedBookingDates returns strictly 3 days: Today, Tomorrow, and Day After Tomorrow',
        () {
      final anchor = DateTime(2026, 12, 9);
      final dates = ServiceSelectionScreen.buildAllowedBookingDates(anchor);

      expect(dates, hasLength(3));
      expect(dates[0]['label'], 'Today');
      expect(dates[0]['shortDate'], '9 Dec');
      expect(dates[1]['label'], 'Tomorrow');
      expect(dates[1]['shortDate'], '10 Dec');
      expect(dates[2]['label'], 'Day After');
      expect(dates[2]['fullLabel'], 'Day After Tomorrow');
      expect(dates[2]['shortDate'], '11 Dec');
    });

    testWidgets(
        'renders only Next 3 days only dates and displays per-service pricing',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const provider = ProviderModel(
        id: 'prov-salon-99',
        businessName: 'Swati Salon',
        category: 'Salon / Spa',
        phone: '+91 9876543211',
        city: 'Raipur',
        address: 'Shankar Nagar, Raipur',
        isActive: true,
        isVerified: true,
        isOpen: true,
        hourlyRate: 300,
        services: [
          {
            'id': 's1',
            'name': 'Royal Haircut',
            'fee': 300,
            'price': 300,
            'duration': 30,
            'is_available': true,
          },
          {
            'id': 's2',
            'name': 'Bridal Makeup',
            'fee': 1500,
            'price': 1500,
            'duration': 60,
            'is_available': true,
          },
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ServiceSelectionScreen(
            provider: provider,
            selectedService: ServiceItemModel(
              id: provider.id,
              title: provider.category,
              providerName: provider.businessName,
              startingPrice: 300,
              price: 300,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Next 3 days only'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Day After'), findsOneWidget);

      // Verify both distinct service fees show up cleanly
      expect(find.text('Royal Haircut'), findsOneWidget);
      expect(find.text('₹300'), findsOneWidget);
      expect(find.text('Bridal Makeup'), findsOneWidget);
      expect(find.text('₹1500'), findsOneWidget);
    });
  });
}
