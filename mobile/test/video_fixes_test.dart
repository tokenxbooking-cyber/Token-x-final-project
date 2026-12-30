import 'package:firebase_auth/firebase_auth.dart';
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
import 'package:mobile/services/auth_service.dart';
import 'package:mobile/services/insforge_repository.dart';
import 'package:mobile/widgets/provider_membership_sheet.dart';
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

  group('Google ID token verification & cert hash error sanitization', () {
    test('parseAndValidateGoogleTokenClaims accepts valid verified claims and rejects tampered ones', () {
      final futureExp =
          (DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
                  1000)
              .toString();
      final pastExp =
          (DateTime.now()
                      .subtract(const Duration(minutes: 5))
                      .millisecondsSinceEpoch ~/
                  1000)
              .toString();

      final ok = AuthService.parseAndValidateGoogleTokenClaims(
        {
          'iss': 'https://accounts.google.com',
          'aud': 'client-123.apps.googleusercontent.com',
          'email_verified': 'true',
          'exp': futureExp,
          'sub': '109876543210',
          'email': 'factower@gmail.com',
          'name': 'Manas Sharma',
        },
        expectedAudience: 'client-123.apps.googleusercontent.com',
      );
      expect(ok, {
        'sub': '109876543210',
        'email': 'factower@gmail.com',
        'name': 'Manas Sharma',
      });

      expect(
        AuthService.parseAndValidateGoogleTokenClaims(
          {
            'iss': 'https://accounts.google.com',
            'aud': 'wrong-client.apps.googleusercontent.com',
            'email_verified': 'true',
            'exp': futureExp,
            'sub': '109876543210',
            'email': 'factower@gmail.com',
          },
          expectedAudience: 'client-123.apps.googleusercontent.com',
        ),
        isNull,
      );
      expect(
        AuthService.parseAndValidateGoogleTokenClaims(
          {
            'iss': 'https://accounts.google.com',
            'aud': 'client-123.apps.googleusercontent.com',
            'email_verified': 'false',
            'exp': futureExp,
            'sub': '109876543210',
            'email': 'factower@gmail.com',
          },
          expectedAudience: 'client-123.apps.googleusercontent.com',
        ),
        isNull,
      );
      expect(
        AuthService.parseAndValidateGoogleTokenClaims(
          {
            'iss': 'https://accounts.google.com',
            'aud': 'client-123.apps.googleusercontent.com',
            'email_verified': 'true',
            'exp': pastExp,
            'sub': '109876543210',
            'email': 'factower@gmail.com',
          },
          expectedAudience: 'client-123.apps.googleusercontent.com',
        ),
        isNull,
      );
    });

    test('friendlyGoogleSignInError sanitizes Android package certificate hash error', () {
      final msg = AuthService.friendlyGoogleSignInError(
        FirebaseAuthException(
          code: 'unknown',
          message:
              'There was an error while trying to get your package certificate hash.',
        ),
      );
      expect(msg.toLowerCase().contains('package certificate hash'), isFalse);
      expect(msg, contains('WhatsApp or Email'));
    });
  });

  group('ProviderMembershipSheet promo persistence across keyboard inset rebuilds', () {
    testWidgets(
        'FREEFORYOU stays applied when MediaQuery viewInsets changes and requests uppercase keyboard without suppressing caps',
        (tester) async {
      String? activatedCode;
      int? activatedDays;
      bool paidRazorpay = false;
      final viewInsetsNotifier = ValueNotifier<double>(300);
      addTearDown(viewInsetsNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<double>(
            valueListenable: viewInsetsNotifier,
            builder: (context, inset, _) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(viewInsets: EdgeInsets.only(bottom: inset)),
                child: Scaffold(
                  body: Builder(
                    builder: (sheetHostCtx) => Center(
                      child: ElevatedButton(
                        onPressed: () {
                          showModalBottomSheet<void>(
                            context: sheetHostCtx,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => ProviderMembershipSheet(
                              title: 'Membership Required',
                              subtitle: 'TokenX Provider Plan (₹99/year)',
                              headerIcon: Icons.lock,
                              headerIconColor: const Color(0xFFDC2626),
                              payButtonLabel: 'Pay ₹99/yr & Open Store',
                              promoButtonLabelBuilder: (days) =>
                                  'Claim ${promoDurationLabel(days)} & Open Store',
                              onActivatePromo: (code, days) {
                                activatedCode = code;
                                activatedDays = days;
                              },
                              onPayRazorpay: () => paidRazorpay = true,
                            ),
                          );
                        },
                        child: const Text('Open Sheet'),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.textCapitalization, TextCapitalization.characters);
      expect(field.enableSuggestions, isTrue);

      await tester.enterText(find.byType(TextField), 'FREEFORYOU');
      await tester.tap(find.text('Apply'));
      await tester.pump();

      // Simulate Android soft keyboard dismissing right after Apply.
      viewInsetsNotifier.value = 0;
      await tester.pumpAndSettle();

      expect(find.textContaining('Promo FREEFORYOU applied!'), findsOneWidget);
      expect(find.text('FREE / 1 Yr'), findsOneWidget);
      expect(find.text('Claim 1 Year Free & Open Store'), findsOneWidget);

      await tester.tap(find.text('Claim 1 Year Free & Open Store'));
      await tester.pumpAndSettle();

      expect(activatedCode, 'FREEFORYOU');
      expect(activatedDays, 365);
      expect(paidRazorpay, isFalse);
    });
  });
}
