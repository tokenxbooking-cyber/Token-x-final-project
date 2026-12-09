import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/screens/customer_profile_screen.dart';
import 'package:mobile/screens/help_support_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'CustomerProfileScreen shows Language as Coming Soon and opens Coming Soon dialog',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      const MaterialApp(
        home: CustomerProfileScreen(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    final languageFinder = find.text('Language');
    await tester.ensureVisible(languageFinder);
    expect(languageFinder, findsOneWidget);
    expect(find.text('Coming Soon'), findsOneWidget);

    await tester.tap(languageFinder);
    await tester.pumpAndSettle();

    expect(find.text('Coming Soon! 🚀'), findsOneWidget);
    expect(find.text('Select Language'), findsNothing);
    expect(find.text('Hindi (हिन्दी)'), findsNothing);

    await tester.tap(find.text('Got It'));
    await tester.pumpAndSettle();
  });

  group('HelpSupportScreen FAQs and Contact redirects', () {
    testWidgets('FAQs expand with answers and search filters topics',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const MaterialApp(
          home: HelpSupportScreen(),
        ),
      );
      await tester.pump();

      // Answers hidden before tapping
      expect(find.textContaining('instant digital token'), findsNothing);

      // Tap FAQ #1
      await tester.tap(find.text('How do I join a queue?'));
      await tester.pump();
      expect(find.textContaining('instant digital token'), findsOneWidget);

      // Tap FAQ #2
      await tester.tap(find.text('How to cancel my booking?'));
      await tester.pump();
      expect(find.textContaining('Cancel Booking or Reschedule'), findsOneWidget);

      // Tap FAQ #3
      await tester.tap(find.text('What happens if I miss my token?'));
      await tester.pump();
      expect(find.textContaining('skipped or postponed'), findsOneWidget);

      // Search filters FAQs
      await tester.enterText(
        find.widgetWithText(TextField, 'Search help topics...'),
        'cancel',
      );
      await tester.pump();
      expect(find.text('How to cancel my booking?'), findsOneWidget);
      expect(find.text('How do I join a queue?'), findsNothing);
    });

    testWidgets(
        'Live Chat shows Coming Soon; Email launches mailto tokenxbooking@gmail.com; Phone launches WhatsApp +91 6261666547',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final launchedUris = <Uri>[];

      await tester.pumpWidget(
        MaterialApp(
          home: HelpSupportScreen(
            onLaunchUri: (uri) async {
              launchedUris.add(uri);
              return true;
            },
          ),
        ),
      );
      await tester.pump();

      // Live Chat -> Coming Soon badge + dialog
      expect(find.text('Coming Soon'), findsOneWidget);
      final liveChatFinder = find.text('Live Chat');
      await tester.ensureVisible(liveChatFinder);
      await tester.tap(liveChatFinder);
      await tester.pumpAndSettle();

      expect(find.text('Coming Soon! 🚀'), findsOneWidget);
      await tester.tap(find.text('Got It'));
      await tester.pumpAndSettle();

      // Email Support -> tokenxbooking@gmail.com (mailto:)
      expect(find.text('tokenxbooking@gmail.com'), findsOneWidget);
      final emailFinder = find.text('Email Support');
      await tester.ensureVisible(emailFinder);
      await tester.tap(emailFinder);
      await tester.pump();

      expect(launchedUris, hasLength(1));
      expect(launchedUris.last.scheme, 'mailto');
      expect(launchedUris.last.path, 'tokenxbooking@gmail.com');

      // WhatsApp / Phone Support -> +91 6261666547 (https://wa.me/916261666547)
      expect(find.text('+91 6261666547'), findsOneWidget);
      final waFinder = find.text('WhatsApp / Phone Support');
      await tester.ensureVisible(waFinder);
      await tester.tap(waFinder);
      await tester.pump();

      expect(launchedUris, hasLength(2));
      expect(launchedUris.last.scheme, 'https');
      expect(launchedUris.last.host, 'wa.me');
      expect(launchedUris.last.path, '/916261666547');
    });

    testWidgets(
        'WhatsApp falls back to whatsapp:// scheme if https wa.me fails',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final attemptedUris = <Uri>[];

      await tester.pumpWidget(
        MaterialApp(
          home: HelpSupportScreen(
            onLaunchUri: (uri) async {
              attemptedUris.add(uri);
              return uri.scheme == 'whatsapp';
            },
          ),
        ),
      );
      await tester.pump();

      final waFinder = find.text('WhatsApp / Phone Support');
      await tester.ensureVisible(waFinder);
      await tester.tap(waFinder);
      await tester.pump();

      expect(attemptedUris, hasLength(2));
      expect(attemptedUris[0].scheme, 'https');
      expect(attemptedUris[0].host, 'wa.me');
      expect(attemptedUris[1].scheme, 'whatsapp');
      expect(attemptedUris[1].queryParameters['phone'], '916261666547');
    });
  });
}
