import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/globals.dart';
import 'package:mobile/screens/kyc_screen_service_providers.dart';
import 'package:mobile/screens/provider_profile_setup_screen.dart';
import 'package:mobile/widgets/storefront_image_editor_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Valid 1x1 transparent PNG so Image.memory decodes cleanly in widget tests.
  final samplePng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  );

  setUp(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await clearProviderMembershipState();
    userFullName = '';
    userName = '';
  });

  group('Business / Clinic Owner Name field', () {
    testWidgets(
        'shows required Owner Name below Business / Clinic Name and validates it',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(home: ProviderProfileSetupScreen()),
      );
      await tester.pump();

      expect(find.text('Business / Clinic'), findsOneWidget);
      expect(find.text('Owner Name'), findsNothing);

      await tester.tap(find.text('Business / Clinic'));
      await tester.pumpAndSettle();

      expect(find.text('Business / Clinic Name'), findsOneWidget);
      expect(find.text('Owner Name'), findsOneWidget);

      // Owner Name label must appear below Business / Clinic Name label.
      final businessY = tester.getTopLeft(find.text('Business / Clinic Name')).dy;
      final ownerY = tester.getTopLeft(find.text('Owner Name')).dy;
      expect(ownerY, greaterThan(businessY));

      // Fill Business Name, phone, city, category, and photo but leave Owner Name blank.
      await tester.enterText(
        find.widgetWithText(TextField, 'e.g., Rajesh Verma Clinic'),
        'Gupta Dental Clinic',
      );
      await tester.enterText(
        find.widgetWithText(TextField, '98765 43210'),
        '9876543210',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'e.g., Raipur, Bhilai, Bilaspur'),
        'Manendragarh',
      );
      await tester.pump();

      final salonFinder = find.text('Salon / Spa');
      await tester.ensureVisible(salonFinder);
      await tester.tap(salonFinder);
      await tester.pump();

      final presetFinder = find.text('Salon Styling Station');
      await tester.ensureVisible(presetFinder);
      await tester.tap(presetFinder);
      await tester.pump();

      await tester.tap(find.text('Continue'));
      await tester.pump();

      expect(find.text('Please enter the owner name'), findsOneWidget);
      expect(find.text('Your Identity'), findsOneWidget);
    });
  });

  group('10-second local ID image check screen', () {
    test('defaults to 10-second verification duration', () {
      const screen = KycScreenServiceProviders(
        category: 'Salon / Spa',
        providerName: 'Gupta Salon',
      );
      expect(screen.verificationDuration, const Duration(seconds: 10));
    });

    testWidgets(
        'uses local image-only flow with honest copy and does not grant free subscription',
        (tester) async {
      IdCheckResult? poppedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  poppedResult = await Navigator.push<IdCheckResult>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => KycScreenServiceProviders(
                        category: 'Salon / Spa',
                        providerName: 'Gupta Salon',
                        ownerName: 'Siddharthkumar Gupta',
                        initialImageBytes: samplePng,
                      ),
                    ),
                  );
                },
                child: const Text('Open ID Check'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open ID Check'));
      await tester.pumpAndSettle();

      // Honest, formal portal UI without 12-digit field, UIDAI claims, or timer text.
      expect(find.text('TokenX Verification Portal'), findsOneWidget);
      expect(find.text('12-Digit Aadhaar Number'), findsNothing);
      expect(find.textContaining('UIDAI'), findsNothing);
      expect(find.textContaining('Government of India'), findsNothing);
      expect(find.textContaining('medical practitioner'), findsNothing);
      expect(find.textContaining('10s'), findsNothing);
      expect(find.textContaining('10-second'), findsNothing);
      expect(find.text('Image Ready'), findsOneWidget);

      await tester.ensureVisible(find.text('Submit & Verify'));
      await tester.tap(find.text('Submit & Verify'));
      await tester.pump();

      // Shows only "Verifying..." with no countdown timer, seconds, or percentage.
      expect(find.text('Verifying...'), findsWidgets);
      expect(find.textContaining('remaining'), findsNothing);
      expect(find.textContaining('10s'), findsNothing);
      expect(find.textContaining('10-second'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Verifying...'), findsWidgets);
      expect(find.text('Account Ready!'), findsNothing);

      // Completes at 10s without bypassing the ₹99/yr Razorpay store-live paywall.
      await tester.pump(const Duration(seconds: 5));
      for (var i = 0;
          i < 20 && find.text('Account Ready!').evaluate().isEmpty;
          i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('Account Ready!'), findsOneWidget);
      expect(find.text('Siddharthkumar Gupta'), findsOneWidget);
      expect(find.text('Gupta Salon'), findsOneWidget);
      expect(find.text('Completed on device'), findsOneWidget);
      expect(find.text('Go to Provider Dashboard'), findsOneWidget);
      expect(find.text('Make Store Live Now (₹99/yr)'), findsOneWidget);
      expect(isProviderMembershipPaid, isFalse);
      expect(isProviderMembershipActive, isFalse);

      // Account can open dashboard for free without paying ₹99.
      await tester.tap(find.text('Go to Provider Dashboard'));
      await tester.pumpAndSettle();

      expect(poppedResult, IdCheckResult.dashboard);
    });

    testWidgets(
        'StorefrontImageEditorSheet renders crop presets, adjustments, and controls cleanly',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StorefrontImageEditorSheet(imageBytes: samplePng),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Adjust & Crop Storefront Poster'), findsOneWidget);
      expect(find.text('16:9 Banner'), findsOneWidget);
      expect(find.text('4:3 Card'), findsOneWidget);
      expect(find.text('1:1 Square'), findsOneWidget);
      expect(find.text('Rotate'), findsOneWidget);
      expect(find.text('Flip'), findsOneWidget);
      expect(find.text('Zoom'), findsOneWidget);
      expect(find.text('Brightness'), findsOneWidget);
      expect(find.text('Contrast'), findsOneWidget);
      expect(find.text('Apply & Save Poster'), findsOneWidget);

      await tester.ensureVisible(find.text('1:1 Square'));
      await tester.tap(find.text('1:1 Square'));
      await tester.pump();
      await tester.ensureVisible(find.text('Rotate'));
      await tester.tap(find.text('Rotate'));
      await tester.pump();
      await tester.ensureVisible(find.text('Flip'));
      await tester.tap(find.text('Flip'));
      await tester.pump();
      await tester.ensureVisible(find.text('Reset'));
      await tester.tap(find.text('Reset'));
      await tester.pump();
    });

    testWidgets('blocks verification start if no ID photo is selected',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: KycScreenServiceProviders(
            category: 'Electrician',
            providerName: 'Ramesh Electricals',
          ),
        ),
      );
      await tester.pump();

      await tester.ensureVisible(find.text('Submit & Verify'));
      await tester.tap(find.text('Submit & Verify'));
      await tester.pump();

      expect(
        find.text('Please upload a clear photo of your Aadhaar card first.'),
        findsOneWidget,
      );
      expect(find.text('Verifying...'), findsNothing);
    });
  });
}
