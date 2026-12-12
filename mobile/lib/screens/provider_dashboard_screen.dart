import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/enums.dart';
import '../models/provider_model.dart';
import '../models/job_model.dart';
import '../providers/app_providers.dart';
import '../globals.dart';
import '../services/insforge_repository.dart';
import 'dart:async';
import 'dart:convert';

import 'individual_current_job_screen.dart';
import 'notifications_screen.dart';
import 'individual_my_services_screen.dart';
import 'package:image_picker/image_picker.dart';
import '../services/auth_service.dart';
import '../services/map_config.dart';
import '../services/image_upload_service.dart';
import '../services/local_storage_helper.dart';
import '../services/notification_service.dart';
import 'login_screen.dart';
import 'home_screen.dart';
import 'role_selection_screen.dart';
import '../services/permissions_service.dart';
import '../services/app_update_service.dart';
import '../services/crash_shield_service.dart';
import '../services/upi_payment_helper.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Mock data for the dashboard (used in dev bypass mode)
// ─────────────────────────────────────────────────────────────────────────────
class _MockToken {
  final String id, token, name, service, time, phone;
  final String? address;
  final bool isPaid, isEmergency;
  _TokenStatus status;

  _MockToken({
    required this.id,
    required this.token,
    required this.name,
    required this.service,
    required this.time,
    required this.phone,
    this.address,
    this.isPaid = true,
    this.isEmergency = false,
    this.status = _TokenStatus.waiting,
  });
}

enum _TokenStatus { serving, waiting, completed, held }

// ─────────────────────────────────────────────────────────────────────────────
//  Provider Dashboard
// ─────────────────────────────────────────────────────────────────────────────
class ProviderDashboardScreen extends ConsumerStatefulWidget {
  final int initialTab;
  const ProviderDashboardScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<ProviderDashboardScreen> createState() =>
      _ProviderDashboardScreenState();
}

