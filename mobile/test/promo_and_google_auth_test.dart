import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mobile/globals.dart';
import 'package:mobile/screens/payment_screen.dart';
import 'package:mobile/screens/provider_membership_details_screen.dart';
import 'package:mobile/services/auth_service.dart';
import 'package:mobile/services/crash_shield_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await clearProviderMembershipState();
  });

  group('Strict FREEFORYOU promo code rules', () {
    test('accepts exact uppercase no-space FREEFORYOU for both ₹99/yr and ₹20', () {
      expect(isValidBookingFreePromoCode('FREEFORYOU'), isTrue);
      expect(resolveProviderPromoDurationDays('FREEFORYOU'), 365);
      expect(promoDurationLabel(365), '1 Year Free');

      // Legacy FIRST20 remains valid for 30-day provider trial only, not ₹20 bookings.
      expect(resolveProviderPromoDurationDays('FIRST20'), 30);
      expect(promoDurationLabel(30), '1 Month Free');
      expect(isValidBookingFreePromoCode('FIRST20'), isFalse);
    });

    test('rejects lowercase, mixed case, leading/trailing/internal spaces without leaking code', () {
      final invalidCases = <String, String>{
        '': 'Please enter',
        'freeforyou': 'CAPITAL letters',
        'FreeForYou': 'CAPITAL letters',
        ' FREEFORYOU': 'Spaces are not allowed',
        'FREEFORYOU ': 'Spaces are not allowed',
        'FREE FOR YOU': 'Spaces are not allowed',
        'WRONGCODE': 'Invalid promo code',
      };

      for (final entry in invalidCases.entries) {
        expect(isValidBookingFreePromoCode(entry.key), isFalse, reason: entry.key);
        expect(resolveProviderPromoDurationDays(entry.key), isNull, reason: entry.key);
        final msg = promoValidationErrorMessage(entry.key);
        expect(msg, contains(entry.value), reason: entry.key);
        expect(msg.contains('FREEFORYOU'), isFalse, reason: 'Must not leak promo code');
      }
    });

    testWidgets('PaymentScreen strictly validates FREEFORYOU and toggles ₹20 <-> ₹0 cleanly',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: PaymentScreen(
            baseFee: 300.0,
            payableAmount: kCustomerTokenFee,
            providerId: 'prov-test-1',
            providerName: 'Test Clinic',
            serviceName: 'Consultation',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('₹20.00'), findsOneWidget);
      expect(find.text('Pay ₹20 via Razorpay (Token-X)'), findsOneWidget);

      // Lowercase must be rejected
      await tester.enterText(find.byType(TextField), 'freeforyou');
      await tester.tap(find.text('Apply'));
      await tester.pump();
      expect(find.textContaining('CAPITAL letters'), findsOneWidget);
      expect(find.text('₹0.00 (FREE)'), findsNothing);

      // Trailing space must be rejected
      await tester.enterText(find.byType(TextField), 'FREEFORYOU ');
      await tester.tap(find.text('Apply'));
      await tester.pump();
      expect(find.textContaining('Spaces are not allowed'), findsOneWidget);
      expect(find.text('₹0.00 (FREE)'), findsNothing);

      // Exact FREEFORYOU waives ₹20 fee cleanly
      await tester.enterText(find.byType(TextField), 'FREEFORYOU');
      await tester.tap(find.text('Apply'));
      await tester.pump();
      expect(find.text('₹0.00 (FREE)'), findsOneWidget);
      expect(find.text('Confirm Free Token (₹0)'), findsOneWidget);

      // Removing restores ₹20 Razorpay checkout
      await tester.tap(find.byTooltip('Remove promo code'));
      await tester.pump();
      expect(find.text('₹20.00'), findsOneWidget);
      expect(find.text('Pay ₹20 via Razorpay (Token-X)'), findsOneWidget);
    });

    testWidgets('ProviderMembershipDetailsScreen accepts exact FREEFORYOU for 1 Year Free',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ProviderMembershipDetailsScreen(
            providerId: 'prov-test-99',
            businessName: 'Test Salon',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'FREE FOR YOU');
      await tester.tap(find.text('Apply'));
      await tester.pump();
      expect(find.textContaining('Spaces are not allowed'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'FREEFORYOU');
      await tester.tap(find.text('Apply'));
      await tester.pump();
      expect(find.text('Activate 1 Year Free (₹0)'), findsOneWidget);
    });
  });

  group('Google Sign-In fallback & error hardening', () {
    test('shouldFallbackToFirebaseOAuth skips explicit user cancel and catches SHA/config errors', () {
      expect(
        AuthService.shouldFallbackToFirebaseOAuth(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
            description: 'User canceled credential request',
          ),
        ),
        isFalse,
      );
      expect(
        AuthService.shouldFallbackToFirebaseOAuth(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
            description: '[16] Account reauth failed',
          ),
        ),
        isTrue,
      );
      expect(
        AuthService.shouldFallbackToFirebaseOAuth(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
            description: '28444 developer error',
          ),
        ),
        isTrue,
      );
      expect(
        AuthService.shouldFallbackToFirebaseOAuth(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
          ),
        ),
        isTrue,
      );
      expect(
        AuthService.shouldFallbackToFirebaseOAuth(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.clientConfigurationError,
          ),
        ),
        isTrue,
      );
      expect(
        AuthService.shouldFallbackToFirebaseOAuth(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.unknownError,
          ),
        ),
        isTrue,
      );
    });

    test('maps Firebase OAuth credential errors to clean CrashShield-safe messages', () {
      for (final code in [
        'invalid-app-credential',
        'unauthorized-domain',
        'internal-error',
      ]) {
        final msg = AuthService.friendlyGoogleSignInError(
          FirebaseAuthException(code: code, message: 'internal detail'),
        );
        expect(msg, contains('temporarily unavailable'));
        expect(msg.length, lessThanOrEqualTo(160));
        expect(
          CrashShieldService.friendlyUserMessage(Exception(msg), fallback: 'FALLBACK'),
          msg,
        );
      }
    });
  });
}
