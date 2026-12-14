import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/screens/booking_detail_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('BookingDetailScreen privacy & overflow hardening', () {
    testWidgets(
        'hides provider phone and Chat button and wraps long service names cleanly without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(720, 1520);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final booking = <String, dynamic>{
        'id': 'ad5fa2ec-1234-4567-8901-abcdef123456',
        'token_number': 1,
        'token_display': 'SWS-001',
        'service':
            'Salon / Spa Consultation & Service, Haircut, Bridal Makeup & Styling',
        'status': 'postponed',
        'fee_paid': 20.0,
        'queue_date': '2026-12-14',
        'notes': 'Slot: 10:30 AM | Razorpay Txn: pay_live_001',
        'providers': {
          'id': 'prov-1',
          'business_name': 'swati salon',
          'category': 'Salon / Spa',
          'phone': '+916267824420',
          'address': 'Sh8, Manendragarh, 497442, India',
        },
      };

      await tester.pumpWidget(
        MaterialApp(
          home: BookingDetailScreen(
            booking: booking,
            initialStatus: 'postponed',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Zero RenderFlex / overflow errors
      expect(tester.takeException(), isNull);

      // Provider details shown cleanly without phone number or Chat button
      expect(find.text('swati salon'), findsNWidgets(2));
      expect(find.text('Sh8, Manendragarh, 497442, India'), findsOneWidget);
      expect(find.text('+916267824420'), findsNothing);
      expect(find.text('Chat'), findsNothing);

      // Long multi-service text appears cleanly inside Booked Services card
      expect(find.text('Booked Services'), findsOneWidget);
      expect(
        find.text(
          'Salon / Spa Consultation & Service, Haircut, Bridal Makeup & Styling',
        ),
        findsOneWidget,
      );
      expect(find.text('₹20.00 (Paid via Razorpay)'), findsOneWidget);
    });
  });
}
