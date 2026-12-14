import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/auth_service.dart';
import '../services/local_storage_helper.dart';
import '../services/notification_service.dart';
import '../globals.dart' as g;

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _selectedCategory = 'All';
  List<Map<String, dynamic>> _notifications = [];
  bool _isLoading = true;
  StreamSubscription? _updateSub;
  Timer? _pollingTimer;

  String? _cachedProviderId;
  String? _cachedUserId;

  String get _currentUserId {
    final authId =
        AuthService.currentUser?.id ?? AuthService.currentFirebaseUser?.uid;
    if (authId != null && authId.isNotEmpty) return authId;
    if (_cachedUserId != null && _cachedUserId!.isNotEmpty) {
      return _cachedUserId!;
    }
    if (kDebugMode && g.kDevelopmentAuthBypass) {
      return _isProvider ? g.kDevProviderId : g.kDevCustomerId;
    }
    if (_isProvider && _cachedProviderId != null && _cachedProviderId!.isNotEmpty) {
      return _cachedProviderId!;
    }
    return '00000000-0000-0000-0000-000000000001';
  }

  bool get _isProvider => g.selectedRole != 'Customer';

  @override
  void initState() {
    super.initState();
    _loadNotifications();

    // Listen to real-time local updates
    _updateSub = NotificationService.onUpdate.listen((updatedUid) {
      if (mounted) {
        _loadNotifications(silent: true);
      }
    });

    // Periodic check every 10 seconds
    _pollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) {
        _loadNotifications(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _updateSub?.cancel();
    _pollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadNotifications({bool silent = false}) async {
    if (!silent) setState(() => _isLoading = true);
    try {
      _cachedUserId ??= await LocalStorageHelper.getString('user_id');
      if (_isProvider) {
        _cachedProviderId ??=
            await LocalStorageHelper.getString('active_provider_id');
      }
      final list = await NotificationService().getNotifications(
        _currentUserId,
        isProvider: _isProvider,
        userName: g.userName,
        providerId: _isProvider ? _cachedProviderId : null,
      );
      if (mounted) {
        setState(() {
          _notifications = NotificationService.filterInAppNotifications(list);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  Future<void> _markAllAsRead() async {
    await NotificationService().markAllAsRead(
      _currentUserId,
      extraUserIds: _isProvider && _cachedProviderId != null
          ? [_cachedProviderId!]
          : const [],
    );
    await _loadNotifications(silent: true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("All notifications marked as read"),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _deleteNotification(String id) async {
    await NotificationService().deleteNotification(id, userId: _currentUserId);
    await _loadNotifications(silent: true);
  }

  Future<void> _markAsRead(String id) async {
    await NotificationService().markAsRead(id, userId: _currentUserId);
    await _loadNotifications(silent: true);
  }

  String _formatTime(dynamic createdAt) {
    if (createdAt == null) return 'Just now';
    try {
      final dt = DateTime.parse(createdAt.toString()).toLocal();
      final diff = DateTime.now().difference(dt);

      if (diff.inSeconds < 60) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      if (diff.inDays == 1) return 'Yesterday';
      if (diff.inDays < 7) return '${diff.inDays}d ago';
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return 'Recently';
    }
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _notifications.where((n) => !(n['is_read'] as bool? ?? false)).length;

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _isProvider ? 'Provider Notifications' : 'Notifications',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          if (unreadCount > 0)
            TextButton(
              onPressed: _markAllAsRead,
              child: Text(
                'Read All ($unreadCount)',
                style: GoogleFonts.poppins(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // Filter Chips Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: Colors.white,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', 'Queue', 'Booking', 'Payment', 'System'].map((category) {
                  final isSelected = _selectedCategory == category;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: FilterChip(
                      selected: isSelected,
                      label: Text(
                        category,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected ? Colors.white : const Color(0xFF434654),
                        ),
                      ),
                      selectedColor: const Color(0xFF0052CC),
                      backgroundColor: const Color(0xFFF5F3F3),
                      checkmarkColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide.none,
                      ),
                      onSelected: (bool selected) {
                        setState(() {
                          _selectedCategory = category;
                        });
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE0E0E0)),

          // Notifications List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: () => _loadNotifications(),
                    child: Builder(
                      builder: (context) {
                        final filteredList = _selectedCategory == 'All'
                            ? _notifications
                            : _notifications
                                .where((n) => (n['type']?.toString().toLowerCase() ==
                                    _selectedCategory.toLowerCase()))
                                .toList();

                        if (filteredList.isEmpty) {
                          return _buildEmptyState();
                        }

                        return ListView.builder(
                          padding: const EdgeInsets.all(16.0),
                          itemCount: filteredList.length,
                          itemBuilder: (context, index) {
                            final item = filteredList[index];
                            final String id = item['id']?.toString() ?? '$index';
                            final bool isRead = item['is_read'] as bool? ?? false;
                            final String title = item['title'] ?? 'Notification';
                            final String message = item['body'] ?? '';
                            final String type = item['type'] ?? 'System';
                            final String timeStr = _formatTime(item['created_at']);

                            IconData iconData = Icons.notifications;
                            Color iconColor = const Color(0xFF0052CC);
                            Color iconBgColor = const Color(0xFFE3F2FD);

                            if (type == 'Queue') {
                              iconData = Icons.access_time_filled;
                              iconColor = const Color(0xFF0052CC);
                              iconBgColor = const Color(0xFFE3F2FD);
                            } else if (type == 'Booking') {
                              iconData = Icons.confirmation_number_rounded;
                              iconColor = const Color(0xFF2E7D32);
                              iconBgColor = const Color(0xFFE8F5E9);
                            } else if (type == 'Payment') {
                              iconData = Icons.receipt_long;
                              iconColor = const Color(0xFFED6C02);
                              iconBgColor = const Color(0xFFFFF3E0);
                            } else if (type == 'System') {
                              iconData = Icons.stars_rounded;
                              iconColor = const Color(0xFF7C3AED);
                              iconBgColor = const Color(0xFFF3E8FF);
                            }

                            return Dismissible(
                              key: Key(id),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFD32F2F),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Icon(Icons.delete_outline, color: Colors.white, size: 28),
                              ),
                              onDismissed: (direction) {
                                _deleteNotification(id);
                              },
                              child: GestureDetector(
                                onTap: () {
                                  if (!isRead) _markAsRead(id);
                                },
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: isRead
                                        ? Colors.white
                                        : const Color(0xFFF0F4FF),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isRead
                                          ? Colors.black.withValues(alpha: 0.05)
                                          : const Color(0xFF0052CC).withValues(alpha: 0.3),
                                      width: isRead ? 1 : 1.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.03),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Category Icon
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: iconBgColor,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(iconData, color: iconColor, size: 22),
                                      ),
                                      const SizedBox(width: 14),

                                      // Title, Message & Time
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    title,
                                                    style: GoogleFonts.poppins(
                                                      fontSize: 14,
                                                      fontWeight: isRead
                                                          ? FontWeight.w600
                                                          : FontWeight.bold,
                                                      color: const Color(0xFF1B1C1C),
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  timeStr,
                                                  style: GoogleFonts.poppins(
                                                    fontSize: 11,
                                                    color: const Color(0xFF737685),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              message,
                                              style: GoogleFonts.poppins(
                                                fontSize: 12.5,
                                                color: const Color(0xFF434654),
                                                height: 1.4,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                      // Unread Dot
                                      if (!isRead) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          width: 8,
                                          height: 8,
                                          margin: const EdgeInsets.only(top: 6),
                                          decoration: const BoxDecoration(
                                            color: Color(0xFF0052CC),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.2),
        Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: Color(0xFFE3F2FD),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.notifications_off_outlined,
                  size: 48,
                  color: Color(0xFF0052CC),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'No Notifications',
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'You are all caught up! Updates about your queues,\nbookings, and payments will appear here.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: const Color(0xFF737685),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
