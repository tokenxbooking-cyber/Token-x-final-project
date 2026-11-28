import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/services/crash_shield_service.dart';
import 'package:mobile/services/local_backup_service.dart';
import 'package:mobile/services/local_storage_helper.dart';
import 'package:mobile/widgets/consumer_safe_fallback.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CrashShieldService resilience and sanitization', () {
    setUp(() {
      CrashShieldService.instance.resetForTesting();
    });

    test('sanitizeErrorMessage redacts JWTs, API keys, emails, and phones', () {
      const fakeGooglePrefix = 'AIza';
      const fakeJwtHeader = 'eyJhbGciOiJIUzI1NiJ9.';
      const raw =
          'Auth error Bearer secret_token_123 key ${fakeGooglePrefix}SyAbCdEfGhIjKlMnOpQrStUvWx '
          'jwt ${fakeJwtHeader}eyJyb2xlIjoiZGVtbyJ9.sig123 '
          'user manas@tokenx.app phone +91 9876543210';

      final clean = CrashShieldService.sanitizeErrorMessage(raw);

      expect(clean.contains('secret_token_123'), isFalse);
      expect(clean.contains('AIzaSy'), isFalse);
      expect(clean.contains('eyJhbGci'), isFalse);
      expect(clean.contains('manas@tokenx.app'), isFalse);
      expect(clean.contains('9876543210'), isFalse);
      expect(clean.contains('[REDACTED_JWT]'), isTrue);
      expect(clean.contains('[REDACTED_GOOGLE_KEY]'), isTrue);
      expect(clean.contains('[REDACTED_EMAIL]'), isTrue);
      expect(clean.contains('[REDACTED_PHONE]'), isTrue);
    });

    test('isNetworkError classifies connectivity/timeout failures cleanly', () {
      expect(
        CrashShieldService.isNetworkError(
          'SocketException: Failed host lookup',
        ),
        isTrue,
      );
      expect(
        CrashShieldService.isNetworkError(TimeoutException('timed out')),
        isTrue,
      );
      expect(
        CrashShieldService.isNetworkError(StateError('Bad state: null bang')),
        isFalse,
      );
    });

    test('recordError maintains capped ring buffer of 50 incidents', () {
      for (int i = 0; i < 65; i++) {
        CrashShieldService.instance.recordError('test', 'Incident #$i');
      }

      expect(
        CrashShieldService.instance.recentIncidents.length,
        CrashShieldService.maxIncidents,
      );
      expect(
        CrashShieldService.instance.recentIncidents.first.message,
        'Incident #64',
      );
      expect(
        CrashShieldService.instance.incidentCount.value,
        CrashShieldService.maxIncidents,
      );
    });

    test('runSafeInit isolates startup exceptions without throwing', () async {
      final okFail = await CrashShieldService.instance.runSafeInit(
        'broken_sdk',
        () async => throw StateError('SDK failed'),
      );
      final okSuccess = await CrashShieldService.instance.runSafeInit(
        'healthy_sdk',
        () async {},
      );

      expect(okFail, isFalse);
      expect(okSuccess, isTrue);
      expect(CrashShieldService.instance.recentIncidents.length, 1);
      expect(
        CrashShieldService.instance.recentIncidents.first.source,
        'startup:broken_sdk',
      );
    });
  });

  group('LocalBackupService error backup fallback', () {
    setUp(() {
      LocalBackupService.instance.resetForTesting();
    });

    test('guardListRead saves live rows and serves backup when backend throws',
        () async {
      final live = [
        {'id': 'p1', 'business_name': 'Swati Salon', 'category': 'Salon / Spa'},
      ];

      final firstRead = await LocalBackupService.instance.guardListRead(
        cacheKey: 'test_providers_list',
        fetchLive: () async => live,
      );

      expect(firstRead.length, 1);
      expect(firstRead.first['business_name'], 'Swati Salon');
      expect(LocalBackupService.instance.isUsingBackupData.value, isFalse);

      final fallbackRead = await LocalBackupService.instance.guardListRead(
        cacheKey: 'test_providers_list',
        fetchLive: () async => throw Exception('503 Service Unavailable'),
      );

      expect(fallbackRead.length, 1);
      expect(fallbackRead.first['id'], 'p1');
      expect(LocalBackupService.instance.isUsingBackupData.value, isTrue);
    });

    test('guardMapRead recovers cleanly from corrupted backup JSON', () async {
      await LocalStorageHelper.setString(
        'tx_backup_v1_corrupt_profile',
        '{broken-json',
      );

      final res = await LocalBackupService.instance.guardMapRead(
        cacheKey: 'corrupt_profile',
        fetchLive: () async => throw TimeoutException('Network timeout'),
      );

      expect(res, isNull);
    });
  });

  group('Consumer-safe fallback widgets', () {
    testWidgets('SafeScreenBoundary isolates child build throws and recovers',
        (tester) async {
      var shouldThrow = true;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SafeScreenBoundary(
              builder: () {
                if (shouldThrow) {
                  throw StateError('Simulated widget crash');
                }
                return const Text('Recovered Content');
              },
            ),
          ),
        ),
      );

      expect(find.text('Section temporarily unavailable'), findsOneWidget);
      expect(find.textContaining('StateError'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      shouldThrow = false;
      await tester.tap(find.text('Retry'));
      await tester.pump();

      expect(find.text('Recovered Content'), findsOneWidget);
    });
  });
}
