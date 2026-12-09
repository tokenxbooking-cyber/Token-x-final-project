import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'insforge_client.dart';
import 'insforge_repository.dart';
import 'local_storage_helper.dart';
import '../globals.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  // In-memory cache by user ID
  static final Map<String, List<Map<String, dynamic>>> _memoryCache = {};
  static final StreamController<String> _updateController =
      StreamController<String>.broadcast();

  static Stream<String> get onUpdate => _updateController.stream;

  String _normalizeUserId(String userId) {
    return isUuid(userId) ? userId : firebaseUidToUuid(userId);
  }

  /// Create and send a notification
  Future<Map<String, dynamic>> createNotification({
    required String userId,
    required String title,
    required String body,
    required String type, // 'Queue', 'Booking', 'Payment', 'System', 'Membership'
    String? role, // 'provider' or 'customer'
    Map<String, dynamic>? metadata,
  }) async {
    final uuid = _normalizeUserId(userId);

    // Ensure memory cache is populated from local storage before checking duplicates
    if (!_memoryCache.containsKey(uuid)) {
      final stored = await LocalStorageHelper.getString('notifs_$uuid');
      if (stored != null && stored.isNotEmpty) {
        try {
          final decoded = jsonDecode(stored) as List;
          _memoryCache[uuid] = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        } catch (_) {
          _memoryCache[uuid] = [];
        }
      } else {
        _memoryCache[uuid] = [];
      }
    }

    final cache = _memoryCache[uuid]!;

    // Deduplication check: Do not add if a notification with identical title & body already exists
    final existingIdx = cache.indexWhere((n) {
      if (metadata != null && metadata.containsKey('booking_id') && n['metadata'] is Map) {
        final existingBId = (n['metadata'] as Map)['booking_id'];
        if (existingBId != null && existingBId == metadata['booking_id'] && n['title'] == title) {
          return true;
        }
      }
      return n['title'] == title && n['body'] == body;
    });

    if (existingIdx != -1) {
      // Already exists! Return existing item without creating a duplicate
      return cache[existingIdx];
    }

    final id = 'notif_${DateTime.now().millisecondsSinceEpoch}_${(1000 + (DateTime.now().microsecond % 9000))}';
    final nowIso = DateTime.now().toIso8601String();

    final determinedRole = role ??
        (title.contains('Provider') ||
                title.contains('Membership') ||
                title.contains('Issued') ||
                title.contains('Received') ||
                body.contains('booked Token')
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

    // 3. Attempt to save to Supabase PostgREST table
    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/notifications');
      await http.post(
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
      );
    } catch (_) {}

    _updateController.add(uuid);
    return item;
  }

  /// Get notifications for a user (with automatic welcome notification if new)
  Future<List<Map<String, dynamic>>> getNotifications(String userId,
      {bool isProvider = false, String? userName}) async {
    final uuid = _normalizeUserId(userId);
    List<Map<String, dynamic>> list = [];

    // 1. Try querying Supabase
    try {
      final url = Uri.parse(
          '$kInsforgeUrl/rest/v1/notifications?user_id=eq.$uuid&order=created_at.desc');
      final res = await http.get(url, headers: {
        'apikey': kInsforgeServiceRoleKey,
        'Authorization': 'Bearer $kInsforgeServiceRoleKey',
      });
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty) {
          list = List<Map<String, dynamic>>.from(decoded);
        }
      }
    } catch (_) {}

    // 2. Load from local cache if Supabase is empty or unavailable
    if (list.isEmpty) {
      if (_memoryCache.containsKey(uuid) && _memoryCache[uuid]!.isNotEmpty) {
        list = List<Map<String, dynamic>>.from(_memoryCache[uuid]!);
      } else {
        final stored = await LocalStorageHelper.getString('notifs_$uuid');
        if (stored != null && stored.isNotEmpty) {
          try {
            final decoded = jsonDecode(stored) as List;
            list = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
            _memoryCache[uuid] = list;
          } catch (_) {}
        }
      }
    }

    // In Provider mode, also look for notifications sent to kDevProviderId or stored under provider ID
    if (isProvider && uuid != kDevProviderId) {
      final provStored = await LocalStorageHelper.getString('notifs_$kDevProviderId');
      if (provStored != null && provStored.isNotEmpty) {
        try {
          final decoded = jsonDecode(provStored) as List;
          list.addAll(decoded.map((e) => Map<String, dynamic>.from(e as Map)));
        } catch (_) {}
      }
    }

    // 3. Clean up duplicates from list so each notification is shown only once
    final seen = <String>{};
    final uniqueList = <Map<String, dynamic>>[];
    for (final item in list) {
      final title = item['title']?.toString() ?? '';
      final body = item['body']?.toString() ?? '';
      final key = '$title|$body';
      if (seen.add(key)) {
        uniqueList.add(item);
      }
    }

    // Filter strictly by role: Customers see customer alerts, Providers see provider alerts
    final filtered = uniqueList.where((item) {
      final r = item['role']?.toString();
      final title = item['title']?.toString() ?? '';
      final body = item['body']?.toString() ?? '';
      final isProv = r == 'provider' ||
          title.contains('Issued') ||
          title.contains('Membership') ||
          title.contains('Provider') ||
          title.contains('Storefront') ||
          title.contains('Partner') ||
          body.contains('booked Token') ||
          body.contains('rescheduled Token') ||
          body.contains('digital queue is now live');
      return isProvider ? isProv : !isProv;
    }).toList();

    // 4. If filtered notifications is empty, seed appropriate Welcome Notification!
    if (filtered.isEmpty) {
      final welcome = await _seedWelcomeNotification(uuid, isProvider: isProvider, userName: userName);
      filtered.add(welcome);
    }

    _memoryCache[uuid] = filtered;
    if (uniqueList.length != list.length) {
      await _persistLocal(uuid);
    }
    return filtered;
  }

  Future<Map<String, dynamic>> _seedWelcomeNotification(String uuid,
      {bool isProvider = false, String? userName}) async {
    final name = (userName != null && userName.isNotEmpty) ? userName : (isProvider ? 'Partner' : 'there');
    final title = isProvider ? 'Welcome to TokenX Provider! 🚀' : 'Welcome to TokenX! 🎉';
    final body = isProvider
        ? 'Welcome $name! Your digital queue is now live. Customers across Chhattisgarh can now book slots, and you can manage live tokens smoothly.'
        : 'Welcome $name! Your smart queue & appointment manager is ready. Discover trusted local providers, book tokens, and track queues live without waiting.';

    return createNotification(
      userId: uuid,
      title: title,
      body: body,
      type: 'System',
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

    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/notifications?id=eq.$id');
      await http.patch(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
          'Content-Type': 'application/json',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({'is_read': true}),
      );
    } catch (_) {}

    _updateController.add(uuid);
  }

  /// Mark all notifications as read for user
  Future<void> markAllAsRead(String userId) async {
    final uuid = _normalizeUserId(userId);
    final userList = _memoryCache[uuid];
    if (userList != null) {
      for (final item in userList) {
        item['is_read'] = true;
      }
      await _persistLocal(uuid);
    }

    try {
      final url = Uri.parse(
          '$kInsforgeUrl/rest/v1/notifications?user_id=eq.$uuid&is_read=eq.false');
      await http.patch(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
          'Content-Type': 'application/json',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({'is_read': true}),
      );
    } catch (_) {}

    _updateController.add(uuid);
  }

  /// Delete notification
  Future<void> deleteNotification(String id, {required String userId}) async {
    final uuid = _normalizeUserId(userId);
    final userList = _memoryCache[uuid];
    if (userList != null) {
      userList.removeWhere((item) => item['id']?.toString() == id);
      await _persistLocal(uuid);
    }

    try {
      final url = Uri.parse('$kInsforgeUrl/rest/v1/notifications?id=eq.$id');
      await http.delete(
        url,
        headers: {
          'apikey': kInsforgeServiceRoleKey,
          'Authorization': 'Bearer $kInsforgeServiceRoleKey',
        },
      );
    } catch (_) {}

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
      body: 'Your token $tokenDisplay is confirmed with $providerName for $service on $date.',
      type: 'Booking',
      metadata: {'token': tokenDisplay, 'provider_id': providerId},
    );

    // 2. Customer: Payment Done (if amount > 0)
    if (amountPaid > 0) {
      await createNotification(
        userId: customerId,
        title: 'Payment Successful! 💳',
        body: 'Paid ₹${amountPaid.toStringAsFixed(2)} via UPI for Token $tokenDisplay with $providerName.',
        type: 'Payment',
        metadata: {'amount': amountPaid, 'token': tokenDisplay},
      );
    }

    // 3. Provider: New Token Issued
    await createNotification(
      userId: providerId,
      title: 'New Token Issued! 📋',
      body: '$customerName booked Token $tokenDisplay for $service on $date.',
      type: 'Booking',
      metadata: {'token': tokenDisplay, 'customer_id': customerId},
    );

    // 4. Provider: Payment Received (if amount > 0)
    if (amountPaid > 0) {
      await createNotification(
        userId: providerId,
        title: 'Payment Received! 💰',
        body: 'Received ₹${amountPaid.toStringAsFixed(2)} for Token $tokenDisplay from $customerName.',
        type: 'Payment',
        metadata: {'amount': amountPaid, 'token': tokenDisplay},
      );
    }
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
      body: 'Your appointment for Token $tokenDisplay with $providerName was rescheduled to $newDate.',
      type: 'Booking',
    );

    // Provider
    if (providerId.isNotEmpty) {
      await createNotification(
        userId: providerId,
        title: 'Appointment Rescheduled 🔄',
        body: '$customerName rescheduled Token $tokenDisplay to $newDate.',
        type: 'Booking',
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
      body: 'Your token $tokenDisplay for $service with $providerName was unattended and has expired.',
      type: 'Booking',
      metadata: {if (bookingId != null) 'booking_id': bookingId, 'token': tokenDisplay},
    );

    // Provider
    if (providerId.isNotEmpty) {
      await createNotification(
        userId: providerId,
        title: 'Token Expired ⚠️',
        body: 'Token $tokenDisplay for $service (${customerName ?? 'Customer'}) has expired.',
        type: 'Booking',
        metadata: {if (bookingId != null) 'booking_id': bookingId, 'token': tokenDisplay},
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
      body: '$customerName rated you ${rating.toStringAsFixed(1)}★: "${(comment != null && comment.isNotEmpty) ? comment : 'Great service!'}"',
      type: 'System',
      metadata: {'rating': rating, 'customer_name': customerName},
    );

    // Customer
    await createNotification(
      userId: customerId,
      title: 'Review Submitted! 🌟',
      body: 'Thank you for reviewing $providerName! Your rating (${rating.toStringAsFixed(1)}★) helps improve service quality.',
      type: 'System',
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
      body: 'Your $periodLabel ($amtText) is active until $dateStr. Your digital storefront & live queue are open to customers.',
      type: 'Payment',
      role: 'provider',
      metadata: {'action': 'membership_active', 'expiry': expiryDate.toIso8601String(), 'amount': amount},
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
      body: 'Your TokenX Pro Membership expires in $daysLeft ${daysLeft == 1 ? "day" : "days"} (on $dateStr). Renew now for ₹${kProviderAnnualSubscriptionFee.toInt()}/yr to keep your store and queue live.',
      type: 'System',
      metadata: {'action': 'renew_membership', 'expiry': expiryDate.toIso8601String()},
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
      body: 'Your TokenX Pro Membership ended on $dateStr. Your storefront has been paused. Tap here to renew for ₹${kProviderAnnualSubscriptionFee.toInt()}/yr and resume receiving customer bookings.',
      type: 'System',
      metadata: {'action': 'renew_membership', 'expiry': expiryDate.toIso8601String()},
    );
  }
}
