import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/data/services_data.dart';
import 'package:mobile/models/provider_model.dart';
import 'package:mobile/screens/service_selection_screen.dart';

final _transparentPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _MockImageHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient();
}

class _FakeHttpClient implements HttpClient {
  @override
  bool autoUncompress = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _FakeHttpRequest();

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeHttpRequest();
}

class _FakeHttpRequest implements HttpClientRequest {
  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  Future<HttpClientResponse> close() async => _FakeHttpResponse();
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  int get statusCode => 200;

  @override
  int get contentLength => _transparentPngBytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_transparentPngBytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    HttpOverrides.global = _MockImageHttpOverrides();
  });

  tearDown(() {
    HttpOverrides.global = null;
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

      // Select second service as well -> combined under a single ₹20 token
      await tester.ensureVisible(find.text('Bridal Makeup'));
      await tester.tap(find.text('Bridal Makeup'));
      await tester.pump();

      expect(find.text('2 services • Single Token (₹20 only)'), findsOneWidget);
      expect(find.text('Est. 90 mins total · At visit: ₹1800'), findsOneWidget);
      expect(find.text('Book 2 Services (1 Token)'), findsOneWidget);

      // Proceed to BookingConfirmationScreen -> still charges only ₹20.00 upfront
      await tester.ensureVisible(find.text('Book 2 Services (1 Token)'));
      await tester.tap(find.text('Book 2 Services (1 Token)'));
      await tester.pumpAndSettle();

      expect(find.text('Single Token Fee (2 Services • Pay Now)'), findsOneWidget);
      expect(find.text('₹20.00'), findsNWidgets(2));
      expect(find.text('Combined Provider Fee (Pay at visit)'), findsOneWidget);
      expect(find.text('₹1800'), findsOneWidget);
    });

    test('multi-service helpers combine fees, durations, and names cleanly', () {
      const raw = [
        {'name': 'Royal Haircut', 'fee': 300, 'duration': 30},
        {'name': 'Beard Trim', 'fee': 150, 'duration': 20},
        {'name': 'Head Massage', 'fee': 250, 'duration': 25},
      ];
      final picked = ServiceSelectionScreen.extractSelectedServices(raw, {0, 2});
      expect(picked.length, 2);
      expect(ServiceSelectionScreen.sumSelectedServicesFee(picked), 550.0);
      expect(ServiceSelectionScreen.sumSelectedServicesDuration(picked), 55);
      expect(
        ServiceSelectionScreen.formatCombinedServiceNames(picked, fallback: 'Salon'),
        'Royal Haircut, Head Massage',
      );
    });
  });
}
