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

    // 4. Global single fee input & UPI ID section are absent; per-service popup pricing is used
    expect(find.text('Consultation / Service Fee (₹)'), findsNothing);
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

    // 6. Tap "Add Service" to open Profile-style popup and add first service with ₹250
    await tester.tap(find.text('Add Service'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Service'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Service Name *'),
      'Royal Haircut',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Price (₹) *'),
      '250',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Description (optional)'),
      'Haircut and wash',
    );
    await tester.tap(find.text('Save Service'));
    await tester.pumpAndSettle();

    expect(find.text('Royal Haircut'), findsOneWidget);
    expect(find.text('₹250'), findsOneWidget);

    // 7. Add a second service with a DIFFERENT price (₹1500)
    await tester.tap(find.text('Add Service'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Service Name *'),
      'Bridal Makeup',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Price (₹) *'),
      '1500',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Duration (mins)'),
      '60',
    );
    await tester.tap(find.text('Save Service'));
    await tester.pumpAndSettle();

    // Both services keep their own distinct prices simultaneously
    expect(find.text('Royal Haircut'), findsOneWidget);
    expect(find.text('₹250'), findsOneWidget);
    expect(find.text('Bridal Makeup'), findsOneWidget);
    expect(find.text('₹1500'), findsOneWidget);
    expect(find.text('60 mins'), findsOneWidget);
    expect(find.text('2 services added with individual pricing'), findsOneWidget);

    // 8. Edit first service price via popup dialog and confirm second service stays ₹1500
    await tester.tap(find.byTooltip('Edit service').first);
    await tester.pumpAndSettle();
    expect(find.text('Edit Service'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Price (₹) *'),
      '300',
    );
    await tester.tap(find.text('Update Service'));
    await tester.pumpAndSettle();

    expect(find.text('₹300'), findsOneWidget);
    expect(find.text('₹250'), findsNothing);
    expect(find.text('₹1500'), findsOneWidget);

    // Now Continue succeeds to Step 3 ("Location & Hours")
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('Location & Hours'), findsOneWidget);

    // 9. Switch to Split Shift preset on Step 3 (e.g. doctor morning + evening timings)
    final splitPresetFinder = find.text('Split Shift (9–12 & 3–9)');
    await tester.ensureVisible(splitPresetFinder);
    await tester.tap(splitPresetFinder);
    await tester.pumpAndSettle();

    expect(find.text('Daily Operating Sessions (2)'), findsOneWidget);
    expect(find.text('Morning Session'), findsOneWidget);
    expect(find.text('Evening Session'), findsOneWidget);
    expect(find.text('09:00 AM'), findsOneWidget);
    expect(find.text('12:00 PM'), findsOneWidget);
    expect(find.text('03:00 PM'), findsOneWidget);
    expect(find.text('09:00 PM'), findsOneWidget);
  });
}
