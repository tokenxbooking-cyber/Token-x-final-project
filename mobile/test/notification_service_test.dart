import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile/globals.dart' as g;
import 'package:mobile/screens/notifications_screen.dart';
import 'package:mobile/services/local_storage_helper.dart';
import 'package:mobile/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    g.notificationsEnabled = true;
    g.selectedRole = 'Customer';
    NotificationService.systemBarDispatcherOverride = null;
    NotificationService.skipRemoteForTesting = true;
  });

  tearDown(() {
    NotificationService.systemBarDispatcherOverride = null;
    NotificationService.skipRemoteForTesting = false;
  });

  group('NotificationService bar isolation & event triggers', () {
    test('filterInAppNotifications excludes funny engagement items from app UI', () {
      final raw = <Map<String, dynamic>>[
        {
          'id': '1',
          'title': 'Token Booked Successfully!',
          'body': 'Token A-001 confirmed.',
          'type': 'Booking',
        },
        {
          'id': '2',
          'title': 'Missing your favorite barber?',
          'body': 'Book a slot in 5 seconds!',
          'type': NotificationService.funnyEngagementType,
          'metadata': {'funny_idle': true},
        },
        {
          'id': '3',
          'title': 'Queue Check: Zero sweat',
          'body': 'Track your turn live!',
          'type': 'System',
          'metadata': {'bar_only': true},
        },
        {
          'id': '4',
          'title': "It's Your Turn Now!",
          'body': 'Please proceed to counter.',
          'type': 'Queue',
        },
      ];

      final filtered = NotificationService.filterInAppNotifications(raw);
      expect(filtered.map((e) => e['id']).toList(), ['1', '4']);
    });

    test('funny engagement notifications hit OS bar only and never enter getNotifications', () async {
      final postedBarTitles = <String>[];
      NotificationService.systemBarDispatcherOverride = (id, title, body) async {
        postedBarTitles.add(title);
        return true;
      };

      const uid = '11111111-1111-4111-8111-111111111111';
      await NotificationService().createNotification(
        userId: uid,
        title: 'Doctor said take a chill pill 🩺',
        body: 'Skip the crowded lobby!',
        type: NotificationService.funnyEngagementType,
        metadata: const {'funny_idle': true},
      );

      expect(postedBarTitles, ['Doctor said take a chill pill 🩺']);

      final inApp = await NotificationService().getNotifications(
        uid,
        isProvider: false,
        seedWelcomeIfEmpty: false,
      );
      expect(
        inApp.any((n) => n['title'].toString().contains('chill pill')),
        isFalse,
      );
    });

    test('booking/queue alerts trigger customer bar only for customer events and deduplicate cleanly', () async {
      final barAlerts = <String>[];
      NotificationService.systemBarDispatcherOverride = (id, title, body) async {
        barAlerts.add(title);
        return true;
      };

      const custId = '22222222-2222-4222-8222-222222222222';
      const provId = '33333333-3333-4333-8333-333333333333';
      g.selectedRole = 'Customer';

      await NotificationService().notifyBookingCreated(
        customerId: custId,
        providerId: provId,
        tokenDisplay: 'DR-001',
        service: 'Dental Checkup',
        providerName: 'Smile Clinic',
        customerName: 'Manas',
        date: '14 Dec 2026',
        amountPaid: 20,
      );

      // Customer bar receives ONLY Customer alerts, NOT Provider alerts ('New Token Issued!' / 'Payment Received!')
      expect(barAlerts, contains('Token Booked Successfully! 🎟'));
      expect(barAlerts, contains('Payment Successful! 💳'));
      expect(barAlerts, isNot(contains('New Token Issued! 📋')));
      expect(barAlerts, isNot(contains('Payment Received! 💰')));

      await NotificationService().notifyQueueTurnCalling(
        customerId: custId,
        tokenDisplay: 'DR-001',
        providerName: 'Smile Clinic',
        bookingId: 'b-101',
      );
      expect(barAlerts, contains("It's Your Turn Now! 🔔"));

      // Repeating same bar key does not spam again
      final prevCount = barAlerts.length;
      await NotificationService().showSystemNotificationBar(
        title: "It's Your Turn Now! 🔔",
        body:
            'Token DR-001 at Smile Clinic is now being served. Please proceed to the counter!',
        dedupKey: '$custId|It\'s Your Turn Now! 🔔|Token DR-001 at Smile Clinic is now being served. Please proceed to the counter!',
      );
      expect(barAlerts.length, prevCount);
    });

    test('provider KYC verification, booking completed, and cancellation create provider/customer notifications', () async {
      final barAlerts = <String>[];
      NotificationService.systemBarDispatcherOverride = (id, title, body) async {
        barAlerts.add(title);
        return true;
      };

      const custId = '44444444-4444-4444-8444-444444444444';
      const provId = '55555555-5555-4555-8555-555555555555';

      g.selectedRole = 'Individual Service Provider';
      await NotificationService().notifyKycVerified(
        providerId: provId,
        businessName: 'Care Dental',
      );
      await NotificationService().notifyBookingCompleted(
        customerId: custId,
        providerId: provId,
        tokenDisplay: 'CD-004',
        service: 'Cleaning',
        providerName: 'Care Dental',
        settledAmount: 500,
        bookingId: 'b-202',
      );
      await NotificationService().notifyBookingCancelled(
        customerId: custId,
        providerId: provId,
        tokenDisplay: 'CD-005',
        service: 'Scaling',
        providerName: 'Care Dental',
        bookingId: 'b-203',
      );

      final provFeed = await NotificationService().getNotifications(
        provId,
        isProvider: true,
        providerId: provId,
        seedWelcomeIfEmpty: false,
      );
      final provTitles = provFeed.map((e) => e['title']).toList();
      expect(provTitles, contains('ID Check Complete! 🛡️'));
      expect(provTitles, contains('Token Completed ✅'));
      expect(provTitles, contains('Token Cancelled ⚠️'));

      expect(barAlerts, contains('ID Check Complete! 🛡️'));
      expect(barAlerts, contains('Token Completed ✅'));
      expect(barAlerts, contains('Token Cancelled ⚠️'));
    });

    testWidgets('NotificationsScreen never shows Engagement-type notifications', (tester) async {
      const custId = '66666666-6666-4666-8666-666666666666';
      await tester.runAsync(() async {
        await LocalStorageHelper.setString('user_id', custId);
        await LocalStorageHelper.setString(
          'notifs_$custId',
          '[{"id":"real-1","user_id":"$custId","title":"Booking Confirmed","body":"Your turn at 10 AM","type":"Booking","role":"customer","is_read":false,"created_at":"2026-12-14T08:00:00Z"},{"id":"idle-1","user_id":"$custId","title":"Funny Secret Joke","body":"Must stay in bar only","type":"Engagement","role":"customer","is_read":false,"metadata":{"funny_idle":true},"created_at":"2026-12-14T09:00:00Z"}]',
        );
      });
      g.selectedRole = 'Customer';

      await tester.pumpWidget(
        const MaterialApp(home: NotificationsScreen()),
      );
      for (var i = 0;
          i < 20 && find.text('Booking Confirmed').evaluate().isEmpty;
          i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('Booking Confirmed'), findsOneWidget);
      expect(find.text('Funny Secret Joke'), findsNothing);
    });
  });
}
