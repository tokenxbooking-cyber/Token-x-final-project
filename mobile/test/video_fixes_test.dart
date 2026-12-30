import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/globals.dart';
import 'package:mobile/models/provider_model.dart';
import 'package:mobile/screens/booking_confirmation_screen.dart';
import 'package:mobile/screens/live_queue_tracking_screen.dart';
import 'package:mobile/screens/payment_screen.dart';
import 'package:mobile/screens/provider_membership_details_screen.dart';
import 'package:mobile/screens/search_screen.dart';
import 'package:mobile/screens/service_selection_screen.dart';
import 'package:mobile/services/insforge_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProviderModel _provider({
  required String id,
  required String name,
  required bool isActive,
  bool isOpen = false,
}) {
  return ProviderModel(
    id: id,
    businessName: name,
    category: 'Clinic / Doctor',
    phone: '9999999999',
    address: 'MG Road',
    city: 'Raipur',
    latitude: activeSearchLat,
    longitude: activeSearchLng,
    isActive: isActive,
    isVerified: isActive,
    isOpen: isOpen,
    tokensAvailable: isActive,
    services: const [
      {'name': 'Consultation', 'fee': 300, 'duration': 30, 'is_available': true},
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await clearProviderMembershipState();
    activeSearchLat = 21.2514;
    activeSearchLng = 81.6296;
  });

  group('Unpaid provider visibility & booking guards', () {
    test('ProviderRepository.isLiveProvider only accepts is_active == true', () {
      expect(ProviderRepository.isLiveProvider({'is_active': true}), isTrue);
      expect(ProviderRepository.isLiveProvider({'is_active': false}), isFalse);
      expect(ProviderRepository.isLiveProvider({'is_active': null}), isFalse);
      expect(ProviderRepository.isLiveProvider({}), isFalse);
    });

    testWidgets('SearchScreen hides unpaid/inactive providers from customers',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SearchScreen(
            providersLoader: () async => [
              _provider(
                id: 'live-1',
                name: 'Live Clinic',
                isActive: true,
                isOpen: true,
              ),
              _provider(
                id: 'unpaid-1',
                name: 'Unpaid Draft Clinic',
                isActive: false,
                isOpen: false,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Live Clinic'), findsOneWidget);
      expect(find.text('Unpaid Draft Clinic'), findsNothing);
    });

    testWidgets('ServiceSelectionScreen disables booking for unpaid/inactive provider',
        (tester) async {
      final inactiveProvider = _provider(
        id: 'unpaid-2',
        name: 'Sharma Dental Clinic',
        isActive: false,
        isOpen: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ServiceSelectionScreen(provider: inactiveProvider),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Currently Not Accepting Bookings'), findsOneWidget);
      final btn = tester.widget<ElevatedButton>(
        find.ancestor(
          of: find.text('Currently Not Accepting Bookings'),
          matching: find.byType(ElevatedButton),
        ),
      );
      expect(btn.onPressed, isNull);
    });
  });

  group('Checkout UI branding cleanup', () {
    testWidgets('BookingConfirmationScreen shows Checkout with no Razorpay text or shield icon',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: BookingConfirmationScreen(
            providerId: 'live-1',
            providerName: 'Live Clinic',
            serviceName: 'Dental Checkup',
            serviceFee: 300,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Checkout'), findsOneWidget);
      expect(find.textContaining('Razorpay'), findsNothing);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('No-cancellation policy on LiveQueueTrackingScreen', () {
    testWidgets('hides Cancel Booking button and displays auto-postpone policy',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: LiveQueueTrackingScreen(
            providerName: 'Live Clinic',
            serviceName: 'Dental Checkup',
            tokenNumber: 1,
            tokenDisplay: 'LC-001',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Cancel Booking'), findsNothing);
      expect(
        find.textContaining('No cancellations permitted'),
        findsOneWidget,
      );
    });
  });

  group('Promo auto-validate when tapping Pay without tapping Apply', () {
    testWidgets('PaymentScreen blocks invalid promo typed without Apply',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PaymentScreen(
            providerId: 'live-1',
            providerName: 'Live Clinic',
            serviceName: 'Consultation',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'freeforyou');
      await tester.tap(find.text('Pay ₹20'));
      await tester.pump();

      expect(find.textContaining('CAPITAL letters'), findsOneWidget);
      expect(find.text('Opening Checkout...'), findsNothing);
    });

    testWidgets('ProviderMembershipDetailsScreen blocks invalid promo typed without Apply',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ProviderMembershipDetailsScreen(
            providerId: 'prov-1',
            businessName: 'Live Clinic',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'FREEFORYOU ');
      await tester.tap(find.textContaining('Unlock Store'));
      await tester.pump();

      expect(find.textContaining('Spaces are not allowed'), findsOneWidget);
    });
  });
}
