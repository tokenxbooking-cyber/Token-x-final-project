import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/data/services_data.dart';
import 'package:mobile/models/provider_model.dart';
import 'package:mobile/screens/service_selection_screen.dart';
import 'package:mobile/services/working_hours_helper.dart';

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

  group('WorkingHoursHelper split-shift schedules', () {
    test('generates split-shift slots while skipping mid-day break and supporting legacy maps', () {
      final splitPayload = WorkingHoursHelper.buildWorkingHoursPayload(
        shifts: WorkingHoursHelper.defaultSplitShifts(),
        daysOff: const ['Sunday'],
        workingDays: const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'],
      );

      expect(splitPayload['start'], '09:00 AM');
      expect(splitPayload['end'], '09:00 PM');
      expect(splitPayload['shifts'], hasLength(2));
      expect(
        WorkingHoursHelper.formatDisplayHours(splitPayload),
        '09:00 AM - 12:00 PM · 03:00 PM - 09:00 PM',
      );

      final slots = WorkingHoursHelper.generateTimeSlots(splitPayload);
      final times = slots.map((s) => s['time'] as String).toList();
      expect(times, contains('09:00 AM'));
      expect(times, contains('11:30 AM'));
      expect(times, isNot(contains('12:00 PM')));
      expect(times, isNot(contains('01:00 PM')));
      expect(times, isNot(contains('02:30 PM')));
      expect(times, contains('03:00 PM'));
      expect(times, contains('08:30 PM'));
      expect(times.length, 18);

      // Legacy single-shift format remains fully supported
      final legacySlots = WorkingHoursHelper.generateTimeSlots({
        'start': '10:00 AM',
        'end': '12:00 PM',
      });
      expect(
        legacySlots.map((s) => s['time']).toList(),
        ['10:00 AM', '10:30 AM', '11:00 AM', '11:30 AM'],
      );
    });

    test('validateShifts rejects reversed or overlapping sessions and appendNextShift adds second shift', () {
      expect(
        WorkingHoursHelper.validateShifts(const [
          WorkingShift(label: 'Morning Session', start: '12:00 PM', end: '09:00 AM'),
        ]),
        isNotNull,
      );
      expect(
        WorkingHoursHelper.validateShifts(const [
          WorkingShift(label: 'Morning Session', start: '09:00 AM', end: '02:00 PM'),
          WorkingShift(label: 'Evening Session', start: '01:00 PM', end: '08:00 PM'),
        ]),
        isNotNull,
      );
      expect(
        WorkingHoursHelper.validateShifts(WorkingHoursHelper.defaultSplitShifts()),
        isNull,
      );

      final expanded = WorkingHoursHelper.appendNextShift(const [
        WorkingShift(label: 'Full Day', start: '09:00 AM', end: '12:00 PM'),
      ]);
      expect(expanded, hasLength(2));
      expect(expanded[0].label, 'Morning Session');
      expect(expanded[1].label, 'Evening Session');
      expect(WorkingHoursHelper.validateShifts(expanded), isNull);
    });

    testWidgets(
        'ServiceSelectionScreen renders split-shift doctor timings and hides mid-day break slots',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final splitHours = WorkingHoursHelper.buildWorkingHoursPayload(
        shifts: WorkingHoursHelper.defaultSplitShifts(),
      );

      final doctor = ProviderModel(
        id: 'prov-doc-split',
        businessName: 'Dr. Mehta Clinic',
        category: 'Clinic / Doctor',
        phone: '+91 9876543212',
        city: 'Raipur',
        address: 'Civil Lines, Raipur',
        isActive: true,
        isVerified: true,
        isOpen: true,
        hourlyRate: 500,
        workingHours: splitHours,
        services: const [
          {
            'id': 'doc-opd',
            'name': 'OPD Consultation',
            'fee': 500,
            'price': 500,
            'duration': 30,
            'is_available': true,
          },
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ServiceSelectionScreen(
            provider: doctor,
            selectedService: ServiceItemModel(
              id: doctor.id,
              title: doctor.category,
              providerName: doctor.businessName,
              startingPrice: 500,
              price: 500,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('Hours: 09:00 AM - 12:00 PM · 03:00 PM - 09:00 PM'),
        findsOneWidget,
      );
      expect(find.text('Available Time Slots (18)'), findsOneWidget);
      expect(find.text('09:00 AM'), findsOneWidget);
      expect(find.text('03:00 PM'), findsOneWidget);
      expect(find.text('01:00 PM'), findsNothing);
    });
  });
}
