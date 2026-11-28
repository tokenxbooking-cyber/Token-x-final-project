import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/screens/provider_profile_setup_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'Provider onboarding enforces storefront photo with red star, manual services only, and removes UPI ID',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const MaterialApp(
        home: ProviderProfileSetupScreen(),
      ),
    );
    await tester.pump();

    // 1. Verify COMPULSORY badge is gone and red star * is rendered next to Business / Storefront Photo
    expect(find.text('COMPULSORY'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            w.text.toPlainText() == 'Business / Storefront Photo *',
      ),
      findsOneWidget,
    );

    // 2. Fill basic details on Step 1
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Rajesh Verma'),
      'Manas Salon Studio',
    );
    await tester.enterText(
      find.widgetWithText(TextField, '98765 43210'),
      '9876543210',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g., Raipur, Bhilai, Bilaspur'),
      'Raipur',
    );
    await tester.pump();

    // Tap "Salon / Spa" category
    final salonFinder = find.text('Salon / Spa');
    await tester.ensureVisible(salonFinder);
    await tester.tap(salonFinder);
    await tester.pump();

    // Ensure tapping category did NOT auto-populate storefront photo and Continue is blocked
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Please upload or select a storefront photo'), findsOneWidget);
    expect(find.text('Your Identity'), findsOneWidget);
    // Let the floating SnackBar dismiss so it doesn't cover the Continue button
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();

    // Select a storefront photo preset explicitly
    final presetFinder = find.text('Salon Styling Station');
    await tester.ensureVisible(presetFinder);
    await tester.tap(presetFinder);
    await tester.pump();

    // Advance to Step 2
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    // Verify Step 2: "Services & Pricing"
    expect(find.text('Services & Pricing'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText() == 'Services You Offer *',
      ),
      findsOneWidget,
    );

    // 3. Preset service chips must be completely absent
    expect(find.text('Doctor OPD Bookings'), findsNothing);
    expect(find.text('GF / BF Rental Booking'), findsNothing);
    expect(find.text('Plumber'), findsNothing);

    // 4. Pricing fee remains, UPI ID section is completely removed
    expect(find.text('Consultation / Service Fee (₹)'), findsOneWidget);
    expect(find.text('UPI ID for Payments'), findsNothing);
    expect(find.text('Customers can pay directly to this UPI ID.'), findsNothing);

    // 5. Cannot continue with 0 services added
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Compulsory: Please add at least one service'), findsOneWidget);
    expect(find.text('Services & Pricing'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 500));

    // 6. Type a custom manual service and tap Add
    final serviceInput = find.widgetWithText(
      TextField,
      'e.g., Haircut, Facial, Spa, Makeup',
    );
    await tester.enterText(serviceInput, 'Royal Haircut');
    await tester.tap(find.text('Add'));
    await tester.pump();

    expect(find.text('Royal Haircut'), findsOneWidget);
    expect(find.text('1 service added'), findsOneWidget);

    // Now Continue succeeds to Step 3 ("Location & Hours")
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Location & Hours'), findsOneWidget);
  });
}
