import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/globals.dart';
import 'package:mobile/screens/payment_screen.dart';
import 'package:mobile/screens/provider_membership_details_screen.dart';
import 'package:mobile/widgets/provider_membership_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    isProviderMembershipPaid = false;
    providerMembershipExpiryDate = null;
    providerMembershipPurchasedDate = null;
    providerMembershipHistory = [];
  });

  group('Provider Annual Membership & Store-Lock Rules', () {
    test('expired or unpaid membership strictly reports inactive', () {
      isProviderMembershipPaid = true;
      providerMembershipExpiryDate =
          DateTime.now().subtract(const Duration(minutes: 1));
      expect(isProviderMembershipActive, isFalse);

      providerMembershipExpiryDate = null;
      expect(isProviderMembershipActive, isFalse);

      isProviderMembershipPaid = true;
      providerMembershipExpiryDate =
          DateTime.now().add(const Duration(days: 365));
      expect(isProviderMembershipActive, isTrue);

      isProviderMembershipPaid = false;
      expect(isProviderMembershipActive, isFalse);
    });

    testWidgets(
        'ProviderMembershipCard hides Days Remaining and exposes More navigation button',
        (tester) async {
      bool tappedMore = false;
      final expired = DateTime(2026, 12, 14, 17, 2);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProviderMembershipCard(
              isActive: false,
              planName: 'TokenX Pro Partner',
              annualFee: 99,
              expiryDate: expired,
              onMore: () => tappedMore = true,
              onManageOrRenew: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TokenX Pro Partner'), findsOneWidget);
      expect(find.text('EXPIRED'), findsOneWidget);
      expect(find.text('1 Year (₹99/yr)'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
      expect(find.textContaining('Days Remaining'), findsNothing);
      expect(find.text('0 Days'), findsNothing);
      expect(find.textContaining('Active (30 Days)'), findsNothing);

      await tester.tap(find.text('More'));
      await tester.pump();
      expect(tappedMore, isTrue);
    });

    testWidgets(
        'ProviderMembershipDetailsScreen renders card on top with date, time, gateway, and history',
        (tester) async {
      final purchased = DateTime(2026, 12, 14, 10, 30);
      final expiry = DateTime(2027, 12, 14, 10, 30);
      isProviderMembershipPaid = true;
      providerMembershipPurchasedDate = purchased;
      providerMembershipExpiryDate = expiry;
      providerMembershipHistory = [
        {
          'id': 'MEM-1',
          'plan': 'TokenX Pro Partner',
          'amount': 99.0,
          'purchased_at': purchased.toIso8601String(),
          'valid_from': purchased.toIso8601String(),
          'valid_until': expiry.toIso8601String(),
          'status': 'ACTIVE',
          'payment_method': 'Razorpay (Token-X)',
          'transaction_ref': 'pay_live_99_tokenx',
        },
      ];

      await tester.pumpWidget(
        const MaterialApp(
          home: ProviderMembershipDetailsScreen(
            providerId: 'prov-1',
            businessName: 'Manas Sharma Salon',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Membership Details'), findsOneWidget);
      expect(find.text('TokenX Pro Partner'), findsWidgets);
      expect(find.text('ACTIVE'), findsWidgets);
      expect(find.text('Subscription Summary'), findsOneWidget);
      expect(find.text('Activated Date & Time'), findsOneWidget);
      expect(find.text('Valid Until Date & Time'), findsOneWidget);
      expect(find.text('Razorpay (Token-X)'), findsOneWidget);
      expect(find.text('pay_live_99_tokenx'), findsOneWidget);
      expect(find.text('Manas Sharma Salon'), findsOneWidget);
      expect(find.textContaining('Days Remaining'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Clean Checkout PaymentScreen verification', () {
    testWidgets(
        'PaymentScreen renders clean Checkout UI with no Razorpay label, shield icon, or Flutter UPI intent UI',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PaymentScreen(
            providerId: 'prov-1',
            providerName: 'Test Clinic',
            serviceName: 'General Consultation',
            payableAmount: 20.0,
            baseFee: 500.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Payment'), findsOneWidget);
      expect(find.text('Checkout'), findsOneWidget);
      expect(find.text('Pay ₹20'), findsOneWidget);
      expect(find.text('Secured Checkout'), findsOneWidget);
      expect(find.textContaining('Razorpay'), findsNothing);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
      expect(find.text('UPI Payment'), findsNothing);
      expect(find.text('Or Select Installed UPI App to Pay'), findsNothing);
      expect(find.text('No UPI Apps Found'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