class _ProviderDashboardScreenState
    extends ConsumerState<ProviderDashboardScreen>
    with TickerProviderStateMixin {
  late int _selectedTab;

  // Provider state
  bool _isQueueOpen = false;
  ProviderWorkType _workType = ProviderWorkType.queue;

  bool get _isMembershipActive =>
      isProviderMembershipActive || (_currentProvider?.isVerified ?? false);

  void _toggleQueueOpen(bool targetState) {
    if (targetState && !_isMembershipActive) {
      _showMembershipPaywallDialog();
      return;
    }
    setState(() => _isQueueOpen = targetState);
    if (_loadedProviderId != null) {
      ProviderRepository().setOpenStatus(_loadedProviderId!, _isQueueOpen);
    }
    _snack(_isQueueOpen ? '● Store & Queue OPEN' : '🔒 Store & Queue CLOSED');
  }

  // Mock queue tokens (simulating real data)
  final List<_MockToken> _tokens = [];

  // Task-mode mock job
  final IndividualCurrentJobModel _taskJob = IndividualCurrentJobModel(
    id: '1',
    customerName: 'Rohit Sahu',
    customerAvatarUrl: '',
    customerPhone: '9988776655',
    serviceName: 'Pipe Repair',
    address: 'Shankar Nagar, Raipur, CG',
    customerNote: 'Leaking pipe near kitchen sink, urgent.',
    distanceKm: 3.2,
    status: JobStatus.inProgress,
    scheduledTime: DateTime.now(),
    bookingTime: '11:00 AM',
    estimatedDurationMinutes: 45,
    estimatedEarnings: 500.0,
  );

  // Earnings data
  ProviderModel? _currentProvider;
  double _todayEarnings = 0;
  double _pendingSettlement = 0;
  double _weekEarnings = 0;
  int _tokensServedToday = 0;
  String? _loadedProviderId;
  List<Map<String, dynamic>> _rawBookings = [];
  List<Map<String, dynamic>> _reviews = [];
  double _effectiveRating = 5.0;
  int _scheduleWeekOffset = 0;
  int _selectedScheduleDay = DateTime.now().weekday - 1;

  // Animation controllers
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    _persistActiveSession();
    _selectedTab = widget.initialTab;
    _isQueueOpen = isProviderMembershipPaid;
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.8, end: 1.2).animate(_pulseCtrl);
    
    _persistActiveSession();
    _checkMembershipExpiry();
    _fetchDashboardData();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppPermissionsService.instance.requestStartupPermissionsIfNeeded();
      if (mounted) {
        AppUpdateService.instance.checkForUpdatesSafely(context);
      }
    });
    _pollingTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      _fetchDashboardData();
    });
  }

  Future<void> _persistActiveSession() async {
    try {
      await LocalStorageHelper.setString('is_logged_in', 'true');
      await LocalStorageHelper.setString('last_active_role', 'Individual Service Provider');
      if (userFullName.isNotEmpty) {
        await LocalStorageHelper.setString('user_full_name', userFullName);
      }
      if (userEmail.isNotEmpty) {
        await LocalStorageHelper.setString('user_email', userEmail);
      }
      if (userPhone.isNotEmpty) {
        await LocalStorageHelper.setString('user_phone', userPhone);
      }
      final uid = AuthService.currentUser?.id ?? AuthService.currentFirebaseUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        await LocalStorageHelper.setString('user_id', uid);
      }
    } catch (_) {}
  }

  Future<void> _checkMembershipExpiry() async {
    try {
      final paidStr = await LocalStorageHelper.getString('provider_membership_paid');
      final expiryStr = await LocalStorageHelper.getString('provider_membership_expiry');
      final purchasedStr = await LocalStorageHelper.getString('provider_membership_purchased');
      final histStr = await LocalStorageHelper.getString('provider_membership_history');
      if (purchasedStr != null && purchasedStr.isNotEmpty) {
        providerMembershipPurchasedDate = DateTime.tryParse(purchasedStr);
      }
      if (histStr != null && histStr.isNotEmpty) {
        try {
          final list = jsonDecode(histStr) as List;
          providerMembershipHistory = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        } catch (_) {}
      }

      if (paidStr == 'true' || isProviderMembershipPaid) {
        DateTime? exp;
        if (expiryStr != null && expiryStr.isNotEmpty) {
          exp = DateTime.tryParse(expiryStr);
        }
        final now = DateTime.now();

        if (exp == null) {
          exp = now.add(const Duration(days: kProviderSubscriptionDurationDays));
          await LocalStorageHelper.setString('provider_membership_expiry', exp.toIso8601String());
          await LocalStorageHelper.setString('provider_membership_paid', 'true');
        }
        providerMembershipExpiryDate = exp;

        if (exp.isBefore(now)) {
          // Subscription has ended!
          isProviderMembershipPaid = false;
          _isQueueOpen = false;
          await LocalStorageHelper.setString('provider_membership_paid', 'false');
          if (_loadedProviderId != null) {
            await ProviderRepository().updateProvider(_loadedProviderId!, {
              'is_active': false,
              'is_open': false,
            });
            await ProviderRepository().setOpenStatus(_loadedProviderId!, false);
            await NotificationService().notifySubscriptionEnded(
              providerId: _loadedProviderId!,
              expiryDate: exp,
            );
          }
        } else {
          isProviderMembershipPaid = true;
          // Ensure membership history contains active entry if empty
          if (providerMembershipHistory.isEmpty) {
            providerMembershipHistory.add({
              'id': 'MEM-${now.millisecondsSinceEpoch}',
              'plan': providerMembershipPlanName,
              'amount': kProviderAnnualSubscriptionFee,
              'purchased_at': exp.subtract(const Duration(days: kProviderSubscriptionDurationDays)).toIso8601String(),
              'valid_from': exp.subtract(const Duration(days: kProviderSubscriptionDurationDays)).toIso8601String(),
              'valid_until': exp.toIso8601String(),
              'status': 'ACTIVE',
              'payment_method': 'TokenX Pay',
              'transaction_ref': 'TXN-${now.millisecondsSinceEpoch}',
            });
            await LocalStorageHelper.setString(
                'provider_membership_history', jsonEncode(providerMembershipHistory));
          }
          final daysLeft = providerMembershipDaysRemaining;
          if (daysLeft <= 3 && _loadedProviderId != null) {
            await NotificationService().notifySubscriptionExpiring(
              providerId: _loadedProviderId!,
              daysLeft: daysLeft,
              expiryDate: exp,
            );
          }
        }
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _recordMembershipActivation({
    required double amount,
    int durationDays = kProviderSubscriptionDurationDays,
    String? promoCode,
    String? transactionRef,
    String? paymentMethod,
  }) async {
    final now = DateTime.now();
    final expiry = now.add(Duration(days: durationDays));

    isProviderMembershipPaid = true;
    providerMembershipPurchasedDate = now;
    providerMembershipExpiryDate = expiry;
    _isQueueOpen = true;

    final historyItem = <String, dynamic>{
      'id': 'MEM-${now.millisecondsSinceEpoch}',
      'plan': providerMembershipPlanName,
      'amount': amount,
      'purchased_at': now.toIso8601String(),
      'valid_from': now.toIso8601String(),
      'valid_until': expiry.toIso8601String(),
      'status': 'ACTIVE',
      'payment_method': paymentMethod ?? 'TokenX Pay',
      'transaction_ref': transactionRef ?? 'SUB-${now.millisecondsSinceEpoch}',
      if (promoCode != null) 'promo_code': promoCode,
    };

    // Mark previous active records as renewed
    for (final h in providerMembershipHistory) {
      if (h['status'] == 'ACTIVE') {
        h['status'] = 'RENEWED';
      }
    }
    providerMembershipHistory.insert(0, historyItem);

    await LocalStorageHelper.setString('provider_membership_paid', 'true');
    await LocalStorageHelper.setString('provider_membership_expiry', expiry.toIso8601String());
    await LocalStorageHelper.setString('provider_membership_purchased', now.toIso8601String());
    await LocalStorageHelper.setString(
        'provider_membership_history', jsonEncode(providerMembershipHistory));
    if (promoCode != null) {
      await LocalStorageHelper.setString('provider_membership_promo', promoCode);
    }

    final pid = _loadedProviderId ?? kDevProviderId;
    try {
      await ProviderRepository().updateProvider(pid, {
        'is_active': true,
        'is_open': true,
        'is_verified': true,
      });
      await ProviderRepository().setOpenStatus(pid, true);
    } catch (_) {}

    try {
      await NotificationService().notifySubscriptionActivated(
        providerId: pid,
        expiryDate: expiry,
        amount: amount,
      );
    } catch (_) {}

    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant ProviderDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      setState(() {
        _selectedTab = widget.initialTab;
      });
    }
  }

  Future<void> _fetchDashboardData([String? targetProviderId]) async {
    try {
      String? pid = targetProviderId ?? _loadedProviderId;
      if (pid == null) {
        final profileId = ref.read(currentProviderIdProvider);
        if (profileId != null) {
          final prov = await ProviderRepository().getByProfileId(profileId, email: userEmail);
          if (prov != null) {
            pid = prov['id'] as String?;
          }
        }
      }
      pid ??= kDevProviderId;
      _loadedProviderId = pid;

      final bookings = await BookingRepository().getProviderBookings(pid);
      List<Map<String, dynamic>> revs = [];
      try {
        revs = await ReviewRepository().getReviewsByProvider(pid);
      } catch (_) {}

      double calculatedRating = 5.0;
      if (revs.isNotEmpty) {
        double sum = 0;
        for (final r in revs) {
          sum += (double.tryParse(r['rating']?.toString() ?? '5') ?? 5.0);
        }
        calculatedRating = sum / revs.length;

        // Sync rating back to database providers table if possible
        if (pid != kDevProviderId) {
          try {
            await ProviderRepository().updateRating(pid, calculatedRating);
          } catch (_) {}
        }
      }

      final statusMap = {
        'upcoming': _TokenStatus.waiting,
        'in_progress': _TokenStatus.serving,
        'completed': _TokenStatus.completed,
        'postponed': _TokenStatus.held,
      };

      final todayStr = DateTime.now().toIso8601String().substring(0, 10);

      // LIVE QUEUE: only include today's appointments that are active/completed today
      // Past-date appointments (like previous weeks) belong in History/Schedule, NOT today's live queue!
      final liveBookings = bookings.where((b) {
        final qd = b['queue_date']?.toString();
        final cd = b['created_at']?.toString();
        final isToday = (qd != null && qd.startsWith(todayStr)) ||
            (cd != null && cd.startsWith(todayStr));
        final status = b['status'] as String? ?? '';
        final isExpiredOrCancelled = status == 'expired' || status == 'cancelled';
        return isToday && !isExpiredOrCancelled;
      }).toList();

      final newTokens = liveBookings.map((b) {
        final rawNotes = b['notes']?.toString() ?? '';
        String? visitAddress;
        if (rawNotes.startsWith('Address:')) {
          visitAddress = rawNotes
              .split(' | ')
              .first
              .replaceFirst('Address:', '')
              .trim();
        }
        return _MockToken(
          id: b['id'] as String,
          token: 'T-${b['token_number'] ?? b['token_display'] ?? ''}',
          name: (b['profiles']?['full_name'] as String?) ??
              (b['customer_name'] as String?) ??
              'Customer',
          service: b['service'] as String? ?? 'Service',
          time: 'Now',
          phone: (b['profiles']?['phone'] as String?) ?? '',
          address: visitAddress,
          isPaid: b['status'] == 'completed' || b['fee_paid'] != null,
          isEmergency: b['notes']?.toString().toLowerCase().contains('emergency') ?? false,
          status: statusMap[b['status']] ?? _TokenStatus.waiting,
        );
      }).toList();

      int completedCount = 0;
      double earnedToday = 0;
      double earnedThisWeek = 0;
      double pendingAmt = 0;

      final now = DateTime.now();
      final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
      final startOfWeekDate = DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day);

      for (final b in bookings) {
        final amt = _getBookingProviderAmount(b);
        final status = b['status'] as String? ?? '';
        final qd = b['queue_date']?.toString();
        final cd = b['created_at']?.toString();
        final isToday = (qd != null && qd.startsWith(todayStr)) ||
            (cd != null && cd.startsWith(todayStr));

        bool isThisWeek = false;
        try {
          final dateStr = qd ?? cd;
          if (dateStr != null) {
            final parsedDate = DateTime.tryParse(dateStr);
            if (parsedDate != null && parsedDate.isAfter(startOfWeekDate.subtract(const Duration(seconds: 1)))) {
              isThisWeek = true;
            }
          }
        } catch (_) {}

        if (status == 'completed') {
          // STRICT: Count only tokens actually completed TODAY
          if (isToday) {
            completedCount++;
            earnedToday += amt;
          }
          if (isThisWeek) {
            earnedThisWeek += amt;
          }
        } else if (status == 'upcoming' ||
            status == 'in_progress' ||
            status == 'postponed') {
          if (isToday) {
            pendingAmt += amt;
          }
        }
      }

      if (mounted) {
        setState(() {
          _rawBookings = bookings;
          _reviews = revs;
          _effectiveRating = calculatedRating;
          _tokens.clear();
          _tokens.addAll(newTokens);
          _tokensServedToday = completedCount;
          _todayEarnings = earnedToday;
          _pendingSettlement = pendingAmt;
          _weekEarnings = earnedThisWeek;
        });
      }
    } catch (e) {
      // Ignore poll errors
    }
  }

  double _getBookingProviderAmount(Map<String, dynamic> b, [ProviderModel? provider]) {
    final prov = provider ?? _currentProvider;
    final explicitSettled = (b['provider_settled_amount'] as num?)?.toDouble();
    if (explicitSettled != null && explicitSettled > 0) return explicitSettled;

    // Check notes for settled amount: e.g. "Settled ₹500"
    final notes = b['notes']?.toString() ?? '';
    final match = RegExp(r'Settled ₹?(\d+)').firstMatch(notes);
    if (match != null) {
      final parsed = double.tryParse(match.group(1)!);
      if (parsed != null && parsed > 0) return parsed;
    }

    final totalAmt = (b['total_amount'] as num?)?.toDouble();
    // Amounts <= 20 were customer TokenX booking fees from test runs, not provider fee!
    if (totalAmt != null && totalAmt > 20.0) return totalAmt;

    final rate = prov?.hourlyRate ?? 500.0;
    if (rate > 20.0) return rate;

    return 500.0;
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  // ── Queue helpers ──────────────────────────────────────────────────────────
  _MockToken? get _servingToken =>
      _tokens.where((t) => t.status == _TokenStatus.serving).firstOrNull;

  List<_MockToken> get _waitingTokens =>
      _tokens.where((t) => t.status == _TokenStatus.waiting).toList();

  List<_MockToken> get _heldTokens =>
      _tokens.where((t) => t.status == _TokenStatus.held).toList();

  List<_MockToken> get _completedTokens =>
      _tokens.where((t) => t.status == _TokenStatus.completed).toList();

  Future<bool> _showCompleteAndSettleDialog({
    required String bookingId,
    required String tokenDisplay,
    required String customerName,
    required String service,
    required double defaultAmount,
  }) async {
    final b = _rawBookings.firstWhere((bk) => bk['id'] == bookingId, orElse: () => <String, dynamic>{});
    if (b['status'] == 'expired' || isBookingExpired(b)) {
      _snack('⚠️ Expired appointments cannot be completed.');
      return false;
    }

    final amountCtrl =
        TextEditingController(text: defaultAmount.toInt().toString());
    bool markSettled = true;
    String paymentMethod = 'UPI QR'; // 'UPI QR' or 'Cash'

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            actionsPadding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.circle,
                      color: Color(0xFF059669), size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Complete & Settle',
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold, fontSize: 18),
                      ),
                      Text(
                        '$tokenDisplay · $customerName',
                        style: GoogleFonts.poppins(
                            fontSize: 12, color: const Color(0xFF737685)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F6FA),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Service',
                            style: GoogleFonts.poppins(
                                fontSize: 13,
                                color: const Color(0xFF737685))),
                        Text(service,
                            style: GoogleFonts.poppins(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Settle customer payment checkbox
                  InkWell(
                    onTap: () {
                      setDialogState(() {
                        markSettled = !markSettled;
                      });
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: markSettled
                            ? const Color(0xFF059669).withValues(alpha: 0.08)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: markSettled
                              ? const Color(0xFF059669)
                              : const Color(0xFFE5E7EB),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            markSettled
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            color: markSettled
                                ? const Color(0xFF059669)
                                : const Color(0xFF9CA3AF),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Mark Customer Payment as Settled',
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: markSettled
                                        ? const Color(0xFF059669)
                                        : const Color(0xFF1B1C1C),
                                  ),
                                ),
                                Text(
                                  'Customer paid directly to you via UPI QR or Cash',
                                  style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      color: const Color(0xFF737685)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (markSettled) ...[
                    Text(
                      'Customer Service Fee Received (₹)',
                      style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1B1C1C)),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.currency_rupee, size: 18),
                        hintText: '500',
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Payment Method',
                      style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1B1C1C)),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        ChoiceChip(
                          label: const Text('UPI QR'),
                          selected: paymentMethod == 'UPI QR',
                          onSelected: (val) {
                            if (val) {
                              setDialogState(() => paymentMethod = 'UPI QR');
                            }
                          },
                          selectedColor:
                              const Color(0xFF0052CC).withValues(alpha: 0.15),
                          labelStyle: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: paymentMethod == 'UPI QR'
                                ? const Color(0xFF0052CC)
                                : const Color(0xFF737685),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Cash'),
                          selected: paymentMethod == 'Cash',
                          onSelected: (val) {
                            if (val) {
                              setDialogState(() => paymentMethod = 'Cash');
                            }
                          },
                          selectedColor:
                              const Color(0xFF059669).withValues(alpha: 0.15),
                          labelStyle: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: paymentMethod == 'Cash'
                                ? const Color(0xFF059669)
                                : const Color(0xFF737685),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: Text('Cancel',
                    style: GoogleFonts.poppins(
                        color: const Color(0xFF737685),
                        fontWeight: FontWeight.w600)),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogCtx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(
                  'Confirm & Complete',
                  style: GoogleFonts.poppins(
                      color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed == true) {
      final double settledAmt = markSettled
          ? (double.tryParse(amountCtrl.text.trim()) ?? defaultAmount)
          : defaultAmount;

      // Optimistically update local booking record so screen updates immediately
      final bIdx = _rawBookings.indexWhere((b) => b['id'] == bookingId);
      if (bIdx != -1) {
        _rawBookings[bIdx]['status'] = 'completed';
        _rawBookings[bIdx]['notes'] = 'Settled ₹${settledAmt.toInt()} via $paymentMethod';
        _rawBookings[bIdx]['provider_settled_amount'] = settledAmt;
      }

      await BookingRepository().updateStatus(
        bookingId,
        'completed',
        providerSettledAmount: settledAmt,
      );

      await _fetchDashboardData();
      HapticFeedback.mediumImpact();
      if (mounted) {
        _snack(markSettled
            ? '● Appointment completed & ₹${settledAmt.toInt()} payment settled ($paymentMethod)!'
            : '● Appointment marked as completed!');
      }
      return true;
    }
    return false;
  }

  void _completeServingToken() async {
    final serv = _servingToken;
    if (serv == null) return;

    final rate = (_currentProvider?.hourlyRate != null &&
            _currentProvider!.hourlyRate! > 20)
        ? _currentProvider!.hourlyRate!
        : 500.0;

    await _showCompleteAndSettleDialog(
      bookingId: serv.id,
      tokenDisplay: serv.token,
      customerName: serv.name,
      service: serv.service,
      defaultAmount: rate,
    );
  }

  void _callNext() async {
    final serv = _servingToken;
    final nextWait = _waitingTokens.firstOrNull ?? _heldTokens.firstOrNull;

    if (serv != null) {
      final rate = (_currentProvider?.hourlyRate != null &&
              _currentProvider!.hourlyRate! > 20)
          ? _currentProvider!.hourlyRate!
          : 500.0;

      final success = await _showCompleteAndSettleDialog(
        bookingId: serv.id,
        tokenDisplay: serv.token,
        customerName: serv.name,
        service: serv.service,
        defaultAmount: rate,
      );

      if (!success) {
        // Provider cancelled completion dialog
        return;
      }
    }

    if (nextWait != null) {
      await BookingRepository().updateStatus(nextWait.id, 'in_progress');
      await _fetchDashboardData();
      HapticFeedback.mediumImpact();
      _snack('▶ Now serving ${nextWait.name} (${nextWait.token})');
    } else {
      await _fetchDashboardData();
      _snack('All tokens served for today! 🎉');
    }
  }

  void _resumeToken(_MockToken t) async {
    final serv = _servingToken;
    if (serv != null) {
      await BookingRepository().updateStatus(serv.id, 'postponed');
    }
    await BookingRepository().updateStatus(t.id, 'in_progress');
    _fetchDashboardData();
    HapticFeedback.mediumImpact();
    _snack('▶ Now serving ${t.name}');
  }

  void _holdToken() async {
    final serv = _servingToken;
    if (serv != null) {
      await BookingRepository().updateStatus(serv.id, 'postponed');
      _fetchDashboardData();
      _snack('Token put on hold');
    }
  }

  void _skipToken() async {
    final serv = _servingToken;
    final nextWait = _waitingTokens.firstOrNull ?? _heldTokens.firstOrNull;

    if (serv != null) {
      await BookingRepository().updateStatus(serv.id, 'upcoming'); // Move back to wait
    }
    if (nextWait != null) {
      await BookingRepository().updateStatus(nextWait.id, 'in_progress');
    }
    
    _fetchDashboardData();
    _snack('Token skipped, moved to end');
  }

  void _snack(String msg) {
    final isSuccess = msg.startsWith('●') || msg.contains('settled') || msg.contains('completed') || msg.contains('OPEN');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: isSuccess ? const Color(0xFF059669) : const Color(0xFF0052CC),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                msg.replaceFirst(RegExp(r'^[●✅▶🔒]\s*'), ''),
                style: GoogleFonts.poppins(fontSize: 13, color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final providerAsync = ref.watch(providerProfileProvider);
    return providerAsync.when(
      loading: () => const Scaffold(
          body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  CrashShieldService.friendlyUserMessage(
                    e,
                    fallback: 'Could not load your provider dashboard right now. Please try again or sign in again.',
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    await AuthService.signOut();
                    if (!context.mounted) return;
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (route) => false,
                    );
                  },
                  child: const Text('Sign Out'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (provider) {
        if (provider == null) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Provider not found'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () async {
                      await AuthService.signOut();
                      if (!context.mounted) return;
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                        (route) => false,
                      );
                    },
                    child: const Text('Sign Out & Return to Login'),
                  ),
                ],
              ),
            ),
          );
        }
        return _buildScaffold(provider);
      },
    );
  }

  Widget _buildScaffold(ProviderModel provider) {
    _currentProvider = provider;
    if (_loadedProviderId != provider.id) {
      _loadedProviderId = provider.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _fetchDashboardData(provider.id);
      });
    }

    final tabs = [
      _buildHomeTab(provider),
      _buildQueueTab(),
      _buildScheduleTab(),
      _buildEarningsTab(provider),
      _buildProfileTab(provider),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      body: tabs[_selectedTab],
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  // ── Bottom Nav ─────────────────────────────────────────────────────────────
  Widget _buildBottomNav() {
    const items = [
      (Icons.home_outlined, Icons.home, 'Home'),
      (Icons.confirmation_number_outlined, Icons.confirmation_number, 'Queue'),
      (Icons.calendar_month_outlined, Icons.calendar_month, 'Schedule'),
      (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, 'Earnings'),
      (Icons.person_outline, Icons.person, 'Profile'),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10)],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(items.length, (i) {
              final isSelected = _selectedTab == i;
              final hasAlert = i == 1 && _waitingTokens.isNotEmpty;
              return GestureDetector(
                onTap: () => setState(() => _selectedTab = i),
                child: AnimatedContainer(
                  duration: 200.ms,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF001F5C).withValues(alpha: 0.08)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isSelected ? items[i].$2 : items[i].$1,
                            color: isSelected
                                ? const Color(0xFF001F5C)
                                : const Color(0xFF737685),
                            size: 22,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            items[i].$3,
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w400,
                              color: isSelected
                                  ? const Color(0xFF001F5C)
                                  : const Color(0xFF737685),
                            ),
                          ),
                        ],
                      ),
                      if (hasAlert)
                        Positioned(
                          top: -4,
                          right: -6,
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: const BoxDecoration(
                              color: Color(0xFFBA1A1A),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${_waitingTokens.length}',
                                style: GoogleFonts.poppins(
                                    fontSize: 9,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  TAB 0 — HOME DASHBOARD
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildHomeTab(ProviderModel provider) {
    final isQueue = _workType == ProviderWorkType.queue;
    return CustomScrollView(
      slivers: [
        // ── Header ──────────────────────────────────────────────────────────
        SliverAppBar(
          expandedHeight: 185,
          pinned: true,
          backgroundColor: const Color(0xFF001F5C),
          automaticallyImplyLeading: false,
          actions: [
            IconButton(
              icon: const Icon(Icons.notifications_outlined, color: Colors.white),
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const NotificationsScreen())),
            ),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 50, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text:
                                            'Hello, ${provider.businessName.split(' ').first} ',
                                        style: GoogleFonts.poppins(
                                          color: Colors.white70,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const TextSpan(
                                        text: '👋',
                                        style: TextStyle(fontSize: 14),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  provider.businessName,
                                  style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Builder(builder: (context) {
                                  final displayRating = _reviews.isNotEmpty
                                      ? _effectiveRating
                                      : (provider.rating > 0 ? provider.rating : 5.0);
                                  return Wrap(
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.star,
                                              color: Color(0xFFFFD600), size: 14),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${displayRating.toStringAsFixed(1)} rating',
                                            style: GoogleFonts.poppins(
                                                color: Colors.white70, fontSize: 12),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        '·  ${provider.category}',
                                        style: GoogleFonts.poppins(
                                            color: Colors.white70, fontSize: 12),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (_isMembershipActive)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: const Color(0xFFFFD700), width: 1),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.verified, size: 11, color: Color(0xFFFFD700)),
                                              const SizedBox(width: 3),
                                              Text(
                                                'PRO MEMBER',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.bold,
                                                  color: const Color(0xFFFFD700),
                                                  letterSpacing: 0.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  );
                                }),
                              ],
                            ),
                          ),
                          // Queue Open/Closed Toggle
                          Column(
                            children: [
                              Switch(
                                value: _isQueueOpen,
                                activeColor: const Color(0xFF00E676),
                                onChanged: (v) => _toggleQueueOpen(v),
                              ),
                              Text(
                                _isQueueOpen ? 'Open' : 'Closed',
                                style: GoogleFonts.poppins(
                                  color: _isQueueOpen
                                      ? const Color(0xFF00E676)
                                      : Colors.white54,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // ── Body ─────────────────────────────────────────────────────────────
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _buildMembershipBanner(),
              if (!_isMembershipActive) const SizedBox(height: 12),
              // ── Summary KPI row ────────────────────────────────────────────
              _buildKpiRow().animate().fadeIn(duration: 300.ms),
              const SizedBox(height: 16),

              if (isQueue) ...[
                // ── Next Patient Card ──────────────────────────────────────
                _buildNextPatientCard().animate().fadeIn(delay: 100.ms),
                const SizedBox(height: 16),

                // ── Quick actions ──────────────────────────────────────────
                _buildQuickActionsCard().animate().fadeIn(delay: 150.ms),
                const SizedBox(height: 16),

                // ── Mini live queue ────────────────────────────────────────
                _buildMiniQueueCard().animate().fadeIn(delay: 200.ms),
                const SizedBox(height: 16),
              ] else ...[
                // ── Task mode: status + current job ───────────────────────
                _buildTaskStatusCard().animate().fadeIn(delay: 100.ms),
                const SizedBox(height: 16),
                _buildCurrentTaskCard().animate().fadeIn(delay: 150.ms),
                const SizedBox(height: 16),
              ],

              // ── Today's earnings mini ──────────────────────────────────────
              _buildEarningsMiniCard().animate().fadeIn(delay: 250.ms),
              const SizedBox(height: 16),

              // ── Recent reviews ─────────────────────────────────────────────
              _buildRecentReviewsCard(provider).animate().fadeIn(delay: 300.ms),
              const SizedBox(height: 24),
            ]),
          ),
        ),
      ],
    );
  }

  // ── KPI Summary Row ────────────────────────────────────────────────────────
  Widget _buildKpiRow() {
    return Row(
      children: [
        Expanded(
          child: _kpiCard(
            'Served Today',
            '$_tokensServedToday',
            Icons.check_circle_outline,
            const Color(0xFF059669),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _kpiCard(
            'In Queue',
            '${_waitingTokens.length}',
            Icons.groups_outlined,
            const Color(0xFF0052CC),
            badge: _waitingTokens.isNotEmpty,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _kpiCard(
            "Today's Rev",
            '₹${_todayEarnings.toInt()}',
            Icons.account_balance_wallet_outlined,
            const Color(0xFFD97706),
          ),
        ),
      ],
    );
  }

  Widget _kpiCard(String label, String value, IconData icon, Color color,
      {bool badge = false}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: color.withValues(alpha: 0.12),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 16),
              ),
              if (badge)
                ScaleTransition(
                  scale: _pulseAnim,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                        color: Color(0xFFBA1A1A), shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1B1C1C),
              ),
            ),
          ),
          Text(
            label,
            style: GoogleFonts.poppins(
                fontSize: 10, color: const Color(0xFF737685)),
          ),
        ],
      ),
    );
  }

  // ── Next Patient Card ──────────────────────────────────────────────────────
  Widget _buildNextPatientCard() {
    final serving = _servingToken;
    final next = _waitingTokens.isNotEmpty ? _waitingTokens.first : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF001F5C), Color(0xFF003D9B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'NOW SERVING',
                style: GoogleFonts.poppins(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.white60,
                    letterSpacing: 1.2),
              ),
              if (serving != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E676).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border:
                        Border.all(color: const Color(0xFF00E676), width: 1),
                  ),
                  child: Text(
                    serving.token,
                    style: GoogleFonts.poppins(
                        color: const Color(0xFF00E676),
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (serving != null) ...[
            Text(
              serving.name,
              style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold),
            ),
            Text(
              serving.service,
              style:
                  GoogleFonts.poppins(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _infoChip(Icons.access_time_outlined, serving.time),
                const SizedBox(width: 8),
                _infoChip(Icons.phone_outlined, serving.phone),
                if (serving.isEmergency) ...[
                  const SizedBox(width: 8),
                  _infoChip(Icons.warning_amber_rounded, 'Emergency',
                      color: const Color(0xFFFF5252)),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: _completeServingToken,
                  icon: const Icon(Icons.circle, size: 12),
                  label: const Text('Complete & Settle Payment'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00E676),
                    foregroundColor: const Color(0xFF001F5C),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ] else
            Text(
              _isQueueOpen ? 'No token currently serving' : 'Queue is closed',
              style: GoogleFonts.poppins(
                  color: Colors.white70, fontSize: 16),
            ),
          if (next != null) ...[
            const Divider(color: Colors.white24, height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'UP NEXT',
                      style: GoogleFonts.poppins(
                          color: Colors.white54,
                          fontSize: 10,
                          letterSpacing: 1.2),
                    ),
                    Text(
                      '${next.token} · ${next.name}',
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                ElevatedButton(
                  onPressed: _isQueueOpen ? _callNext : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00E676),
                    foregroundColor: const Color(0xFF001F5C),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    elevation: 0,
                  ),
                  child: Text(
                    'Call Next',
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoChip(IconData icon, String label, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: (color ?? Colors.white).withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color ?? Colors.white70, size: 12),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
                color: color ?? Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }

  // ── Quick Actions Card ─────────────────────────────────────────────────────
  Widget _buildQuickActionsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Queue Controls',
            style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1B1C1C)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _actionBtn(
                  'Call Next',
                  Icons.skip_next_rounded,
                  const Color(0xFF0052CC),
                  _isQueueOpen && _waitingTokens.isNotEmpty
                      ? _callNext
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _actionBtn(
                  'Hold',
                  Icons.pause_circle_outline,
                  const Color(0xFFD97706),
                  _servingToken != null ? _holdToken : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _actionBtn(
                  'Skip',
                  Icons.fast_forward_rounded,
                  const Color(0xFF7C3AED),
                  _servingToken != null && _waitingTokens.isNotEmpty
                      ? _skipToken
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _actionBtn(
                  _isQueueOpen ? 'Close' : 'Open',
                  _isQueueOpen ? Icons.lock_outline : Icons.lock_open_outlined,
                  _isQueueOpen
                      ? const Color(0xFFBA1A1A)
                      : const Color(0xFF059669),
                  () => _toggleQueueOpen(!_isQueueOpen),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Full queue button
          GestureDetector(
            onTap: () => setState(() => _selectedTab = 1),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF001F5C).withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.list_alt,
                      color: Color(0xFF001F5C), size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'Open Full Queue Management',
                    style: GoogleFonts.poppins(
                        color: const Color(0xFF001F5C),
                        fontWeight: FontWeight.w600,
                        fontSize: 13),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_forward,
                      color: Color(0xFF001F5C), size: 14),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBtn(
      String label, IconData icon, Color color, VoidCallback? onTap) {
    final isEnabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: 150.ms,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isEnabled
              ? color.withValues(alpha: 0.12)
              : Colors.grey.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isEnabled
                ? color.withValues(alpha: 0.25)
                : Colors.transparent,
          ),
        ),
        child: Column(
          children: [
            Icon(icon,
                color: isEnabled ? color : const Color(0xFFC3C6D6), size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: isEnabled ? color : const Color(0xFFC3C6D6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Mini Queue Preview ─────────────────────────────────────────────────────
  Widget _buildMiniQueueCard() {
    final preview = _tokens
        .where((t) =>
            t.status == _TokenStatus.serving ||
            t.status == _TokenStatus.waiting)
        .take(4)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Live Queue',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
                GestureDetector(
                  onTap: () => setState(() => _selectedTab = 1),
                  child: Text(
                    'See All →',
                    style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFF0052CC),
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF0EDED)),
          if (preview.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Queue is empty',
                style: GoogleFonts.poppins(color: const Color(0xFF737685)),
              ),
            )
          else
            ...preview.asMap().entries.map((e) {
              final t = e.value;
              final isServing = t.status == _TokenStatus.serving;
              final statusColor =
                  isServing ? const Color(0xFF0052CC) : const Color(0xFF059669);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            t.token,
                            style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: statusColor),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    t.name,
                                    style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF1B1C1C)),
                                  ),
                                  if (t.isEmergency) ...[
                                    const SizedBox(width: 6),
                                    const Icon(Icons.warning_amber_rounded,
                                        color: Color(0xFFBA1A1A), size: 14),
                                  ],
                                ],
                              ),
                              Text(
                                t.service,
                                style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    color: const Color(0xFF737685)),
                              ),
                              if (t.address != null && t.address!.isNotEmpty)
                                Text(
                                  '📍 ${t.address!}',
                                  style: GoogleFonts.poppins(
                                      fontSize: 10.5,
                                      color: const Color(0xFF0052CC)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              isServing ? 'Serving' : 'Waiting',
                              style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: statusColor),
                            ),
                            Text(
                              t.time,
                              style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  color: const Color(0xFF737685)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (e.key < preview.length - 1)
                    const Divider(height: 1, color: Color(0xFFF0EDED)),
                ],
              );
            }),
        ],
      ),
    );
  }

  // ── Task Mode: Status Card ─────────────────────────────────────────────────
  Widget _buildTaskStatusCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _isQueueOpen
            ? const Color(0xFF059669).withValues(alpha: 0.08)
            : const Color(0xFFBA1A1A).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isQueueOpen
              ? const Color(0xFF059669).withValues(alpha: 0.3)
              : const Color(0xFFBA1A1A).withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          ScaleTransition(
            scale: _pulseAnim,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _isQueueOpen
                    ? const Color(0xFF059669)
                    : const Color(0xFFBA1A1A),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _isQueueOpen
                  ? 'You are AVAILABLE for new bookings'
                  : 'You are OFFLINE — not accepting bookings',
              style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  color: _isQueueOpen
                      ? const Color(0xFF059669)
                      : const Color(0xFFBA1A1A)),
            ),
          ),
          Switch(
            value: _isQueueOpen,
            activeColor: const Color(0xFF059669),
            onChanged: (v) => _toggleQueueOpen(v),
          ),
        ],
      ),
    );
  }

  // ── Task Mode: Current Job ─────────────────────────────────────────────────
  Widget _buildCurrentTaskCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border:
            Border.all(color: const Color(0xFF0052CC).withValues(alpha: 0.25)),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF0052CC).withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0052CC).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'ACTIVE JOB',
                  style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0052CC),
                      letterSpacing: 0.8),
                ),
              ),
              Text(
                '~23 min active',
                style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFFD97706)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor:
                    const Color(0xFF0052CC).withValues(alpha: 0.12),
                child: Text(
                  _taskJob.customerName[0],
                  style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0052CC)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _taskJob.customerName,
                      style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1B1C1C)),
                    ),
                    Text(
                      _taskJob.serviceName,
                      style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF0052CC),
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.location_on_outlined,
                  size: 14, color: Color(0xFF737685)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _taskJob.address,
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: const Color(0xFF434654)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              const IndividualCurrentJobScreen())),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: Text('Open Job',
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Earnings Mini Card ─────────────────────────────────────────────────────
  Widget _buildEarningsMiniCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF004D25), Color(0xFF059669)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Today\'s Earnings',
                    style: GoogleFonts.poppins(
                        color: Colors.white70, fontSize: 12)),
                Text(
                  '₹${_todayEarnings.toInt()}',
                  style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '₹$_pendingSettlement pending',
                        style: GoogleFonts.poppins(
                            color: Colors.white, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => setState(() => _selectedTab = 3),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'View →',
                style: GoogleFonts.poppins(
                    color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Recent Reviews ─────────────────────────────────────────────────────────
  Widget _buildRecentReviewsCard(ProviderModel provider) {
    final ratingToDisplay = _reviews.isNotEmpty
        ? _effectiveRating
        : (provider.rating > 0 ? provider.rating : 5.0);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Recent Reviews',
                    style: GoogleFonts.poppins(
                        fontSize: 15, fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    const Icon(Icons.star,
                        color: Color(0xFFFFD600), size: 14),
                    const SizedBox(width: 4),
                    Text(
                        ratingToDisplay.toStringAsFixed(1),
                        style: GoogleFonts.poppins(
                            fontSize: 13, fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF0EDED)),
          if (_reviews.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.rate_review_outlined,
                        size: 34,
                        color: const Color(0xFF001F5C).withValues(alpha: 0.35)),
                    const SizedBox(height: 8),
                    Text(
                      'No customer reviews yet',
                      style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1B1C1C)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Verified customer ratings & feedback will appear here as appointments are completed.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                          fontSize: 11, color: const Color(0xFF737685)),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._reviews.take(5).map((r) {
              final name = (r['customer_name'] as String?)?.isNotEmpty == true
                  ? (r['customer_name'] as String)
                  : ((r['name'] as String?)?.isNotEmpty == true
                      ? (r['name'] as String)
                      : 'Customer');
              final rating =
                  double.tryParse(r['rating']?.toString() ?? '5') ?? 5.0;
              final comment = (r['comment'] as String?) ?? '';
              final dateRaw = r['created_at']?.toString() ?? '';
              String timeAgo = 'Recently';
              if (dateRaw.isNotEmpty) {
                final dt = DateTime.tryParse(dateRaw);
                if (dt != null) {
                  final diff = DateTime.now().difference(dt);
                  if (diff.inDays == 0) {
                    timeAgo =
                        diff.inHours > 0 ? '${diff.inHours}h ago' : 'Just now';
                  } else if (diff.inDays == 1) {
                    timeAgo = 'Yesterday';
                  } else if (diff.inDays < 30) {
                    timeAgo = '${diff.inDays}d ago';
                  } else {
                    timeAgo = '${dt.day}/${dt.month}/${dt.year}';
                  }
                }
              }

              return Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor:
                          const Color(0xFF0052CC).withValues(alpha: 0.12),
                      child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'C',
                          style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0052CC))),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(name,
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13)),
                              Text(timeAgo,
                                  style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      color: const Color(0xFF737685))),
                            ],
                          ),
                          Row(
                            children: List.generate(5, (starIdx) {
                              return Icon(
                                starIdx < rating.round()
                                    ? Icons.star
                                    : Icons.star_border,
                                size: 13,
                                color: const Color(0xFFFFD600),
                              );
                            }),
                          ),
                          if (comment.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '"$comment"',
                                style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: const Color(0xFF434654)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  TAB 1 — QUEUE MANAGEMENT (Full)
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildQueueTab() {
    final serving = _servingToken;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        automaticallyImplyLeading: false,
        title: Text('Queue Management',
            style: GoogleFonts.poppins(
                color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _isQueueOpen
                  ? const Color(0xFF00E676).withValues(alpha: 0.2)
                  : Colors.white24,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _isQueueOpen
                    ? const Color(0xFF00E676)
                    : Colors.white38,
              ),
            ),
            child: GestureDetector(
              onTap: () => _toggleQueueOpen(!_isQueueOpen),
              child: Text(
                _isQueueOpen ? '● OPEN' : '● CLOSED',
                style: GoogleFonts.poppins(
                    color: _isQueueOpen
                        ? const Color(0xFF00E676)
                        : Colors.white54,
                    fontWeight: FontWeight.bold,
                    fontSize: 12),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildMembershipBanner(),
          // Stats strip
          Container(
            color: const Color(0xFF001F5C),
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _queueStat('Serving', serving != null ? '1' : '0',
                    const Color(0xFF00E676)),
                _queueStat(
                    'Waiting',
                    '${_waitingTokens.length}',
                    _waitingTokens.isNotEmpty
                        ? const Color(0xFFFFD600)
                        : Colors.white54),
                _queueStat(
                    'On Hold',
                    '${_heldTokens.length}',
                    _heldTokens.isNotEmpty
                        ? const Color(0xFFD97706)
                        : Colors.white54),
                _queueStat(
                    'Done', '${_completedTokens.length}', Colors.white54),
              ],
            ),
          ),

          // Quick action strip
          Container(
            color: Colors.white,
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Expanded(
                    child: _actionBtn('Call Next', Icons.skip_next_rounded,
                        const Color(0xFF0052CC),
                        _isQueueOpen && (_waitingTokens.isNotEmpty || _heldTokens.isNotEmpty)
                            ? _callNext
                            : null)),
                const SizedBox(width: 8),
                Expanded(
                    child: _actionBtn('Hold', Icons.pause_circle_outline,
                        const Color(0xFFD97706),
                        _servingToken != null ? _holdToken : null)),
                const SizedBox(width: 8),
                Expanded(
                    child: _actionBtn('Skip', Icons.fast_forward_rounded,
                        const Color(0xFF7C3AED),
                        _servingToken != null && (_waitingTokens.isNotEmpty || _heldTokens.isNotEmpty)
                            ? _skipToken
                            : null)),
              ],
            ),
          ),
          const Divider(height: 1),

          // Token list
          Expanded(
            child: _tokens.isEmpty
                ? Center(
                    child: Text('No tokens today',
                        style: GoogleFonts.poppins(
                            color: const Color(0xFF737685))))
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    itemCount: _tokens.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _buildTokenCard(_tokens[i]),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          // In real app: add walk-in token
          _snack('Walk-in token added');
        },
        backgroundColor: const Color(0xFF0052CC),
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text('Walk-in Token',
            style: GoogleFonts.poppins(
                color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _queueStat(String label, String value, Color color) {
    return Column(
      children: [
        Text(value,
            style: GoogleFonts.poppins(
                color: color, fontSize: 18, fontWeight: FontWeight.bold)),
        Text(label,
            style: GoogleFonts.poppins(
                color: Colors.white54, fontSize: 10)),
      ],
    );
  }

  Widget _buildTokenCard(_MockToken t) {
    Color statusColor;
    String statusLabel;
    switch (t.status) {
      case _TokenStatus.serving:
        statusColor = const Color(0xFF0052CC);
        statusLabel = 'Serving';
        break;
      case _TokenStatus.waiting:
        statusColor = const Color(0xFF059669);
        statusLabel = 'Waiting';
        break;
      case _TokenStatus.completed:
        statusColor = const Color(0xFF737685);
        statusLabel = 'Done';
        break;
      case _TokenStatus.held:
        statusColor = const Color(0xFFD97706);
        statusLabel = 'On Hold';
        break;
    }

    final isServing = t.status == _TokenStatus.serving;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isServing
            ? const Color(0xFFE8F0FE)
            : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isServing
              ? const Color(0xFF0052CC).withValues(alpha: 0.4)
              : const Color(0xFFE4E2E1),
          width: isServing ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2))
        ],
      ),
      child: Row(
        children: [
          // Token badge
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              t.token,
              style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: statusColor),
            ),
          ),
          const SizedBox(width: 12),
          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(t.name,
                        style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1B1C1C))),
                    if (t.isEmergency) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFBA1A1A)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text('SOS',
                            style: GoogleFonts.poppins(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFFBA1A1A))),
                      ),
                    ],
                    if (t.isPaid) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.verified,
                          color: Color(0xFF059669), size: 13),
                    ],
                  ],
                ),
                Text(t.service,
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: const Color(0xFF737685))),
                if (t.address != null && t.address!.isNotEmpty)
                  Text(
                    '📍 ${t.address!}',
                    style: GoogleFonts.poppins(
                        fontSize: 10.5, color: const Color(0xFF0052CC)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                Text(t.time,
                    style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: const Color(0xFF737685))),
              ],
            ),
          ),
          // Status + actions
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(statusLabel,
                    style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: statusColor)),
              ),
              if (isServing) ...[
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: _completeServingToken,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF059669)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Complete & Settle',
                        style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF059669))),
                  ),
                ),
              ] else if (t.status == _TokenStatus.held) ...[
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () => _resumeToken(t),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0052CC)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.play_arrow,
                            size: 12, color: Color(0xFF0052CC)),
                        const SizedBox(width: 2),
                        Text('Resume',
                            style: GoogleFonts.poppins(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF0052CC))),
                      ],
                    ),
                  ),
                ),
              ] else if (t.status == _TokenStatus.waiting) ...[
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () => _resumeToken(t),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0052CC)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Call Now',
                        style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF0052CC))),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  TAB 2 — SCHEDULE
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildScheduleTab() {
    final now = DateTime.now();
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return StatefulBuilder(builder: (context, localSet) {
      final monday = now
          .add(Duration(days: _scheduleWeekOffset * 7))
          .subtract(Duration(days: now.weekday - 1));
      final weekDates = List.generate(7, (i) => monday.add(Duration(days: i)));
      final selectedDayIdx = _selectedScheduleDay.clamp(0, 6);
      final selectedDate = weekDates[selectedDayIdx];
      final dateStr =
          '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';

      // Find real bookings for this provider on selectedDate
      final dayBookings = _rawBookings.where((b) {
        final qd = b['queue_date']?.toString();
        if (qd != null && qd.startsWith(dateStr)) return true;
        final cd = b['created_at']?.toString();
        if (cd != null && cd.startsWith(dateStr)) return true;
        return false;
      }).toList();

      final scheduleItems = dayBookings.map((b) {
        String timeStr = 'Now';
        final cDate = b['created_at']?.toString();
        if (cDate != null) {
          final dt = DateTime.tryParse(cDate);
          if (dt != null) {
            final hour =
                dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
            final ampm = dt.hour >= 12 ? 'PM' : 'AM';
            timeStr =
                '${hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} $ampm';
          }
        }
        final tokenNumber = b['token_number'] ?? b['token_display'] ?? '';
        final name = (b['profiles']?['full_name'] as String?) ??
            (b['customer_name'] as String?) ??
            'Customer';
        final service = (b['service'] as String?) ?? 'Service';
        final status = b['status'] as String? ?? 'upcoming';

        Color color = const Color(0xFF0052CC);
        if (status == 'completed') {
          color = const Color(0xFF059669);
        } else if (status == 'in_progress') {
          color = const Color(0xFF7C3AED);
        } else if (status == 'postponed') {
          color = const Color(0xFFD97706);
        }

        return (
          timeStr,
          '$name (Token #$tokenNumber)',
          service,
          color,
          status,
        );
      }).toList();

      return Scaffold(
        backgroundColor: const Color(0xFFF4F6FA),
        appBar: AppBar(
          backgroundColor: const Color(0xFF001F5C),
          automaticallyImplyLeading: false,
          title: Text('My Schedule',
              style: GoogleFonts.poppins(
                  color: Colors.white, fontWeight: FontWeight.bold)),
          actions: [
            if (_scheduleWeekOffset != 0)
              TextButton(
                onPressed: () {
                  localSet(() {
                    _scheduleWeekOffset = 0;
                    _selectedScheduleDay = now.weekday - 1;
                  });
                },
                child: Text('Today',
                    style: GoogleFonts.poppins(
                        color: const Color(0xFF00E676),
                        fontWeight: FontWeight.bold,
                        fontSize: 13)),
              ),
          ],
        ),
        body: Column(
          children: [
            // Week navigation header
            Container(
              color: const Color(0xFF001F5C),
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left,
                        color: Colors.white, size: 22),
                    onPressed: () => localSet(() => _scheduleWeekOffset--),
                  ),
                  Text(
                    '${_monthName(weekDates[0].month)} ${weekDates[0].year}${weekDates[0].month != weekDates[6].month ? ' - ${_monthName(weekDates[6].month)}' : ''}',
                    style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right,
                        color: Colors.white, size: 22),
                    onPressed: () => localSet(() => _scheduleWeekOffset++),
                  ),
                ],
              ),
            ),

            // Week strip
            Container(
              color: const Color(0xFF001F5C),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(7, (i) {
                  final isSelected = i == selectedDayIdx;
                  final thisDate = weekDates[i];
                  final thisDateStr =
                      '${thisDate.year}-${thisDate.month.toString().padLeft(2, '0')}-${thisDate.day.toString().padLeft(2, '0')}';
                  final hasBookings = _rawBookings.any((b) {
                    final qd = b['queue_date']?.toString();
                    if (qd != null && qd.startsWith(thisDateStr)) return true;
                    final cd = b['created_at']?.toString();
                    if (cd != null && cd.startsWith(thisDateStr)) return true;
                    return false;
                  });

                  return GestureDetector(
                    onTap: () => localSet(() => _selectedScheduleDay = i),
                    child: AnimatedContainer(
                      duration: 150.ms,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.white
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Text(days[i],
                              style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: isSelected
                                      ? const Color(0xFF001F5C)
                                      : Colors.white60)),
                          const SizedBox(height: 4),
                          Text('${thisDate.day}',
                              style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected
                                      ? const Color(0xFF001F5C)
                                      : Colors.white)),
                          if (hasBookings)
                            Container(
                              margin: const EdgeInsets.only(top: 3),
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSelected
                                    ? const Color(0xFF001F5C)
                                    : const Color(0xFF00E676),
                              ),
                            )
                          else
                            const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
            Expanded(
              child: scheduleItems.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0052CC)
                                    .withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.event_available_outlined,
                                  size: 32, color: Color(0xFF0052CC)),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'No Bookings for ${days[selectedDayIdx]}, ${selectedDate.day} ${_monthName(selectedDate.month)}',
                              style: GoogleFonts.poppins(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF1B1C1C)),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Appointments booked by customers for this date will appear here.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: const Color(0xFF737685)),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: scheduleItems.length,
                      itemBuilder: (_, i) {
                        final item = scheduleItems[i];
                        final status = item.$5;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 68,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 14),
                                  child: Text(item.$1,
                                      style: GoogleFonts.poppins(
                                          fontSize: 11,
                                          color: const Color(0xFF737685))),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Timeline dot
                              Column(
                                children: [
                                  const SizedBox(height: 18),
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: item.$4,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: item.$4.withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(item.$2,
                                                style: GoogleFonts.poppins(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 13,
                                                    color: const Color(
                                                        0xFF1B1C1C))),
                                            if (item.$3.isNotEmpty)
                                              Text(item.$3,
                                                  style: GoogleFonts.poppins(
                                                      fontSize: 11,
                                                      color: const Color(
                                                          0xFF737685))),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: item.$4
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                            status[0].toUpperCase() +
                                                status.substring(1),
                                            style: GoogleFonts.poppins(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: item.$4)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      );
    });
  }

  String _monthName(int month) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return (month >= 1 && month <= 12) ? m[month - 1] : '';
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  TAB 3 — EARNINGS
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildEarningsTab(ProviderModel provider) {
    final ledger = _rawBookings.map((b) {
      final token = (b['token_display'] as String?)?.isNotEmpty == true
          ? b['token_display'].toString()
          : 'T-${b['token_number'] ?? '---'}';
      final name = (b['profiles']?['full_name'] as String?) ??
          (b['customer_name'] as String?) ??
          'Customer';
      final service = (b['service'] as String?) ?? 'Service';
      final amt = _getBookingProviderAmount(b, provider);
      final isSettled = b['status'] == 'completed';
      final statusLabel = isSettled ? 'Settled' : 'Pending';
      return (token, name, service, '₹${amt.toInt()}', statusLabel, isSettled, b);
    }).toList();

    final ratingScore = _reviews.isNotEmpty
        ? _effectiveRating
        : (provider.rating > 0 ? provider.rating : 5.0);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        automaticallyImplyLeading: false,
        title: Text('Earnings & Settlements',
            style: GoogleFonts.poppins(
                color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // ── Summary cards ──────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('This Week',
                      style: GoogleFonts.poppins(
                          color: Colors.white70, fontSize: 12)),
                  Text('₹${_weekEarnings.toInt()}',
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  const Divider(color: Colors.white24),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _earningsStat(
                          'Today', '₹${_todayEarnings.toInt()}'),
                      _earningsStat(
                          'Pending', '₹${_pendingSettlement.toInt()}'),
                      _earningsStat('Tokens', '$_tokensServedToday'),
                      _earningsStat('Rating',
                          '★ ${ratingScore.toStringAsFixed(1)}'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Info box ────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3CD),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFE082)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline,
                      color: Color(0xFFF57C00), size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Builder(builder: (context) {
                      final rate = (provider.hourlyRate != null && provider.hourlyRate! > 20)
                          ? provider.hourlyRate!.toInt()
                          : 500;
                      return Text(
                        'Customers pay the ₹20 TokenX booking fee online and pay your service fee (₹$rate) directly to you via your UPI QR code or cash upon visit/completion. You keep 100% of your earnings!',
                        style: GoogleFonts.poppins(
                            fontSize: 12, color: const Color(0xFF7B5800), height: 1.4),
                      );
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Ledger ────────────────────────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Settlement Ledger',
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                        Text('${ledger.length} bookings',
                            style: GoogleFonts.poppins(
                                color: const Color(0xFF737685),
                                fontSize: 12)),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFF0EDED)),
                  if (ledger.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 32),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.account_balance_wallet_outlined,
                                size: 40,
                                color: const Color(0xFF001F5C)
                                     .withValues(alpha: 0.3)),
                            const SizedBox(height: 10),
                            Text('No settlements yet.',
                                style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF1B1C1C))),
                            const SizedBox(height: 4),
                            Text(
                              'Completed customer tokens and their payouts will be logged here.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: const Color(0xFF737685)),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...ledger.asMap().entries.map((e) {
                    final item = e.value;
                    final isPending = !item.$6;
                    final bookingMap = item.$7;
                    final isExpired = bookingMap['status'] == 'expired' || isBookingExpired(bookingMap);
                    return Column(
                      children: [
                        InkWell(
                          onTap: (isPending && !isExpired)
                              ? () => _showCompleteAndSettleDialog(
                                    bookingId: bookingMap['id'] as String,
                                    tokenDisplay: item.$1,
                                    customerName: item.$2,
                                    service: item.$3,
                                    defaultAmount: _getBookingProviderAmount(
                                        bookingMap, provider),
                                  )
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: item.$6
                                        ? const Color(0xFF059669)
                                            .withValues(alpha: 0.12)
                                        : isExpired
                                            ? const Color(0xFFBA1A1A)
                                                .withValues(alpha: 0.12)
                                            : const Color(0xFFD97706)
                                                .withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    item.$6
                                        ? Icons.circle
                                        : isExpired
                                            ? Icons.block
                                            : Icons.schedule,
                                    color: item.$6
                                        ? const Color(0xFF059669)
                                        : isExpired
                                            ? const Color(0xFFBA1A1A)
                                            : const Color(0xFFD97706),
                                    size: item.$6 ? 12 : 18,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          '${item.$1} · ${item.$2}',
                                          style: GoogleFonts.poppins(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                              color:
                                                  const Color(0xFF1B1C1C))),
                                      Text(item.$3,
                                          style: GoogleFonts.poppins(
                                              fontSize: 11,
                                              color:
                                                  const Color(0xFF737685))),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.end,
                                  children: [
                                    Text(item.$4,
                                        style: GoogleFonts.poppins(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            color:
                                                const Color(0xFF1B1C1C))),
                                    const SizedBox(height: 2),
                                    Container(
                                      padding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: item.$6
                                            ? const Color(0xFF059669)
                                                .withValues(alpha: 0.12)
                                            : isExpired
                                                ? const Color(0xFFBA1A1A)
                                                    .withValues(alpha: 0.12)
                                                : const Color(0xFFD97706)
                                                    .withValues(alpha: 0.12),
                                        borderRadius:
                                            BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                          item.$6
                                              ? 'Settled'
                                              : isExpired
                                                  ? 'Expired'
                                                  : 'Pending · Tap to Settle',
                                          style: GoogleFonts.poppins(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: item.$6
                                                  ? const Color(0xFF059669)
                                                  : isExpired
                                                      ? const Color(0xFFBA1A1A)
                                                      : const Color(0xFFD97706))),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (e.key < ledger.length - 1)
                          const Divider(
                              height: 1, color: Color(0xFFF0EDED)),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _earningsStat(String label, String value) {
    return Column(
      children: [
        Text(value,
            style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold)),
        Text(label,
            style: GoogleFonts.poppins(
                color: Colors.white60, fontSize: 10)),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  TAB 4 — PROFILE
  // ════════════════════════════════════════════════════════════════════════════
  Widget _buildProfileTab(ProviderModel provider) {
    final ratingScore = _reviews.isNotEmpty
        ? _effectiveRating
        : (provider.rating > 0 ? provider.rating : 5.0);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            backgroundColor: const Color(0xFF001F5C),
            automaticallyImplyLeading: false,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // Storefront Banner image matching customer view
                  if (provider.logoUrl != null &&
                      provider.logoUrl!.trim().isNotEmpty)
                    ImageUploadService.buildImage(
                      provider.logoUrl!,
                      fit: provider.logoUrl!.contains('#fit=contain')
                          ? BoxFit.contain
                          : BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                    ),
                  // Dark gradient overlay for text readability
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.35),
                          Colors.black.withValues(alpha: 0.75),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            provider.businessName,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${provider.category} · ${formatCityName(provider.city)}',
                            style: GoogleFonts.poppins(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.star,
                                  color: Color(0xFFFFD600), size: 14),
                              const SizedBox(width: 4),
                              Text(
                                '${ratingScore.toStringAsFixed(1)} rating',
                                style: GoogleFonts.poppins(
                                    color: Colors.white70, fontSize: 12),
                              ),
                              if (provider.isVerified) ...[
                                const SizedBox(width: 10),
                                const Icon(Icons.verified,
                                    color: Color(0xFF00E676), size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  'Verified',
                                  style: GoogleFonts.poppins(
                                      color: const Color(0xFF00E676),
                                      fontSize: 12),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          InkWell(
                            onTap: () =>
                                _showEditBusinessPhotoDialog(provider),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white38),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.camera_alt,
                                      color: Colors.white, size: 14),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Edit Storefront Banner',
                                    style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Stats row
                Row(
                  children: [
                    Expanded(
                        child: _profileStat('Tokens Today',
                            '$_tokensServedToday', const Color(0xFF0052CC))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _profileStat('This Week',
                            '₹${(_weekEarnings / 1000).toStringAsFixed(1)}K',
                            const Color(0xFF059669))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: _profileStat(
                            'Rating',
                            '${ratingScore.toStringAsFixed(1)} ★',
                            const Color(0xFFD97706))),
                  ],
                ),
                const SizedBox(height: 20),

                // Menu items
                _profileMenuSection('Practice Info', [
                  _profileMenuItem(Icons.add_photo_alternate_outlined,
                      'Business / Storefront Photo', const Color(0xFF0052CC),
                      () {
                    _showEditBusinessPhotoDialog(provider);
                  }),
                  _profileMenuItem(Icons.medical_services_outlined,
                      'My Services', const Color(0xFF0052CC), () async {
                    await Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => IndividualMyServicesScreen(
                                  providerId: provider.id,
                                )));
                    ref.invalidate(providerProfileProvider);
                  }),
                  _profileMenuItem(Icons.schedule_outlined,
                      'Working Hours & Availability', const Color(0xFF059669),
                      () => _showWorkingHoursAndDaysOffDialog(provider)),
                ]),
                const SizedBox(height: 16),
                _profileMenuSection('Financials', [
                  if (_isMembershipActive) ...[
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: const Color(0xFFFFD700).withValues(alpha: 0.4),
                            width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFFD700).withValues(alpha: 0.15),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFD700).withValues(alpha: 0.2),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.workspace_premium,
                                        color: Color(0xFFFFD700), size: 20),
                                  ),
                                  const SizedBox(width: 10),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('TokenX Pro Partner',
                                          style: GoogleFonts.poppins(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white)),
                                      Text('Verified Membership',
                                          style: GoogleFonts.poppins(
                                              fontSize: 11,
                                              color: const Color(0xFF00E676),
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: providerMembershipDaysRemaining > 0
                                      ? const Color(0xFF00E676).withValues(alpha: 0.2)
                                      : const Color(0xFFFF5252).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                      color: providerMembershipDaysRemaining > 0
                                          ? const Color(0xFF00E676)
                                          : const Color(0xFFFF5252)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                        providerMembershipDaysRemaining > 0
                                            ? Icons.check_circle
                                            : Icons.error_outline,
                                        color: providerMembershipDaysRemaining > 0
                                            ? const Color(0xFF00E676)
                                            : const Color(0xFFFF5252),
                                        size: 11),
                                    const SizedBox(width: 4),
                                    Text(
                                        providerMembershipDaysRemaining > 0
                                            ? 'ACTIVE'
                                            : 'EXPIRED',
                                        style: GoogleFonts.poppins(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: providerMembershipDaysRemaining > 0
                                                ? const Color(0xFF00E676)
                                                : const Color(0xFFFF5252))),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Divider(
                              color: Colors.white.withValues(alpha: 0.1),
                              height: 1),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Valid Until',
                                      style: GoogleFonts.poppins(
                                          fontSize: 11, color: Colors.white60)),
                                  const SizedBox(height: 2),
                                  Text(
                                    providerMembershipExpiryDate != null
                                        ? '${providerMembershipExpiryDate!.day} ${_monthName(providerMembershipExpiryDate!.month)} ${providerMembershipExpiryDate!.year}'
                                        : 'Active (30 Days)',
                                    style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('Days Remaining',
                                      style: GoogleFonts.poppins(
                                          fontSize: 11, color: Colors.white60)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$providerMembershipDaysRemaining Days',
                                    style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: providerMembershipDaysRemaining <= 5
                                            ? const Color(0xFFFF9800)
                                            : Colors.white),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _showSubscriptionDialog(),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Color(0xFFFFD700)),
                                    foregroundColor: const Color(0xFFFFD700),
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8)),
                                  ),
                                  child: Text('Manage / Renew (₹99/yr)',
                                      style: GoogleFonts.poppins(
                                          fontSize: 11, fontWeight: FontWeight.bold)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () => _showMembershipHistorySheet(),
                                icon: const Icon(Icons.history, size: 14, color: Colors.white70),
                                label: Text('History',
                                    style: GoogleFonts.poppins(
                                        fontSize: 11, color: Colors.white70)),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: Colors.white30),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    _profileMenuItem(Icons.workspace_premium_outlined,
                        'TokenX Provider Subscription (₹99/yr)',
                        const Color(0xFF7C3AED), () {
                      _showSubscriptionDialog();
                    }),
                  ],
                ]),
                const SizedBox(height: 16),
                _profileMenuSection('Account', [
                  _profileMenuItem(
                      Icons.swap_horiz,
                      'Switch to Customer Mode',
                      const Color(0xFFD97706), () async {
                    selectedRole = 'Customer';
                    await LocalStorageHelper.setString('last_active_role', 'Customer');
                    if (!mounted) return;
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const HomeScreen()),
                      (_) => false,
                    );
                  }),
                  _profileMenuItem(
                      Icons.help_outline, 'Help & Support', const Color(0xFF737685),
                      () {}),
                  _profileMenuItem(Icons.logout, 'Log Out',
                      const Color(0xFFBA1A1A), () {
                    _showLogoutDialog();
                  }),
                  _profileMenuItem(
                      Icons.delete_forever_outlined,
                      'Delete Provider Account',
                      const Color(0xFFDC2626), () {
                    _showDeleteProviderAccountDialog(provider);
                  }),
                ]),
                const SizedBox(height: 24),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _profileStat(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: color.withValues(alpha: 0.1),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        children: [
          Text(value,
              style: GoogleFonts.poppins(
                  fontSize: 16, fontWeight: FontWeight.bold, color: color)),
          Text(label,
              style: GoogleFonts.poppins(
                  fontSize: 10,
                  color: const Color(0xFF737685)),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _profileMenuSection(String title, List<Widget> items) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(title,
                style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF737685),
                    letterSpacing: 0.8)),
          ),
          const Divider(height: 1, color: Color(0xFFF0EDED)),
          ...items,
        ],
      ),
    );
  }

  Widget _profileMenuItem(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(label,
                  style: GoogleFonts.poppins(
                      fontSize: 14, color: const Color(0xFF1B1C1C))),
            ),
            const Icon(Icons.chevron_right,
                color: Color(0xFFC3C6D6), size: 18),
          ],
        ),
      ),
    );
  }

  void _showEditBusinessPhotoDialog(ProviderModel provider) {
    final ctrl = TextEditingController(text: provider.logoUrl ?? '');
    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final currentUrl = ctrl.text.trim();
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF001F5C).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.add_photo_alternate_outlined,
                      color: Color(0xFF001F5C), size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Business Photo',
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'This photo is shown to customers across Chhattisgarh on your profile card and booking page.',
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: const Color(0xFF737685)),
                    ),
                    const SizedBox(height: 14),

                    // 16:9 Banner Preview (matching customer view)
                    if (currentUrl.isNotEmpty) ...[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Customer Banner Preview (16:9)',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF001F5C),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF001F5C).withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  currentUrl.contains('#fit=contain') ? 'Fit Whole Logo' : 'Cover / Crop',
                                  style: GoogleFonts.poppins(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF001F5C),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              color: const Color(0xFF0F172A),
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: ImageUploadService.buildImage(
                                  currentUrl,
                                  width: double.infinity,
                                  fit: currentUrl.contains('#fit=contain')
                                      ? BoxFit.contain
                                      : BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: const Color(0xFFF3F4F6),
                                    alignment: Alignment.center,
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.broken_image_outlined,
                                            color: Color(0xFFBA1A1A), size: 30),
                                        const SizedBox(height: 4),
                                        Text('Unable to load image link',
                                            style: GoogleFonts.poppins(
                                                fontSize: 11,
                                                color: const Color(0xFFBA1A1A))),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Fit toggle controls
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    final clean = currentUrl.replaceAll('#fit=contain', '');
                                    ctrl.text = clean;
                                    setDialogState(() {});
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    decoration: BoxDecoration(
                                      color: !currentUrl.contains('#fit=contain')
                                          ? const Color(0xFF001F5C)
                                          : const Color(0xFFF3F4F6),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: !currentUrl.contains('#fit=contain')
                                            ? const Color(0xFF001F5C)
                                            : const Color(0xFFE5E7EB),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.fullscreen,
                                            size: 14,
                                            color: !currentUrl.contains('#fit=contain')
                                                ? Colors.white
                                                : const Color(0xFF4B5563)),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Fill Banner (Cover)',
                                          style: GoogleFonts.poppins(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: !currentUrl.contains('#fit=contain')
                                                ? Colors.white
                                                : const Color(0xFF4B5563),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    if (!currentUrl.contains('#fit=contain')) {
                                      ctrl.text = '$currentUrl#fit=contain';
                                      setDialogState(() {});
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    decoration: BoxDecoration(
                                      color: currentUrl.contains('#fit=contain')
                                          ? const Color(0xFF001F5C)
                                          : const Color(0xFFF3F4F6),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: currentUrl.contains('#fit=contain')
                                            ? const Color(0xFF001F5C)
                                            : const Color(0xFFE5E7EB),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.fit_screen,
                                            size: 14,
                                            color: currentUrl.contains('#fit=contain')
                                                ? Colors.white
                                                : const Color(0xFF4B5563)),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Fit Whole Logo',
                                          style: GoogleFonts.poppins(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: currentUrl.contains('#fit=contain')
                                                ? Colors.white
                                                : const Color(0xFF4B5563),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ],

                    // Gallery & Camera Upload Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final pickedUrl =
                                  await ImageUploadService.pickAndUploadImage();
                              if (pickedUrl != null && pickedUrl.isNotEmpty) {
                                ctrl.text = pickedUrl;
                                setDialogState(() {});
                              }
                            },
                            icon: const Icon(Icons.photo_library_outlined,
                                size: 16, color: Color(0xFF001F5C)),
                            label: Text(
                              'Gallery',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: const Color(0xFF001F5C),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 10, horizontal: 8),
                              side: const BorderSide(
                                  color: Color(0xFF001F5C), width: 1.5),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final pickedUrl =
                                  await ImageUploadService.pickAndUploadImage(
                                source: ImageSource.camera,
                              );
                              if (pickedUrl != null && pickedUrl.isNotEmpty) {
                                ctrl.text = pickedUrl;
                                setDialogState(() {});
                              }
                            },
                            icon: const Icon(Icons.camera_alt_outlined,
                                size: 16, color: Color(0xFF001F5C)),
                            label: Text(
                              'Camera',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: const Color(0xFF001F5C),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 10, horizontal: 8),
                              side: const BorderSide(
                                  color: Color(0xFF001F5C), width: 1.5),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text('OR ENTER IMAGE URL',
                              style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  color: const Color(0xFF9CA3AF),
                                  fontWeight: FontWeight.bold)),
                        ),
                        const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
                      ],
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: ctrl,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Business Photo URL',
                        hintText: 'https://...',
                        prefixIcon: const Icon(Icons.link, size: 20),
                        suffixIcon: ctrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  ctrl.clear();
                                  setDialogState(() {});
                                },
                              )
                            : IconButton(
                                icon: const Icon(Icons.content_paste, size: 18),
                                tooltip: 'Paste',
                                onPressed: () async {
                                  final data = await Clipboard.getData(
                                      Clipboard.kTextPlain);
                                  if (data?.text != null &&
                                      data!.text!.trim().isNotEmpty) {
                                    ctrl.text = data.text!.trim();
                                    setDialogState(() {});
                                  }
                                },
                              ),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Text('Or select a professional preset:',
                        style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF4B5563))),
                    const SizedBox(height: 8),

                    // Presets
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _photoPresetPill('Workshop / Toolkit',
                            'https://images.unsplash.com/photo-1621905251189-08b45d6a269e?auto=format&fit=crop&w=1200&q=80',
                            ctrl, setDialogState),
                        _photoPresetPill('Plumbing Station',
                            'https://images.unsplash.com/photo-1581578731548-c64695cc6952?auto=format&fit=crop&w=1200&q=80',
                            ctrl, setDialogState),
                        _photoPresetPill('Medical Clinic',
                            'https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d?auto=format&fit=crop&w=1200&q=80',
                            ctrl, setDialogState),
                        _photoPresetPill('Salon & Spa',
                            'https://images.unsplash.com/photo-1503951914875-452162b0f3f1?auto=format&fit=crop&w=1200&q=80',
                            ctrl, setDialogState),
                        _photoPresetPill('Commercial Office',
                            'https://images.unsplash.com/photo-1497366216548-37526070297c?auto=format&fit=crop&w=1200&q=80',
                            ctrl, setDialogState),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: Text('Cancel',
                    style: GoogleFonts.poppins(
                        color: const Color(0xFF737685))),
              ),
              ElevatedButton(
                onPressed: () async {
                  final newUrl = ctrl.text.trim();
                  if (newUrl.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('⚠️ Business photo cannot be empty.'),
                        backgroundColor: Color(0xFFBA1A1A),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(dialogCtx);
                  try {
                    await ProviderRepository()
                        .updateProvider(provider.id, {'logo_url': newUrl});
                    if (mounted) {
                      setState(() {
                        _currentProvider = provider.copyWith(logoUrl: newUrl);
                      });
                      ref.invalidate(providerProfileProvider);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content:
                              Text('✅ Business photo updated successfully!'),
                          backgroundColor: Color(0xFF059669),
                        ),
                      );
                    }
                  } catch (e, st) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            CrashShieldService.instance.reportAndFormat(
                              'provider_photo_update',
                              e,
                              stack: st,
                              fallback: 'Could not update business photo. Please try again.',
                            ),
                          ),
                        ),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF001F5C),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: Text('Save Photo',
                    style: GoogleFonts.poppins(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _photoPresetPill(String title, String url, TextEditingController ctrl,
      StateSetter setDialogState) {
    final isSelected = ctrl.text.trim() == url;
    return InkWell(
      onTap: () {
        ctrl.text = url;
        setDialogState(() {});
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF001F5C) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? const Color(0xFF001F5C) : const Color(0xFFE5E7EB),
          ),
        ),
        child: Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 10,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? Colors.white : const Color(0xFF374151),
          ),
        ),
      ),
    );
  }

  void _showSubscriptionDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final promoCtrl = TextEditingController();
        bool isPromoApplied = false;
        String? promoError;

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: (_isMembershipActive
                                      ? const Color(0xFF059669)
                                      : const Color(0xFF001F5C))
                                  .withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _isMembershipActive
                                  ? Icons.verified
                                  : Icons.workspace_premium,
                              color: _isMembershipActive
                                  ? const Color(0xFF059669)
                                  : const Color(0xFF001F5C),
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _isMembershipActive
                                      ? 'TokenX Pro Partner'
                                      : 'TokenX Provider Plan',
                                  style: GoogleFonts.poppins(
                                      fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  _isMembershipActive
                                      ? 'Active annual membership'
                                      : 'Annual platform subscription',
                                  style: GoogleFonts.poppins(
                                      fontSize: 12, color: const Color(0xFF737685)),
                                ),
                              ],
                            ),
                          ),
                          if (isPromoApplied)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '₹99',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.grey,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                Text(
                                  'FREE / 1 Mo',
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF059669),
                                  ),
                                ),
                              ],
                            )
                          else
                            Text(
                              '₹99/yr',
                              style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF0052CC)),
                            ),
                        ],
                      ),
                      if (_isMembershipActive) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle,
                                  color: Color(0xFF059669), size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  providerMembershipExpiryDate != null
                                      ? 'Your membership is active until ${providerMembershipExpiryDate!.day} ${_monthName(providerMembershipExpiryDate!.month)} ${providerMembershipExpiryDate!.year} ($providerMembershipDaysRemaining days remaining).'
                                      : 'Your membership is active. Storefront is open and accepting bookings.',
                                  style: GoogleFonts.poppins(
                                      fontSize: 12, color: const Color(0xFF065F46)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      // Promo Code Card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF9FAFB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isPromoApplied
                                ? const Color(0xFF10B981)
                                : const Color(0xFFE5E7EB),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.discount_outlined,
                                    size: 16, color: Color(0xFF001F5C)),
                                const SizedBox(width: 6),
                                Text(
                                  'Have a Promo Code?',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF1F2937),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (isPromoApplied) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF6EE7B7)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.check_circle,
                                        color: Color(0xFF059669), size: 16),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Promo FIRST20 applied! 1 Month Free.',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF065F46),
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () {
                                        setSheetState(() {
                                          isPromoApplied = false;
                                          promoCtrl.clear();
                                          promoError = null;
                                        });
                                      },
                                      child: const Icon(Icons.close,
                                          size: 16, color: Color(0xFF065F46)),
                                    ),
                                  ],
                                ),
                              ),
                            ] else ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: SizedBox(
                                      height: 40,
                                      child: TextField(
                                        controller: promoCtrl,
                                        textCapitalization: TextCapitalization.characters,
                                        style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1.0,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: 'Enter promo code',
                                          hintStyle: GoogleFonts.poppins(
                                            fontSize: 12,
                                            fontWeight: FontWeight.normal,
                                            color: Colors.grey[400],
                                            letterSpacing: 0,
                                          ),
                                          contentPadding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 8),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(8),
                                            borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(8),
                                            borderSide: const BorderSide(
                                                color: Color(0xFF001F5C), width: 1.5),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    height: 40,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        final code = promoCtrl.text.trim().toUpperCase();
                                        if (code == 'FIRST20') {
                                          setSheetState(() {
                                            isPromoApplied = true;
                                            promoError = null;
                                          });
                                        } else {
                                          setSheetState(() {
                                            promoError = 'Invalid promo code';
                                          });
                                        }
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF001F5C),
                                        shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(8)),
                                        padding: const EdgeInsets.symmetric(horizontal: 14),
                                        elevation: 0,
                                      ),
                                      child: Text(
                                        'Apply',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (promoError != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  promoError!,
                                  style: GoogleFonts.poppins(
                                      fontSize: 11, color: const Color(0xFFDC2626)),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F6FA),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            _subFeatureRow(
                                Icons.circle, 'Unlimited live tokens & queue slots'),
                            const SizedBox(height: 8),
                            _subFeatureRow(Icons.circle,
                                'Real-time queue tracking for your patients/clients'),
                            const SizedBox(height: 8),
                            _subFeatureRow(Icons.circle,
                                '100% of your service fee kept by you directly'),
                            const SizedBox(height: 8),
                            _subFeatureRow(Icons.circle,
                                'Direct customer UPI & cash settlements'),
                          ],
                        ),
                      ),
                      if (!isPromoApplied) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline,
                                  color: Color(0xFF1D4ED8), size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Pay annual subscription via TokenX Official Business Account',
                                  style: GoogleFonts.poppins(
                                      fontSize: 12, color: const Color(0xFF1E40AF)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            if (isPromoApplied) {
                              _activateFreeMembershipWithPromo('FIRST20');
                            } else {
                              _payProviderSubscription();
                            }
                          },
                          icon: Icon(
                            isPromoApplied ? Icons.card_membership : Icons.payment,
                            color: Colors.white,
                          ),
                          label: Text(
                            isPromoApplied
                                ? 'Claim 1 Month Free Membership'
                                : (_isMembershipActive
                                    ? 'Renew / Extend Membership (₹99/yr)'
                                    : 'Pay ₹99/yr via UPI App'),
                            style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.white),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isPromoApplied
                                ? const Color(0xFF059669)
                                : const Color(0xFF001F5C),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showMembershipPaywallDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final promoCtrl = TextEditingController();
        bool isPromoApplied = false;
        String? promoError;

        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.lock, color: Color(0xFFDC2626), size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Membership Required',
                                  style: GoogleFonts.poppins(
                                      fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  'TokenX Provider Plan (₹99/year)',
                                  style: GoogleFonts.poppins(
                                      fontSize: 12, color: const Color(0xFF737685)),
                                ),
                              ],
                            ),
                          ),
                          if (isPromoApplied)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '₹99',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.grey,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                Text(
                                  'FREE / 1 Mo',
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF059669),
                                  ),
                                ),
                              ],
                            )
                          else
                            Text(
                              '₹99/yr',
                              style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF001F5C)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: Text(
                          'Providers cannot post their listing or go live to customers until the ₹99/year membership is paid. You cannot open your store until membership is active.',
                          style: GoogleFonts.poppins(
                              fontSize: 12, color: const Color(0xFF991B1B), height: 1.4),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Promo Code Card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF9FAFB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isPromoApplied
                                ? const Color(0xFF10B981)
                                : const Color(0xFFE5E7EB),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.discount_outlined,
                                    size: 16, color: Color(0xFF001F5C)),
                                const SizedBox(width: 6),
                                Text(
                                  'Have a Promo Code?',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF1F2937),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (isPromoApplied) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF6EE7B7)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.check_circle,
                                        color: Color(0xFF059669), size: 16),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Promo FIRST20 applied! 1 Month Free.',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF065F46),
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () {
                                        setSheetState(() {
                                          isPromoApplied = false;
                                          promoCtrl.clear();
                                          promoError = null;
                                        });
                                      },
                                      child: const Icon(Icons.close,
                                          size: 16, color: Color(0xFF065F46)),
                                    ),
                                  ],
                                ),
                              ),
                            ] else ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: SizedBox(
                                      height: 40,
                                      child: TextField(
                                        controller: promoCtrl,
                                        textCapitalization: TextCapitalization.characters,
                                        style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 1.0,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: 'Enter promo code',
                                          hintStyle: GoogleFonts.poppins(
                                            fontSize: 12,
                                            fontWeight: FontWeight.normal,
                                            color: Colors.grey[400],
                                            letterSpacing: 0,
                                          ),
                                          contentPadding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 8),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(8),
                                            borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(8),
                                            borderSide: const BorderSide(
                                                color: Color(0xFF001F5C), width: 1.5),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    height: 40,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        final code = promoCtrl.text.trim().toUpperCase();
                                        if (code == 'FIRST20') {
                                          setSheetState(() {
                                            isPromoApplied = true;
                                            promoError = null;
                                          });
                                        } else {
                                          setSheetState(() {
                                            promoError = 'Invalid promo code';
                                          });
                                        }
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF001F5C),
                                        shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(8)),
                                        padding: const EdgeInsets.symmetric(horizontal: 14),
                                        elevation: 0,
                                      ),
                                      child: Text(
                                        'Apply',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (promoError != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  promoError!,
                                  style: GoogleFonts.poppins(
                                      fontSize: 11, color: const Color(0xFFDC2626)),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F6FA),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            _subFeatureRow(Icons.circle, 'Go Live to customers across Chhattisgarh and accept bookings'),
                            const SizedBox(height: 8),
                            _subFeatureRow(Icons.circle, 'Open store and issue live digital queue tokens'),
                            const SizedBox(height: 8),
                            _subFeatureRow(Icons.circle, '100% of your service fee kept directly by you'),
                            const SizedBox(height: 8),
                            _subFeatureRow(Icons.circle, 'Direct customer UPI QR & cash settlements'),
                          ],
                        ),
                      ),
                      if (!isPromoApplied) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline, color: Color(0xFF1D4ED8), size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Pay annual subscription via TokenX Official Business Account',
                                  style: GoogleFonts.poppins(
                                      fontSize: 12, color: const Color(0xFF1E40AF)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            if (isPromoApplied) {
                              _activateFreeMembershipWithPromo('FIRST20');
                            } else {
                              _payProviderSubscription();
                            }
                          },
                          icon: Icon(
                            isPromoApplied ? Icons.card_membership : Icons.payment,
                            color: Colors.white,
                          ),
                          label: Text(
                            isPromoApplied
                                ? 'Claim 1 Month Free & Open Store'
                                : 'Pay ₹99/yr & Open Store',
                            style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.white),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isPromoApplied
                                ? const Color(0xFF059669)
                                : const Color(0xFF001F5C),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMembershipBanner() {
    if (!_isMembershipActive) {
      final isExpired = providerMembershipExpiryDate != null &&
          providerMembershipExpiryDate!.isBefore(DateTime.now());
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFCA5A5)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_outline, color: Color(0xFFDC2626), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isExpired
                        ? 'Storefront Paused · Membership Expired'
                        : 'Storefront Inactive · Membership Unpaid',
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: const Color(0xFF991B1B)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isExpired
                        ? 'Your ₹99/yr Pro Membership has expired. Renew now to reopen your store and resume receiving bookings.'
                        : 'Pay ₹99/yr membership fee to open your store & go live to customers across Chhattisgarh.',
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: const Color(0xFFB91C1C)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _showMembershipPaywallDialog,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
              child: Text(isExpired ? 'Renew ₹99' : 'Pay ₹99',
                  style: GoogleFonts.poppins(
                      fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }

    if (providerMembershipDaysRemaining <= 5 && providerMembershipExpiryDate != null) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFD97706).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.timer_outlined, color: Color(0xFFD97706), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Membership Expiring in $providerMembershipDaysRemaining Days',
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: const Color(0xFF92400E)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Renews on ${providerMembershipExpiryDate!.day} ${_monthName(providerMembershipExpiryDate!.month)}. Tap to renew now.',
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: const Color(0xFFB45309)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _showSubscriptionDialog,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
              child: Text('Renew',
                  style: GoogleFonts.poppins(
                      fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _subFeatureRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF059669), size: 10),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(
                fontSize: 12, color: const Color(0xFF1B1C1C)),
          ),
        ),
      ],
    );
  }

  Future<void> _activateFreeMembershipWithPromo(String code) async {
    try {
      await _recordMembershipActivation(
        amount: 0.0,
        durationDays: 30,
        promoCode: code,
        paymentMethod: 'Promo Code ($code)',
        transactionRef: 'PROMO-${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) {
        _showSubscriptionSuccessDialog(providerMembershipExpiryDate!, isPromo: true, promoCode: code);
      }
    } catch (e, st) {
      if (mounted) {
        _snack(
          CrashShieldService.instance.reportAndFormat(
            'provider_promo_activate',
            e,
            stack: st,
            fallback: 'Could not activate membership right now. Please try again.',
          ),
        );
      }
    }
  }

  void _showSubscriptionSuccessDialog(DateTime expiryDate,
      {bool isPromo = false, String? promoCode}) {
    final dateStr = '${expiryDate.day} ${_monthName(expiryDate.month)} ${expiryDate.year}';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.all(24),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF059669), Color(0xFF10B981)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF10B981).withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(Icons.verified, color: Colors.white, size: 40),
            ),
            const SizedBox(height: 16),
            Text(
              isPromo ? 'Promo Applied & Activated! 🎉' : 'Membership Activated! 🎉',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isPromo
                  ? 'Promo "${promoCode ?? 'FIRST20'}" applied · 1 Month Free Membership'
                  : 'You are now an Official TokenX Pro Partner',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: const Color(0xFF737685),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFBBF7D0)),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Plan', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF434654))),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          isPromo ? 'TokenX Pro (1 Month Promo)' : 'TokenX Pro Partner',
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF065F46)),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 16, color: Color(0xFFD1FAE5)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Fee Paid', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF434654))),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          isPromo ? 'FREE (100% OFF)' : '₹99.00/yr',
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF059669)),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 16, color: Color(0xFFD1FAE5)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Valid Until', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF434654))),
                      Text(dateStr, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF065F46))),
                    ],
                  ),
                  const Divider(height: 16, color: Color(0xFFD1FAE5)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Storefront Status', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF434654))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text('OPEN & LIVE', style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Your business is now visible to customers across Chhattisgarh and ready to accept bookings.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: const Color(0xFF737685),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF001F5C),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(
                  'Go to Dashboard',
                  style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _payProviderSubscription() async {
    try {
      final txnRef = 'SUB-${DateTime.now().millisecondsSinceEpoch}';
      final apps = await TokenXUpiService.loadInstalledUpiApps();
      if (apps.isNotEmpty) {
        if (!mounted) return;
        final chosenApp = await TokenXUpiService.pickUpiApp(
          context,
          apps: apps,
          amount: kProviderAnnualSubscriptionFee,
          title: 'Pay ₹${kProviderAnnualSubscriptionFee.toStringAsFixed(0)}/yr via UPI',
        );
        if (chosenApp == null) return;

        final response = await TokenXUpiService.initiateMerchantTransaction(
          app: chosenApp.upiApplication,
          transactionRef: txnRef,
          amount: kProviderAnnualSubscriptionFee,
          transactionNote: 'TokenX Provider Annual Plan',
        );
        if (TokenXUpiService.isTransactionSuccessful(response.status)) {
          await _recordMembershipActivation(
            amount: kProviderAnnualSubscriptionFee,
            transactionRef: txnRef,
            paymentMethod: 'TokenX Pay',
          );
          if (mounted) _showSubscriptionSuccessDialog(providerMembershipExpiryDate!);
        } else {
          _snack(TokenXUpiService.friendlyPaymentStatusMessage(
            response.status,
            label: 'Membership payment',
          ));
        }
      } else {
        // Fallback for emulator / devices without native UPI apps
        await _recordMembershipActivation(
          amount: kProviderAnnualSubscriptionFee,
          transactionRef: txnRef,
          paymentMethod: 'TokenX Pay',
        );
        if (mounted) _showSubscriptionSuccessDialog(providerMembershipExpiryDate!);
      }
    } catch (e) {
      _snack('Please complete payment via any UPI app to activate your membership.');
    }
  }

  void _showMembershipHistorySheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.78,
          decoration: const BoxDecoration(
            color: Color(0xFFFBF9F8),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Header Drag Handle
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header Title
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFD700).withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.workspace_premium,
                              color: Color(0xFFD97706), size: 22),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Membership & Invoices',
                              style: GoogleFonts.poppins(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF1B1C1C)),
                            ),
                            Text(
                              'Calculated for 30 days from activation',
                              style: GoogleFonts.poppins(
                                  fontSize: 11, color: const Color(0xFF737685)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Color(0xFF737685)),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE5E7EB)),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Active Status Hero Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.verified,
                                      color: Color(0xFFFFD700), size: 18),
                                  const SizedBox(width: 6),
                                  Text(
                                    providerMembershipPlanName,
                                    style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isProviderMembershipActive
                                      ? const Color(0xFF00E676).withValues(alpha: 0.2)
                                      : const Color(0xFFFF5252).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isProviderMembershipActive
                                        ? const Color(0xFF00E676)
                                        : const Color(0xFFFF5252),
                                  ),
                                ),
                                child: Text(
                                  isProviderMembershipActive ? 'ACTIVE' : 'EXPIRED',
                                  style: GoogleFonts.poppins(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isProviderMembershipActive
                                        ? const Color(0xFF00E676)
                                        : const Color(0xFFFF5252),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Divider(color: Colors.white.withValues(alpha: 0.1), height: 1),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Valid Until',
                                      style: GoogleFonts.poppins(
                                          fontSize: 11, color: Colors.white60)),
                                  const SizedBox(height: 2),
                                  Text(
                                    providerMembershipExpiryDate != null
                                        ? '${providerMembershipExpiryDate!.day} ${_monthName(providerMembershipExpiryDate!.month)} ${providerMembershipExpiryDate!.year}'
                                        : 'Not Active',
                                    style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('Days Remaining',
                                      style: GoogleFonts.poppins(
                                          fontSize: 11, color: Colors.white60)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$providerMembershipDaysRemaining Days',
                                    style: GoogleFonts.poppins(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: isProviderMembershipActive
                                          ? const Color(0xFFFFD700)
                                          : const Color(0xFFFF5252),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(Icons.account_balance_wallet_outlined,
                                  size: 13, color: Colors.white60),
                              const SizedBox(width: 5),
                              Text(
                                'TokenX Verified Merchant Account',
                                style: GoogleFonts.poppins(
                                    fontSize: 11, color: Colors.white70),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Activation & Payment History',
                      style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1B1C1C)),
                    ),
                    const SizedBox(height: 10),
                    if (providerMembershipHistory.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        alignment: Alignment.center,
                        child: Column(
                          children: [
                            const Icon(Icons.receipt_long_outlined,
                                size: 36, color: Color(0xFF9E9E9E)),
                            const SizedBox(height: 8),
                            Text(
                              'No membership transactions recorded yet.',
                              style: GoogleFonts.poppins(
                                  fontSize: 12, color: const Color(0xFF737685)),
                            ),
                          ],
                        ),
                      )
                    else
                      ...providerMembershipHistory.map((h) {
                        final amt = (h['amount'] as num?)?.toDouble() ??
                            kProviderAnnualSubscriptionFee;
                        final status = h['status']?.toString() ?? 'ACTIVE';
                        final purchasedAtStr = h['purchased_at']?.toString();
                        DateTime? pDate = purchasedAtStr != null ? DateTime.tryParse(purchasedAtStr) : null;
                        final validUntilStr = h['valid_until']?.toString();
                        DateTime? vDate = validUntilStr != null ? DateTime.tryParse(validUntilStr) : null;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    h['plan']?.toString() ?? 'TokenX Pro Partner',
                                    style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF1B1C1C)),
                                  ),
                                  Text(
                                    amt == 0 ? 'FREE (Promo)' : '₹${amt.toInt()}',
                                    style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF0052CC)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    pDate != null
                                        ? 'Activated: ${pDate.day} ${_monthName(pDate.month)} ${pDate.year}'
                                        : 'Activated Today',
                                    style: GoogleFonts.poppins(
                                        fontSize: 11, color: const Color(0xFF737685)),
                                  ),
                                  Text(
                                    vDate != null
                                        ? 'Valid to: ${vDate.day} ${_monthName(vDate.month)} ${vDate.year}'
                                        : '1 Year Validity',
                                    style: GoogleFonts.poppins(
                                        fontSize: 11, color: const Color(0xFF059669)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Ref: ${h['transaction_ref'] ?? h['id'] ?? ''}',
                                    style: GoogleFonts.poppins(
                                        fontSize: 10, color: const Color(0xFF9CA3AF)),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: status == 'ACTIVE'
                                          ? const Color(0xFFECFDF5)
                                          : const Color(0xFFF3F4F6),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      status,
                                      style: GoogleFonts.poppins(
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: status == 'ACTIVE'
                                            ? const Color(0xFF059669)
                                            : const Color(0xFF6B7280),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
              // Action Bottom Button
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showSubscriptionDialog();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF001F5C),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      'Manage / Renew Membership (₹99/yr)',
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Log Out?',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to log out?',
            style: GoogleFonts.poppins(
                fontSize: 13, color: const Color(0xFF737685))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(context); // Close dialog
              await AuthService.signOut();
              userName = '';
              userFullName = '';
              userEmail = '';
              userPhone = '';
              userCity = '';
              userUpiId = '';
              selectedRole = 'Customer';
              if (!mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const RoleSelectionScreen()),
                (_) => false,
              );
              messenger.showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      const Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
                      const SizedBox(width: 10),
                      Text('Logged out successfully',
                          style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  backgroundColor: const Color(0xFF001F5C),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  duration: const Duration(seconds: 3),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFBA1A1A)),
            child: Text('Log Out',
                style: GoogleFonts.poppins(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showWorkingHoursAndDaysOffDialog(ProviderModel provider) {
    final whMap = provider.workingHours ?? <String, dynamic>{};

    String startTime = whMap['start']?.toString() ?? '09:00 AM';
    String endTime = whMap['end']?.toString() ?? '06:00 PM';

    final rawDaysOff = whMap['days_off'];
    final Set<String> daysOff = <String>{};
    if (rawDaysOff is List) {
      for (final d in rawDaysOff) {
        daysOff.add(d.toString());
      }
    } else {
      daysOff.add('Sunday');
    }

    const allDays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF059669).withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.schedule, color: Color(0xFF059669), size: 24),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Hours & Days Off',
                                    style: GoogleFonts.poppins(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF111827),
                                    ),
                                  ),
                                  Text(
                                    'Configure your timings and weekly schedule',
                                    style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF6B7280)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, color: Color(0xFF9CA3AF)),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Time Selector Card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF9FAFB),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE5E7EB)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Daily Operating Timings',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF374151),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () async {
                                      final picked = await showTimePicker(
                                        context: context,
                                        initialTime: const TimeOfDay(hour: 9, minute: 0),
                                      );
                                      if (picked != null) {
                                        setModalState(() {
                                          startTime = picked.format(context);
                                        });
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFD1D5DB)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Start Time', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF6B7280))),
                                          const SizedBox(height: 4),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(startTime, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0052CC))),
                                              const Icon(Icons.access_time, size: 16, color: Color(0xFF0052CC)),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () async {
                                      final picked = await showTimePicker(
                                        context: context,
                                        initialTime: const TimeOfDay(hour: 18, minute: 0),
                                      );
                                      if (picked != null) {
                                        setModalState(() {
                                          endTime = picked.format(context);
                                        });
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFD1D5DB)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('End Time', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF6B7280))),
                                          const SizedBox(height: 4),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(endTime, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0052CC))),
                                              const Icon(Icons.access_time, size: 16, color: Color(0xFF0052CC)),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Weekly Schedule & Days Off
                      Text(
                        'Weekly Days Off (Tap to toggle)',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF374151),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Days marked "Off" will be closed for customer token bookings.',
                        style: GoogleFonts.poppins(fontSize: 11.5, color: const Color(0xFF6B7280)),
                      ),
                      const SizedBox(height: 10),

                      // Quick Presets
                      Row(
                        children: [
                          ActionChip(
                            label: Text('Open 7 Days', style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w500)),
                            backgroundColor: daysOff.isEmpty ? const Color(0xFF0052CC).withValues(alpha: 0.12) : const Color(0xFFF3F4F6),
                            side: BorderSide(color: daysOff.isEmpty ? const Color(0xFF0052CC) : const Color(0xFFE5E7EB)),
                            onPressed: () {
                              setModalState(() => daysOff.clear());
                            },
                          ),
                          const SizedBox(width: 8),
                          ActionChip(
                            label: Text('Sunday Off', style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w500)),
                            backgroundColor: daysOff.length == 1 && daysOff.contains('Sunday') ? const Color(0xFF0052CC).withValues(alpha: 0.12) : const Color(0xFFF3F4F6),
                            side: BorderSide(color: daysOff.length == 1 && daysOff.contains('Sunday') ? const Color(0xFF0052CC) : const Color(0xFFE5E7EB)),
                            onPressed: () {
                              setModalState(() {
                                daysOff.clear();
                                daysOff.add('Sunday');
                              });
                            },
                          ),
                          const SizedBox(width: 8),
                          ActionChip(
                            label: Text('Sat & Sun Off', style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w500)),
                            backgroundColor: daysOff.contains('Saturday') && daysOff.contains('Sunday') ? const Color(0xFF0052CC).withValues(alpha: 0.12) : const Color(0xFFF3F4F6),
                            side: BorderSide(color: daysOff.contains('Saturday') && daysOff.contains('Sunday') ? const Color(0xFF0052CC) : const Color(0xFFE5E7EB)),
                            onPressed: () {
                              setModalState(() {
                                daysOff.clear();
                                daysOff.addAll(['Saturday', 'Sunday']);
                              });
                            },
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      // Day Rows
                      ...allDays.map((day) {
                        final isDayOff = daysOff.contains(day);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: isDayOff ? const Color(0xFFFEF2F2) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDayOff ? const Color(0xFFFCA5A5) : const Color(0xFFE5E7EB),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    isDayOff ? Icons.event_busy : Icons.check_circle_outline,
                                    size: 18,
                                    color: isDayOff ? const Color(0xFFDC2626) : const Color(0xFF059669),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    day,
                                    style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isDayOff ? const Color(0xFF991B1B) : const Color(0xFF111827),
                                    ),
                                  ),
                                ],
                              ),
                              GestureDetector(
                                onTap: () {
                                  setModalState(() {
                                    if (isDayOff) {
                                      daysOff.remove(day);
                                    } else {
                                      daysOff.add(day);
                                    }
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: isDayOff ? const Color(0xFFDC2626) : const Color(0xFF059669),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    isDayOff ? 'DAY OFF' : 'OPEN',
                                    style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),

                      const SizedBox(height: 20),

                      // Save Button
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () async {
                            final updatedWorkingHours = {
                              'start': startTime,
                              'end': endTime,
                              'days_off': daysOff.toList(),
                              'working_days': allDays.where((d) => !daysOff.contains(d)).toList(),
                            };

                            try {
                              await ProviderRepository().updateProvider(provider.id, {
                                'working_hours': updatedWorkingHours,
                              });
                              ref.invalidate(providerProfileProvider);
                              await _fetchDashboardData(provider.id);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text('Working hours & days off updated!', style: GoogleFonts.poppins()),
                                    backgroundColor: const Color(0xFF059669),
                                  ),
                                );
                              }
                            } catch (e, st) {
                              if (mounted) {
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      CrashShieldService.instance.reportAndFormat(
                                        'provider_hours_save',
                                        e,
                                        stack: st,
                                        fallback: 'Could not save working hours. Please try again.',
                                      ),
                                      style: GoogleFonts.poppins(),
                                    ),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0052CC),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            elevation: 0,
                          ),
                          child: Text(
                            'Save Availability',
                            style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showDeleteProviderAccountDialog(ProviderModel provider) {
    final deleteCtrl = TextEditingController();
    bool isDeleting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isMatch = deleteCtrl.text.trim() == 'DELETE';
            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              backgroundColor: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.delete_forever, color: Color(0xFFDC2626), size: 30),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Delete Provider Account',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF111827),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'This will permanently delete your provider storefront, active queues, and clinic settings.\n\nYou will be switched to Customer mode and can create a new provider account anytime.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        color: const Color(0xFF6B7280),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: Text(
                        'Type DELETE to confirm deletion:',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFDC2626),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: deleteCtrl,
                      autofocus: true,
                      onChanged: (_) => setDialogState(() {}),
                      style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 2),
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        hintText: 'DELETE',
                        hintStyle: GoogleFonts.poppins(fontSize: 14, color: const Color(0xFFD1D5DB), letterSpacing: 2),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFD1D5DB))),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: isDeleting ? null : () => Navigator.pop(ctx),
                            child: Text(
                              'Cancel',
                              style: GoogleFonts.poppins(fontWeight: FontWeight.w600, color: const Color(0xFF6B7280)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: (!isMatch || isDeleting)
                                ? null
                                : () async {
                                    setDialogState(() => isDeleting = true);
                                    try {
                                      await ProviderRepository().deleteProvider(provider.id);
                                      isProviderMembershipPaid = false;
                                      providerMembershipExpiryDate = null;
                                      await LocalStorageHelper.setString('provider_membership_paid', 'false');
                                      await LocalStorageHelper.setString('provider_membership_expiry', '');
                                      selectedRole = 'Customer';
                                      await LocalStorageHelper.setString('last_active_role', 'Customer');

                                      if (ctx.mounted) Navigator.pop(ctx);
                                      if (mounted) {
                                        ScaffoldMessenger.of(this.context).showSnackBar(
                                          SnackBar(
                                            content: Text('Provider account deleted successfully.', style: GoogleFonts.poppins()),
                                            backgroundColor: const Color(0xFF001F5C),
                                          ),
                                        );
                                        Navigator.pushAndRemoveUntil(
                                          this.context,
                                          MaterialPageRoute(builder: (_) => const HomeScreen()),
                                          (_) => false,
                                        );
                                      }
                                    } catch (e, st) {
                                      if (ctx.mounted) {
                                        setDialogState(() => isDeleting = false);
                                      }
                                      if (mounted) {
                                        ScaffoldMessenger.of(this.context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              CrashShieldService.instance.reportAndFormat(
                                                'provider_delete_account',
                                                e,
                                                stack: st,
                                                fallback: 'Could not delete account right now. Please try again.',
                                              ),
                                              style: GoogleFonts.poppins(),
                                            ),
                                            backgroundColor: Colors.red,
                                          ),
                                        );
                                      }
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              disabledBackgroundColor: const Color(0xFFFCA5A5),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              elevation: 0,
                            ),
                            child: isDeleting
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : Text('Delete', style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 13)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
