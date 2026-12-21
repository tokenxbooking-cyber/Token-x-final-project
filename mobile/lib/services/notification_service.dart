import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import 'insforge_client.dart';
import 'insforge_repository.dart';
import 'local_storage_helper.dart';
import '../globals.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const MethodChannel _platformChannel =
      MethodChannel('com.tokenx.app/notifications');
  static const String funnyEngagementType = 'Engagement';
  static const String _deliveredBarIdsKey = 'notif_bar_delivered_ids';
  static const String _pushEnabledPrefKey = 'notifications_enabled';

  // In-memory cache by user ID
  static final Map<String, List<Map<String, dynamic>>> _memoryCache = {};
  static final Set<String> _deliveredBarKeys = {};
  static bool _deliveredLoaded = false;
  static DateTime? _lastRemoteSyncAt;
  static final StreamController<String> _updateController =
      StreamController<String>.broadcast();

  static Stream<String> get onUpdate => _updateController.stream;

  /// Optional test hook allowing widget/unit tests to intercept OS bar posts.
  @visibleForTesting
  static Future<bool> Function(int id, String title, String body)?
      systemBarDispatcherOverride;

  /// Optional test flag to bypass remote HTTP waits in offline widget tests.
  @visibleForTesting
  static bool skipRemoteForTesting = false;

  String _normalizeUserId(String userId) {
    return isUuid(userId) ? userId : firebaseUidToUuid(userId);
  }

  /// Returns `true` for bar-only funny/re-engagement alerts that must NEVER
  /// appear inside the in-app notifications UI or database feed.
  static bool isEngagementOnlyNotification(Map<String, dynamic> item) {
    final type = item['type']?.toString().trim().toLowerCase() ?? '';
    if (type == funnyEngagementType.toLowerCase()) {
      return true;
    }
    final meta = item['metadata'];
    if (meta is Map) {
      if (meta['funny_idle'] == true || meta['bar_only'] == true) {
        return true;
      }
    }
    return false;
  }

  /// Strips bar-only engagement notifications before displaying in-app lists.
  static List<Map<String, dynamic>> filterInAppNotifications(
    List<Map<String, dynamic>> items,
  ) {
    return items.where((n) => !isEngagementOnlyNotification(n)).toList();
  }

  static bool isProviderNotificationItem(Map<String, dynamic> item) {
    final r = item['role']?.toString();
    final title = item['title']?.toString() ?? '';
    final body = item['body']?.toString() ?? '';
    return r == 'provider' ||
        title.contains('Issued') ||
        title.contains('Membership') ||
        title.contains('Provider') ||
        title.contains('Storefront') ||
        title.contains('Partner') ||
        title.contains('KYC Verified') ||
        title.contains('Token Completed') ||
        title.contains('Token Cancelled') ||
        body.contains('booked Token') ||
        body.contains('rescheduled Token') ||
        body.contains('digital queue is now live');
  }

  /// Restores persisted notification preferences and notifies native Android.
  Future<void> initializePlatformNotifications() async {
    try {
      final storedPref = await LocalStorageHelper.getString(_pushEnabledPrefKey);
      if (storedPref != null && storedPref.isNotEmpty) {
        notificationsEnabled = storedPref != 'false';
      }
    } catch (_) {}

    await _ensureDeliveredCacheLoaded();
    await _invokePlatform('setPushEnabled', {'enabled': notificationsEnabled});
    await onAppForeground();
  }

  Future<void> setPushEnabled(bool enabled) async {
    notificationsEnabled = enabled;
    try {
      await LocalStorageHelper.setString(
        _pushEnabledPrefKey,
        enabled ? 'true' : 'false',
      );
    } catch (_) {}
    await _invokePlatform('setPushEnabled', {'enabled': enabled});
  }

  Future<void> onAppForeground() async {
    await _invokePlatform('onAppForeground');
  }

  Future<void> onAppBackground() async {
    await _invokePlatform('onAppBackground');
  }

  Future<T?> _invokePlatform<T>(String method, [dynamic arguments]) async {
    if (kIsWeb) return null;
    try {
      return await _platformChannel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _ensureDeliveredCacheLoaded() async {
    if (_deliveredLoaded) return;
    _deliveredLoaded = true;
    try {
      final raw = await LocalStorageHelper.getString(_deliveredBarIdsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _deliveredBarKeys.addAll(decoded.map((e) => e.toString()));
        }
      }
    } catch (_) {}
  }

  Future<void> _rememberDeliveredBarKey(String key) async {
    _deliveredBarKeys.add(key);
    if (_deliveredBarKeys.length > 200) {
      final excess = _deliveredBarKeys.length - 200;
      _deliveredBarKeys.removeAll(_deliveredBarKeys.take(excess).toList());
    }
    try {
      await LocalStorageHelper.setString(
        _deliveredBarIdsKey,
        jsonEncode(_deliveredBarKeys.toList()),
      );
    } catch (_) {}
  }

  /// Posts directly to the device's OS notification bar when notifications are
  /// enabled, deduplicated by [dedupKey].
  Future<bool> showSystemNotificationBar({
    required String title,
    required String body,
    String? dedupKey,
    int? notificationId,
  }) async {
    if (!notificationsEnabled) return false;
    await _ensureDeliveredCacheLoaded();
    final key = dedupKey ?? '$title|$body';
    if (_deliveredBarKeys.contains(key)) {
      return false;
    }

    final barId = notificationId ??
        (key.hashCode & 0x7FFFFFFF).clamp(1000, 899999);

    bool shown = false;
    if (systemBarDispatcherOverride != null) {
      shown = await systemBarDispatcherOverride!(barId, title, body);
    } else {
      final res = await _invokePlatform<bool>('showNotification', {
        'id': barId,
        'title': title,
        'body': body,
      });
      shown = res ?? false;
    }

    await _rememberDeliveredBarKey(key);
    return shown;
  }

  Future<Set<String>> _resolveCurrentDeviceUserUuids() async {
    final ids = <String>{};
    void addCandidate(String? raw) {
      if (raw != null && raw.trim().isNotEmpty) {
        ids.add(_normalizeUserId(raw.trim()));
      }
    }

    addCandidate(AuthService.currentUser?.id);
    addCandidate(AuthService.currentFirebaseUser?.uid);
    try {
      addCandidate(await LocalStorageHelper.getString('user_id'));
      addCandidate(await LocalStorageHelper.getString('active_provider_id'));
    } catch (_) {}
    if (kDebugMode && kDevelopmentAuthBypass) {
      addCandidate(kDevCustomerId);
      addCandidate(kDevProviderId);
    }
    return ids;
  }

  /// Create and send a notification (persisting transactional alerts and popping
  /// alerts targeting the active device user in the OS notification bar).
  Future<Map<String, dynamic>> createNotification({
    required String userId,
    required String title,
    required String body,
    required String type, // 'Queue', 'Booking', 'Payment', 'System', 'Membership', 'Engagement'
    String? role, // 'provider' or 'customer'
    Map<String, dynamic>? metadata,
    bool showInSystemBar = true,
  }) async {
    final isEngagementOnly = isEngagementOnlyNotification({
      'type': type,
      'metadata': metadata,
    });
    if (isEngagementOnly) {
      // Strictly show in OS bar only — NEVER persist funny engagement alerts
      // into local or remote in-app notification storage.
      if (showInSystemBar) {
        await showSystemNotificationBar(
          title: title,
          body: body,
          dedupKey: 'idle_${DateTime.now().millisecondsSinceEpoch}_$title',
        );
      }
      return <String, dynamic>{
        'id': 'bar_${DateTime.now().millisecondsSinceEpoch}',
        'title': title,
        'body': body,
        'type': funnyEngagementType,
        'metadata': {...?metadata, 'bar_only': true},
      };
    }

    final uuid = _normalizeUserId(userId);

    // Ensure memory cache is populated from local storage before checking duplicates
    if (!_memoryCache.containsKey(uuid)) {
      final stored = await LocalStorageHelper.getString('notifs_$uuid');
      if (stored != null && stored.isNotEmpty) {
        try {
          final decoded = jsonDecode(stored) as List;
          _memoryCache[uuid] =
              decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        } catch (_) {
          _memoryCache[uuid] = [];
        }
      } else {
        _memoryCache[uuid] = [];
      }
    }

    final cache = _memoryCache[uuid]!;

    // Deduplication check: Do not add if a matching notification already exists
    final existingIdx = cache.indexWhere((n) {
      if (metadata != null &&
          metadata.containsKey('booking_id') &&
          n['metadata'] is Map) {
        final existingBId = (n['metadata'] as Map)['booking_id'];
        if (existingBId != null &&
            existingBId == metadata['booking_id'] &&
            n['title'] == title &&
            n['body'] == body) {
          return true;
        }
      }
      return n['title'] == title && n['body'] == body;
    });

    if (existingIdx != -1) {
      return cache[existingIdx];
    }

    final id =
        'notif_${DateTime.now().millisecondsSinceEpoch}_${(1000 + (DateTime.now().microsecond % 9000))}';
    final nowIso = DateTime.now().toIso8601String();

    final determinedRole = role ??
        (isProviderNotificationItem({'title': title, 'body': body})
            ? 'provider'
            : 'customer');

    final item = <String, dynamic>{
      'id': id,
      'user_id': uuid,
      'title': title,
      'body': body,
      'type': type,
      'role': determinedRole,
      'is_read': false,
      'metadata': metadata ?? {},
      'created_at': nowIso,
    };

    // 1. Add to local memory
    cache.insert(0, item);

    // 2. Persist locally to storage
    await _persistLocal(uuid);

    // 3. Dispatch to Android Notification Bar if targeting the current device user
    if (showInSystemBar && notificationsEnabled) {
      final activeIsProvider = selectedRole != 'Customer';
      final roleMatchesDevice = activeIsProvider
          ? determinedRole == 'provider'
          : determinedRole != 'provider';
      if (roleMatchesDevice) {
        final deviceUuids = await _resolveCurrentDeviceUserUuids();
        if (deviceUuids.isEmpty || deviceUuids.contains(uuid)) {
          await showSystemNotificationBar(
            title: title,
            body: body,
            dedupKey: '$uuid|$title|$body',
          );
        }
      }
    }

    // 4. Attempt to save to Supabase PostgREST table
    if (!skipRemoteForTesting) {
      try {
        final url = Uri.parse('$kInsforgeUrl/rest/v1/notifications');
        await http
            .post(
              url,
              headers: {
                'apikey': kInsforgeServiceRoleKey,
                'Authorization': 'Bearer $kInsforgeServiceRoleKey',
                'Content-Type': 'application/json',
                'Prefer': 'return=minimal',
              },
              body: jsonEncode({
                'user_id': uuid,
                'title': title,
                'body': body,
                'type': type,
                'is_read': false,
                'metadata': metadata ?? {},
              }),
            )
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }

    _updateController.add(uuid);
    return item;
  }

  /// Pulls fresh notifications from backend and triggers Android Notification Bar
  /// alerts for newly arrived unread events while throttling repeated polls.
  Future<void> syncIncomingNotifications(
    String userId, {
    required bool isProvider,
    String? providerId,
    List<String> extraUserIds = const [],
    bool force = false,
  }) async {
    final now = DateTime.now();
    if (!force &&
        _lastRemoteSyncAt != null &&
        now.difference(_lastRemoteSyncAt!) < const Duration(seconds: 10)) {
      return;
    }
    _lastRemoteSyncAt = now;

    try {
      final list = await getNotifications(
        userId,
        isProvider: isProvider,
        providerId: providerId,
        extraUserIds: extraUserIds,
        seedWelcomeIfEmpty: false,
      );

      if (!notificationsEnabled) return;
      await _ensureDeliveredCacheLoaded();

      final cutoff = now.subtract(const Duration(hours: 12));
      var posted = 0;

      for (final item in list) {
        if (posted >= 3) break;
        if (isEngagementOnlyNotification(item)) continue;
        final isRead = item['is_read'] as bool? ?? false;
        if (isRead) continue;

        final createdRaw = item['created_at']?.toString();
        final createdAt = createdRaw != null ? DateTime.tryParse(createdRaw) : null;
        if (createdAt != null && createdAt.toLocal().isBefore(cutoff)) {
          continue;
        }

        final uuid = item['user_id']?.toString() ?? _normalizeUserId(userId);
        final title = item['title']?.toString() ?? '';
        final body = item['body']?.toString() ?? '';
        if (title.isEmpty || body.isEmpty) continue;

        final dedupKey = '$uuid|$title|$body';
        if (!_deliveredBarKeys.contains(dedupKey)) {
          final didShow = await showSystemNotificationBar(
            title: title,
            body: body,
            dedupKey: dedupKey,
          );
          if (didShow) posted++;
        }
      }
    } catch (_) {}
  }

  /// Get notifications for a user (filtering out any engagement-only items).
  Future<List<Map<String, dynamic>>> getNotifications(
    String userId, {
    bool isProvider = false,
    String? userName,
    String? providerId,
    List<String> extraUserIds = const [],
    bool seedWelcomeIfEmpty = true,
  }) async {
    final uuid = _normalizeUserId(userId);
    final queryUuids = <String>{uuid};
    if (providerId != null && providerId.trim().isNotEmpty) {
      queryUuids.add(_normalizeUserId(providerId.trim()));
    }
    for (final extra in extraUserIds) {
      if (extra.trim().isNotEmpty) {
        queryUuids.add(_normalizeUserId(extra.trim()));
      }
    }
    if (isProvider) {
      try {
        final storedProvId = await LocalStorageHelper.getString('active_provider_id');
        if (storedProvId != null && storedProvId.trim().isNotEmpty) {
          queryUuids.add(_normalizeUserId(storedProvId.trim()));
        }
      } catch (_) {}
      if (kDebugMode && kDevelopmentAuthBypass) {
        queryUuids.add(kDevProviderId);
      }
    }

    final List<Map<String, dynamic>> list = [];

    // 1. Try querying Supabase across primary + linked IDs
    if (!skipRemoteForTesting) {
      for (final qUuid in queryUuids) {
        try {
          final url = Uri.parse(
              '$kInsforgeUrl/rest/v1/notifications?user_id=eq.$qUuid&order=created_at.desc');
          final res = await http.get(url, headers: {
            'apikey': kInsforgeServiceRoleKey,
            'Authorization': 'Bearer $kInsforgeServiceRoleKey',
          }).timeout(const Duration(seconds: 4));
          if (res.statusCode == 200) {
            final decoded = jsonDecode(res.body);
            if (decoded is List && decoded.isNotEmpty) {
              list.addAll(
                decoded.map((e) => Map<String, dynamic>.from(e as Map)),
              );
            }
          }
        } catch (_) {}
      }
    }

    // 2. Merge local caches across all query UUIDs
    for (final qUuid in queryUuids) {
      if (_memoryCache.containsKey(qUuid) && _memoryCache[qUuid]!.isNotEmpty) {
        list.addAll(_memoryCache[qUuid]!);
      } else {
        final stored = await LocalStorageHelper.getString('notifs_$qUuid');
        if (stored != null && stored.isNotEmpty) {
          try {
            final decoded = jsonDecode(stored) as List;
            final loaded =
                decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            _memoryCache[qUuid] = loaded;
            list.addAll(loaded);
          } catch (_) {}
        }
      }
    }

    // 3. Deduplicate & exclude engagement/funny bar-only items
    final seen = <String>{};
    final uniqueList = <Map<String, dynamic>>[];
    for (final item in list) {
      if (isEngagementOnlyNotification(item)) continue;
      final title = item['title']?.toString() ?? '';
      final body = item['body']?.toString() ?? '';
      final key = '$title|$body';
      if (seen.add(key)) {
        uniqueList.add(item);
      }
    }

    uniqueList.sort((a, b) {
      final aDate = a['created_at']?.toString() ?? '';
      final bDate = b['created_at']?.toString() ?? '';
      return bDate.compareTo(aDate);
    });

    // Filter strictly by role: Customers see customer alerts, Providers see provider alerts
    final filtered = uniqueList.where((item) {
      final isProv = isProviderNotificationItem(item);
      return isProvider ? isProv : !isProv;
    }).toList();

    // 4. If filtered notifications is empty, seed appropriate Welcome Notification
    if (filtered.isEmpty && seedWelcomeIfEmpty) {
      final welcome = await _seedWelcomeNotification(
        uuid,
        isProvider: isProvider,
        userName: userName,
      );
      filtered.add(welcome);
    }

    _memoryCache[uuid] = filtered;
    if (uniqueList.length != list.length) {
      await _persistLocal(uuid);
    }
    return filtered;
  }

  Future<Map<String, dynamic>> _seedWelcomeNotification(
    String uuid, {
    bool isProvider = false,
    String? userName,
  }) async {
    final name = (userName != null && userName.isNotEmpty)
        ? userName
        : (isProvider ? 'Partner' : 'there');
    final title =
        isProvider ? 'Welcome to TokenX Provider! 🚀' : 'Welcome to TokenX! 🎉';
    final body = isProvider
        ? 'Welcome $name! Your digital queue is now live. Customers across Chhattisgarh can now book slots, and you can manage live tokens smoothly.'
        : 'Welcome $name! Your smart queue & appointment manager is ready. Discover trusted local providers, book tokens, and track queues live without waiting.';

    return createNotification(
      userId: uuid,
      title: title,
      body: body,
      type: 'System',
      role: isProvider ? 'provider' : 'customer',
      showInSystemBar: false,
    );
  }

  /// Mark single notification as read
  Future<void> markAsRead(String id, {required String userId}) async {
    final uuid = _normalizeUserId(userId);
    final userList = _memoryCache[uuid];
    if (userList != null) {
      for (final item in userList) {
        if (item['id']?.toString() == id) {
          item['is_read'] = true;
          break;
        }
      }
      await _persistLocal(uuid);
    }

    if (!skipRemoteForTesting) {
      try {
        final url = Uri.parse('$kInsforgeUrl/rest/v1/notifications?id=eq.$id');
        await http
            .patch(
              url,
              headers: {
                'apikey': kInsforgeServiceRoleKey,
                'Authorization': 'Bearer $kInsforgeServiceRoleKey',
                'Content-Type': 'application/json',
                'Prefer': 'return=minimal',
              },
              body: jsonEncode({'is_read': true}),
            )
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }

    _updateController.add(uuid);
  }

  /// Mark all notifications as read for user
  Future<void> markAllAsRead(
    String userId, {
    List<String> extraUserIds = const [],
  }) async {
    final targetUuids = <String>{_normalizeUserId(userId)};
    for (final extra in extraUserIds) {
      if (extra.trim().isNotEmpty) {
        targetUuids.add(_normalizeUserId(extra.trim()));
      }
    }

    for (final uuid in targetUuids) {
      final userList = _memoryCache[uuid];
      if (userList != null) {
        for (final item in userList) {
          item['is_read'] = true;
        }
        await _persistLocal(uuid);
      }

      if (!skipRemoteForTesting) {
        try {
          final url = Uri.parse(
              '$kInsforgeUrl/rest/v1/notifications?user_id=eq.$uuid&is_read=eq.false');
          await http
              .patch(
                url,
                headers: {
                  'apikey': kInsforgeServiceRoleKey,
                  'Authorization': 'Bearer $kInsforgeServiceRoleKey',
                  'Content-Type': 'application/json',
                  'Prefer': 'return=minimal',
                },
                body: jsonEncode({'is_read': true}),
              )
              .timeout(const Duration(seconds: 4));
        } catch (_) {}
      }
    }

    _updateController.add(_normalizeUserId(userId));
  }

  /// Delete notification
  Future<void> deleteNotification(String id, {required String userId}) async {
    final uuid = _normalizeUserId(userId);
    final userList = _memoryCache[uuid];
    if (userList != null) {
      userList.removeWhere((item) => item['id']?.toString() == id);
      await _persistLocal(uuid);
    }

    if (!skipRemoteForTesting) {
      try {
        final url = Uri.parse('$kInsforgeUrl/rest/v1/notifications?id=eq.$id');
        await http
            .delete(
              url,
              headers: {
                'apikey': kInsforgeServiceRoleKey,
                'Authorization': 'Bearer $kInsforgeServiceRoleKey',
              },
            )
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }

    _updateController.add(uuid);
  }

  Future<void> _persistLocal(String uuid) async {
    final list = _memoryCache[uuid] ?? [];
    try {
      await LocalStorageHelper.setString('notifs_$uuid', jsonEncode(list));
    } catch (_) {}
  }

  // ───────────────────────────────────────────────────────────────────────────
  //  CONVENIENCE EVENT DISPATCHERS
  // ───────────────────────────────────────────────────────────────────────────

  /// Triggered when a new booking is created
  Future<void> notifyBookingCreated({
    required String customerId,
    required String providerId,
    required String tokenDisplay,
    required String service,
    required String providerName,
    required String customerName,
    required String date,
    double amountPaid = 0.0,
  }) async {
    // 1. Customer: Booking Done
    await createNotification(
      userId: customerId,
      title: 'Token Booked Successfully! 🎟',
      body:
          'Your token $tokenDisplay is confirmed with $providerName for $service on $date.',
      type: 'Booking',
      role: 'customer',
      metadata: {'token': tokenDisplay, 'provider_id': providerId},
    );

    // 2. Customer: Payment Done (if amount > 0)
    if (amountPaid > 0) {
      await createNotification(
        userId: customerId,
        title: 'Payment Successful! 💳',
        body:
            'Paid ₹${amountPaid.toStringAsFixed(2)} for Token $tokenDisplay with $providerName.',
        type: 'Payment',
        role: 'customer',
        metadata: {'amount': amountPaid, 'token': tokenDisplay},
      );
    }

    // 3. Provider: New Token Issued
    await createNotification(
      userId: providerId,
      title: 'New Token Issued! 📋',
      body: '$customerName booked Token $tokenDisplay for $service on $date.',
      type: 'Booking',
      role: 'provider',
      metadata: {'token': tokenDisplay, 'customer_id': customerId},
    );

    // 4. Provider: Payment Received (if amount > 0)
    if (amountPaid > 0) {
      await createNotification(
        userId: providerId,
        title: 'Payment Received! 💰',
        body:
            'Received ₹${amountPaid.toStringAsFixed(2)} for Token $tokenDisplay from $customerName.',
        type: 'Payment',
        role: 'provider',
        metadata: {'amount': amountPaid, 'token': tokenDisplay},
      );
    }
  }

  /// Triggered when provider calls a customer's token (`in_progress`)
  Future<void> notifyQueueTurnCalling({
    required String customerId,
    required String tokenDisplay,
    required String providerName,
    String? service,
    String? bookingId,
  }) async {
    if (customerId.trim().isEmpty) return;
    final serviceNote =
        (service != null && service.trim().isNotEmpty) ? ' ($service)' : '';
    await createNotification(
      userId: customerId,
      title: "It's Your Turn Now! 🔔",
      body:
          'Token $tokenDisplay$serviceNote at $providerName is now being served. Please proceed to the counter!',
      type: 'Queue',
      role: 'customer',
      metadata: {
        if (bookingId != null) 'booking_id': bookingId,
        'token': tokenDisplay,
        'status': 'in_progress',
      },
    );
  }

  /// Triggered when a customer becomes next in queue (0 people ahead)
  Future<void> notifyQueueNextUp({
    required String customerId,
    required String tokenDisplay,
    required String providerName,
    String? bookingId,
  }) async {
    if (customerId.trim().isEmpty) return;
    await createNotification(
      userId: customerId,
      title: "You're Next in Line! ⏳",
      body:
          'Get ready! Token $tokenDisplay at $providerName is next up in the live queue.',
      type: 'Queue',
      role: 'customer',
      metadata: {
        if (bookingId != null) 'booking_id': bookingId,
        'token': tokenDisplay,
        'status': 'next_up',
      },
    );
  }

  /// Triggered when a token is put on hold or moved back into queue
  Future<void> notifyQueueStatusChanged({
    required String customerId,
    required String tokenDisplay,
    required String providerName,
    required String title,
    required String body,
    String? bookingId,
  }) async {
    if (customerId.trim().isEmpty) return;
    await createNotification(
      userId: customerId,
      title: title,
      body: body,
      type: 'Queue',
      role: 'customer',
      metadata: {
        if (bookingId != null) 'booking_id': bookingId,
        'token': tokenDisplay,
      },
    );
  }

  /// Triggered when an appointment is marked completed
  Future<void> notifyBookingCompleted({
    required String customerId,
    required String providerId,
    required String tokenDisplay,
    required String service,
    required String providerName,
    double? settledAmount,
    String? bookingId,
  }) async {
    final settleText = settledAmount != null
        ? ' (₹${settledAmount.toInt()} settled)'
        : '';
    if (customerId.trim().isNotEmpty) {
      await createNotification(
        userId: customerId,
        title: 'Appointment Completed ✅',
        body:
            'Your appointment for Token $tokenDisplay ($service) with $providerName is complete$settleText. Share a quick review!',
        type: 'Booking',
        role: 'customer',
        metadata: {
          if (bookingId != null) 'booking_id': bookingId,
          'token': tokenDisplay,
          'status': 'completed',
        },
      );
    }
    if (providerId.trim().isNotEmpty) {
      await createNotification(
        userId: providerId,
        title: 'Token Completed ✅',
        body:
            'Token $tokenDisplay for $service has been marked completed$settleText.',
        type: 'Queue',
        role: 'provider',
        metadata: {
          if (bookingId != null) 'booking_id': bookingId,
          'token': tokenDisplay,
          'status': 'completed',
        },
      );
    }
  }

  /// Triggered when an appointment is cancelled
  Future<void> notifyBookingCancelled({
    required String customerId,
    required String providerId,
    required String tokenDisplay,
    required String service,
    required String providerName,
    String? bookingId,
  }) async {
    if (customerId.trim().isNotEmpty) {
      await createNotification(
        userId: customerId,
        title: 'Booking Cancelled ❌',
        body:
            'Your token $tokenDisplay ($service) with $providerName has been cancelled.',
        type: 'Booking',
        role: 'customer',
        metadata: {
          if (bookingId != null) 'booking_id': bookingId,
          'token': tokenDisplay,
          'status': 'cancelled',
        },
      );
    }
    if (providerId.trim().isNotEmpty) {
      await createNotification(
        userId: providerId,
        title: 'Token Cancelled ⚠️',
        body: 'Token $tokenDisplay for $service was cancelled.',
        type: 'Booking',
        role: 'provider',
        metadata: {
          if (bookingId != null) 'booking_id': bookingId,
          'token': tokenDisplay,
          'status': 'cancelled',
        },
      );
    }
  }

  /// Triggered when a provider completes the local ID image check
  Future<void> notifyKycVerified({
    required String providerId,
    String? businessName,
  }) async {
    if (providerId.trim().isEmpty) return;
    final name = (businessName != null && businessName.trim().isNotEmpty)
        ? businessName.trim()
        : 'your practice';
    await createNotification(
      userId: providerId,
      title: 'ID Check Complete! 🛡️',
      body:
          'Your TokenX ID image check for $name is complete. Your provider account is ready — activate your ₹99/yr plan whenever you want to make your store live.',
      type: 'System',
      role: 'provider',
      metadata: {'action': 'kyc_verified'},
    );
  }

  /// Triggered when an appointment is postponed/rescheduled
  Future<void> notifyBookingPostponed({
    required String customerId,
    required String providerId,
    required String tokenDisplay,
    required String providerName,
    required String customerName,
    required String newDate,
  }) async {
    // Customer
    await createNotification(
      userId: customerId,
      title: 'Appointment Rescheduled 🔄',
      body:
          'Your appointment for Token $tokenDisplay with $providerName was rescheduled to $newDate.',
      type: 'Booking',
      role: 'customer',
    );

    // Provider
    if (providerId.isNotEmpty) {
      await createNotification(
        userId: providerId,
        title: 'Appointment Rescheduled 🔄',
        body: '$customerName rescheduled Token $tokenDisplay to $newDate.',
        type: 'Booking',
        role: 'provider',
      );
    }
  }

  /// Triggered when a booking expires
  Future<void> notifyBookingExpired({
    required String customerId,
    required String providerId,
    required String tokenDisplay,
    required String service,
    required String providerName,
    String? customerName,
    String? bookingId,
  }) async {
    // Customer
    await createNotification(
      userId: customerId,
      title: 'Token Expired ⏰',
      body:
          'Your token $tokenDisplay for $service with $providerName was unattended and has expired.',
      type: 'Booking',
      role: 'customer',
      metadata: {
        if (bookingId != null) 'booking_id': bookingId,
        'token': tokenDisplay,
      },
    );

    // Provider
    if (providerId.isNotEmpty) {
      await createNotification(
        userId: providerId,
        title: 'Token Expired ⚠️',
        body:
            'Token $tokenDisplay for $service (${customerName ?? 'Customer'}) has expired.',
        type: 'Booking',
        role: 'provider',
        metadata: {
          if (bookingId != null) 'booking_id': bookingId,
          'token': tokenDisplay,
        },
      );
    }
  }

  /// Triggered when a review is submitted
  Future<void> notifyReviewSubmitted({
    required String providerId,
    required String customerId,
    required String providerName,
    required String customerName,
    required double rating,
    String? comment,
  }) async {
    // Provider
    await createNotification(
      userId: providerId,
      title: 'New Review Received! ⭐',
      body:
          '$customerName rated you ${rating.toStringAsFixed(1)}★: "${(comment != null && comment.isNotEmpty) ? comment : 'Great service!'}"',
      type: 'System',
      role: 'provider',
      metadata: {'rating': rating, 'customer_name': customerName},
    );

    // Customer
    await createNotification(
      userId: customerId,
      title: 'Review Submitted! 🌟',
      body:
          'Thank you for reviewing $providerName! Your rating (${rating.toStringAsFixed(1)}★) helps improve service quality.',
      type: 'System',
      role: 'customer',
    );
  }

  /// Triggered when provider buys / activates membership
  Future<void> notifySubscriptionActivated({
    required String providerId,
    required DateTime expiryDate,
    double amount = kProviderAnnualSubscriptionFee,
  }) async {
    final dateStr = '${expiryDate.day}/${expiryDate.month}/${expiryDate.year}';
    final amtText = amount == 0 ? 'Free Promo' : '₹${amount.toInt()}/yr';
    final periodLabel = amount == 0
        ? 'Pro Provider Promo Membership'
        : 'Annual Pro Provider Membership';
    await createNotification(
      userId: providerId,
      title: 'TokenX Pro Membership Activated! 👑',
      body:
          'Your $periodLabel ($amtText) is active until $dateStr. Your digital storefront & live queue are open to customers.',
      type: 'Payment',
      role: 'provider',
      metadata: {
        'action': 'membership_active',
        'expiry': expiryDate.toIso8601String(),
        'amount': amount,
      },
    );
  }

  /// Triggered when provider subscription is expiring soon
  Future<void> notifySubscriptionExpiring({
    required String providerId,
    required int daysLeft,
    required DateTime expiryDate,
  }) async {
    final dateStr = '${expiryDate.day}/${expiryDate.month}/${expiryDate.year}';
    await createNotification(
      userId: providerId,
      title: 'Membership Expiring Soon! ⚠️',
      body:
          'Your TokenX Pro Membership expires in $daysLeft ${daysLeft == 1 ? "day" : "days"} (on $dateStr). Renew now for ₹${kProviderAnnualSubscriptionFee.toInt()}/yr to keep your store and queue live.',
      type: 'System',
      role: 'provider',
      metadata: {
        'action': 'renew_membership',
        'expiry': expiryDate.toIso8601String(),
      },
    );
  }

  /// Triggered when provider subscription has ended
  Future<void> notifySubscriptionEnded({
    required String providerId,
    required DateTime expiryDate,
  }) async {
    final dateStr = '${expiryDate.day}/${expiryDate.month}/${expiryDate.year}';
    await createNotification(
      userId: providerId,
      title: 'Membership Expired 🔴',
      body:
          'Your TokenX Pro Membership ended on $dateStr. Your storefront has been paused. Tap here to renew for ₹${kProviderAnnualSubscriptionFee.toInt()}/yr and resume receiving customer bookings.',
      type: 'System',
      role: 'provider',
      metadata: {
        'action': 'renew_membership',
        'expiry': expiryDate.toIso8601String(),
      },
    );
  }
}
