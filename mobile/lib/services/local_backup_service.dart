import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'crash_shield_service.dart';
import 'local_storage_helper.dart';

/// Read-through local JSON snapshot backup layer so transient network/API
/// errors fall back seamlessly to the user's last verified data instead of
/// leaving blank screens or crashing UI builders.
class LocalBackupService {
  LocalBackupService._();
  static final LocalBackupService instance = LocalBackupService._();

  static const String _keyPrefix = 'tx_backup_v1_';

  /// True when the latest read served cached backup data due to a backend/network error.
  final ValueNotifier<bool> isUsingBackupData = ValueNotifier<bool>(false);

  /// Timestamp of the last backup snapshot served or written.
  final ValueNotifier<DateTime?> lastBackupTimestamp = ValueNotifier<DateTime?>(null);

  /// Saves a JSON-encodable snapshot under [cacheKey]. Never throws.
  Future<void> saveSnapshot(String cacheKey, Object? data) async {
    try {
      final payload = jsonEncode({
        'savedAt': DateTime.now().toUtc().toIso8601String(),
        'data': data,
      });
      await LocalStorageHelper.setString('$_keyPrefix$cacheKey', payload);
    } catch (e, st) {
      CrashShieldService.instance.recordError('backup_write:$cacheKey', e, st);
    }
  }

  /// Deletes a cached snapshot under [cacheKey]. Never throws.
  Future<void> clearSnapshot(String cacheKey) async {
    try {
      await LocalStorageHelper.remove('$_keyPrefix$cacheKey');
    } catch (_) {}
  }

  /// Clears all cached provider, provider-profile, discovery-list, and booking
  /// snapshots so a deleted/logged-out provider can never resurface from cache.
  Future<void> clearProviderCaches({
    String? providerId,
    Iterable<String> profileIds = const [],
  }) async {
    try {
      if (providerId != null && providerId.trim().isNotEmpty) {
        await clearSnapshot('provider_${providerId.trim()}');
      }
      for (final pid in profileIds) {
        if (pid.trim().isNotEmpty) {
          await clearSnapshot('provider_by_profile_${pid.trim()}');
        }
      }
      await LocalStorageHelper.removeByPrefix('${_keyPrefix}provider_');
      await LocalStorageHelper.removeByPrefix('${_keyPrefix}providers_');
      isUsingBackupData.value = false;
    } catch (_) {}
  }

  /// Reads a previously saved snapshot if present and newer than [maxAge].
  /// Returns null cleanly on missing or corrupted data.
  Future<({dynamic data, DateTime savedAt})?> readSnapshot(
    String cacheKey, {
    Duration maxAge = const Duration(days: 7),
  }) async {
    try {
      final raw = await LocalStorageHelper.getString('$_keyPrefix$cacheKey');
      if (raw == null || raw.isEmpty) return null;

      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;

      final savedAtRaw = decoded['savedAt']?.toString();
      final savedAt = savedAtRaw != null ? DateTime.tryParse(savedAtRaw) : null;
      if (savedAt == null) return null;

      if (DateTime.now().toUtc().difference(savedAt.toUtc()) > maxAge) {
        return null;
      }

      return (data: decoded['data'], savedAt: savedAt.toLocal());
    } catch (e, st) {
      CrashShieldService.instance.recordError('backup_read:$cacheKey', e, st);
      return null;
    }
  }

  /// Executes [fetchLive] with a bounded [timeout]. On success, caches and returns
  /// the live list. On failure/timeout, logs to [CrashShieldService] and falls
  /// back to the latest local backup list if available.
  Future<List<Map<String, dynamic>>> guardListRead({
    required String cacheKey,
    required Future<List<Map<String, dynamic>>> Function() fetchLive,
    Duration timeout = const Duration(seconds: 10),
    Duration maxAge = const Duration(days: 7),
  }) async {
    try {
      final liveRows = await fetchLive().timeout(timeout);
      await saveSnapshot(cacheKey, liveRows);
      isUsingBackupData.value = false;
      return liveRows;
    } catch (e, st) {
      CrashShieldService.instance.recordError('read_list:$cacheKey', e, st);
      final backup = await readSnapshot(cacheKey, maxAge: maxAge);
      if (backup != null && backup.data is List) {
        final rows = <Map<String, dynamic>>[];
        for (final item in (backup.data as List)) {
          if (item is Map) {
            rows.add(Map<String, dynamic>.from(item));
          }
        }
        isUsingBackupData.value = true;
        lastBackupTimestamp.value = backup.savedAt;
        return rows;
      }
      return [];
    }
  }

  /// Executes [fetchLive] with a bounded [timeout]. On success, caches non-null
  /// map rows and returns them. On failure/timeout, falls back to cached backup.
  Future<Map<String, dynamic>?> guardMapRead({
    required String cacheKey,
    required Future<Map<String, dynamic>?> Function() fetchLive,
    Duration timeout = const Duration(seconds: 10),
    Duration maxAge = const Duration(days: 7),
  }) async {
    try {
      final liveMap = await fetchLive().timeout(timeout);
      if (liveMap != null) {
        await saveSnapshot(cacheKey, liveMap);
      } else {
        await clearSnapshot(cacheKey);
      }
      isUsingBackupData.value = false;
      return liveMap;
    } catch (e, st) {
      CrashShieldService.instance.recordError('read_map:$cacheKey', e, st);
      final backup = await readSnapshot(cacheKey, maxAge: maxAge);
      if (backup != null && backup.data is Map) {
        isUsingBackupData.value = true;
        lastBackupTimestamp.value = backup.savedAt;
        return Map<String, dynamic>.from(backup.data as Map);
      }
      return null;
    }
  }

  @visibleForTesting
  void resetForTesting() {
    isUsingBackupData.value = false;
    lastBackupTimestamp.value = null;
  }
}
