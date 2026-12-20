import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/globals.dart';
import 'package:mobile/services/local_backup_service.dart';
import 'package:mobile/services/local_storage_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    LocalBackupService.instance.resetForTesting();
    await clearProviderMembershipState();
    await LocalStorageHelper.removeByPrefix('tx_backup_v1_');
    await LocalStorageHelper.removeByPrefix('test_prefix_');
  });

  group('Provider account deletion state & cache cleanup', () {
    test(
        'clearProviderMembershipState resets in-memory flags, dates, history, and persisted keys',
        () async {
      final purchased = DateTime.now().subtract(const Duration(days: 5));
      final expiry = DateTime.now().add(const Duration(days: 360));

      isProviderMembershipPaid = true;
      providerMembershipPurchasedDate = purchased;
      providerMembershipExpiryDate = expiry;
      providerMembershipHistory = [
        {
          'id': 'MEM-TEST-1',
          'plan': 'TokenX Pro Partner',
          'amount': 99.0,
          'status': 'ACTIVE',
        }
      ];

      await LocalStorageHelper.setString('provider_membership_paid', 'true');
      await LocalStorageHelper.setString(
        'provider_membership_expiry',
        expiry.toIso8601String(),
      );
      await LocalStorageHelper.setString(
        'provider_membership_purchased',
        purchased.toIso8601String(),
      );
      await LocalStorageHelper.setString(
        'provider_membership_history',
        '[{"id":"MEM-TEST-1"}]',
      );
      await LocalStorageHelper.setString(
        'provider_membership_promo',
        'TOKENX99',
      );
      await LocalStorageHelper.setString('active_provider_id', 'prov-old-123');

      expect(isProviderMembershipActive, isTrue);

      await clearProviderMembershipState();

      expect(isProviderMembershipPaid, isFalse);
      expect(isProviderMembershipActive, isFalse);
      expect(providerMembershipExpiryDate, isNull);
      expect(providerMembershipPurchasedDate, isNull);
      expect(providerMembershipHistory, isEmpty);

      expect(
        await LocalStorageHelper.getString('provider_membership_paid'),
        'false',
      );
      expect(
        await LocalStorageHelper.getString('provider_membership_expiry'),
        isNull,
      );
      expect(
        await LocalStorageHelper.getString('provider_membership_purchased'),
        isNull,
      );
      expect(
        await LocalStorageHelper.getString('provider_membership_history'),
        isNull,
      );
      expect(
        await LocalStorageHelper.getString('provider_membership_promo'),
        isNull,
      );
      expect(
        await LocalStorageHelper.getString('active_provider_id'),
        isNull,
      );
    });

    test(
        'LocalBackupService.guardMapRead evicts cached snapshot when fetchLive returns null',
        () async {
      const cacheKey = 'provider_by_profile_prof-deleted-1';

      final initial = await LocalBackupService.instance.guardMapRead(
        cacheKey: cacheKey,
        fetchLive: () async => {
          'id': 'prov-old-1',
          'profile_id': 'prof-deleted-1',
          'business_name': 'Old Deleted Clinic',
        },
      );
      expect(initial?['id'], 'prov-old-1');
      expect(await LocalBackupService.instance.readSnapshot(cacheKey), isNotNull);

      final refreshed = await LocalBackupService.instance.guardMapRead(
        cacheKey: cacheKey,
        fetchLive: () async => null,
      );
      expect(refreshed, isNull);
      expect(await LocalBackupService.instance.readSnapshot(cacheKey), isNull);

      final offlineAfterDelete = await LocalBackupService.instance.guardMapRead(
        cacheKey: cacheKey,
        fetchLive: () async => throw Exception('Offline'),
      );
      expect(offlineAfterDelete, isNull);
    });

    test(
        'LocalBackupService.clearProviderCaches removes provider snapshots and keeps unrelated keys',
        () async {
      await LocalBackupService.instance.saveSnapshot(
        'provider_prov-99',
        {'id': 'prov-99', 'business_name': 'Deleted Salon'},
      );
      await LocalBackupService.instance.saveSnapshot(
        'provider_by_profile_prof-99',
        {'id': 'prov-99', 'profile_id': 'prof-99'},
      );
      await LocalBackupService.instance.saveSnapshot(
        'providers_nearby_list',
        [
          {'id': 'prov-99'}
        ],
      );
      await LocalBackupService.instance.saveSnapshot(
        'customer_bookings_cust-1',
        [
          {'id': 'booking-1'}
        ],
      );
      await LocalStorageHelper.setString('user_email', 'owner@tokenx.app');

      await LocalBackupService.instance.clearProviderCaches(
        providerId: 'prov-99',
        profileIds: const ['prof-99'],
      );

      expect(
        await LocalBackupService.instance.readSnapshot('provider_prov-99'),
        isNull,
      );
      expect(
        await LocalBackupService.instance
            .readSnapshot('provider_by_profile_prof-99'),
        isNull,
      );
      expect(
        await LocalBackupService.instance
            .readSnapshot('providers_nearby_list'),
        isNull,
      );
      expect(
        await LocalBackupService.instance
            .readSnapshot('customer_bookings_cust-1'),
        isNotNull,
      );
      expect(await LocalStorageHelper.getString('user_email'), 'owner@tokenx.app');
      expect(LocalBackupService.instance.isUsingBackupData.value, isFalse);
    });

    test('LocalStorageHelper.removeByPrefix removes only matching prefix keys',
        () async {
      await LocalStorageHelper.setString('test_prefix_one', '1');
      await LocalStorageHelper.setString('test_prefix_two', '2');
      await LocalStorageHelper.setString('unrelated_keep_key', 'keep');

      await LocalStorageHelper.removeByPrefix('test_prefix_');

      expect(await LocalStorageHelper.getString('test_prefix_one'), isNull);
      expect(await LocalStorageHelper.getString('test_prefix_two'), isNull);
      expect(
        await LocalStorageHelper.getString('unrelated_keep_key'),
        'keep',
      );

      await LocalStorageHelper.remove('unrelated_keep_key');
    });
  });
}
