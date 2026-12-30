import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../globals.dart';
import '../services/insforge_repository.dart';
import '../services/auth_service.dart';
import '../services/local_storage_helper.dart';
import '../services/notification_service.dart';
import '../services/crash_shield_service.dart';
import '../services/razorpay_payment_service.dart';

/// Provider-side Queue Management Screen.
/// Reads the live queue from InsForge bookings table, updates via polling.
/// All actions (Call Next, Hold, Skip, Complete) persist to the database.
class IndividualQueueManagementScreen extends StatefulWidget {
  const IndividualQueueManagementScreen({super.key});

  @override
  State<IndividualQueueManagementScreen> createState() =>
      _IndividualQueueManagementScreenState();
}

class _IndividualQueueManagementScreenState
    extends State<IndividualQueueManagementScreen>
    with SingleTickerProviderStateMixin {
  final _repo = BookingRepository();

  List<Map<String, dynamic>> _queue = [];    // active (upcoming + in_progress)
  bool _isLoading = true;
  bool _isActing = false;
  bool _isQueueOpen = false;

  bool get _canOperateQueue => isProviderMembershipActive && _isQueueOpen;

  bool _ensureCanOperateQueue() {
    if (!isProviderMembershipActive) {
      if (_isQueueOpen) {
        setState(() => _isQueueOpen = false);
        if (_providerId != null) {
          ProviderRepository().setOpenStatus(_providerId!, false);
        }
      }
      _showMembershipPaywallDialog();
      return false;
    }
    if (!_isQueueOpen) {
      _snack('Open your store first to serve customers.');
      return false;
    }
    return true;
  }

  void _toggleQueueOpen(bool targetState) {
    if (targetState && !isProviderMembershipActive) {
      if (_isQueueOpen) {
        setState(() => _isQueueOpen = false);
      }
      if (_providerId != null) {
        ProviderRepository().setOpenStatus(_providerId!, false);
      }
      _showMembershipPaywallDialog();
      return;
    }
    setState(() => _isQueueOpen = targetState);
    if (_providerId != null) {
      ProviderRepository().setOpenStatus(_providerId!, _isQueueOpen);
    }
    _snack(_isQueueOpen ? '● Queue OPEN' : '🔒 Queue CLOSED');
  }

  void _showMembershipPaywallDialog() {
    final promoCtrl = TextEditingController();
    bool isPromoApplied = false;
    String? appliedPromoCode;
    int appliedPromoDays = 0;
    String? promoError;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          actionsPadding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF001F5C).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.workspace_premium, color: Color(0xFF001F5C), size: 24),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Activate Store & Queue',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16)),
                    Text(
                      isPromoApplied
                          ? 'Promo $appliedPromoCode: ${promoDurationLabel(appliedPromoDays)}'
                          : 'TokenX Membership (₹99/yr)',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: isPromoApplied ? const Color(0xFF059669) : const Color(0xFF737685),
                        fontWeight: isPromoApplied ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFCA5A5)),
                ),
                child: Text(
                  'Providers cannot post their listing or go live to customers until membership is active. You cannot open the store or queue until membership is activated.',
                  style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF991B1B)),
                ),
              ),
              const SizedBox(height: 12),
              // Promo Code input
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isPromoApplied ? const Color(0xFF10B981) : const Color(0xFFE5E7EB),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Have a Promo Code?',
                      style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    if (isPromoApplied) ...[
                      Row(
                        children: [
                          const Icon(Icons.check_circle, color: Color(0xFF059669), size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '$appliedPromoCode applied! ${promoDurationLabel(appliedPromoDays)}.',
                              style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF065F46)),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => setDialogState(() {
                              isPromoApplied = false;
                              appliedPromoCode = null;
                              appliedPromoDays = 0;
                              promoCtrl.clear();
                              promoError = null;
                            }),
                            child: const Icon(Icons.close, size: 16, color: Color(0xFF065F46)),
                          ),
                        ],
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 36,
                              child: TextField(
                                controller: promoCtrl,
                                autocorrect: false,
                                enableSuggestions: false,
                                textCapitalization: TextCapitalization.characters,
                                style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.bold),
                                decoration: InputDecoration(
                                  hintText: 'Promo code (CAPS, no spaces)',
                                  hintStyle: GoogleFonts.poppins(fontSize: 10.5, color: Colors.grey),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            height: 36,
                            child: ElevatedButton(
                              onPressed: () {
                                final raw = promoCtrl.text;
                                final days = resolveProviderPromoDurationDays(raw);
                                if (days != null) {
                                  setDialogState(() {
                                    isPromoApplied = true;
                                    appliedPromoCode = raw;
                                    appliedPromoDays = days;
                                    promoError = null;
                                  });
                                } else {
                                  setDialogState(() {
                                    promoError = promoValidationErrorMessage(raw);
                                  });
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF001F5C),
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              child: Text('Apply', style: GoogleFonts.poppins(fontSize: 11, color: Colors.white)),
                            ),
                          ),
                        ],
                      ),
                      if (promoError != null) ...[
                        const SizedBox(height: 4),
                        Text(promoError!, style: GoogleFonts.poppins(fontSize: 10, color: const Color(0xFFDC2626))),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (!isPromoApplied)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'TokenX Verified Business Account\n100% of customer service fees are settled directly to you!',
                    style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF1E40AF)),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('Cancel', style: GoogleFonts.poppins(color: const Color(0xFF737685))),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                String? codeToRedeem =
                    isPromoApplied ? appliedPromoCode : null;
                int daysToRedeem = appliedPromoDays;
                if (codeToRedeem == null && promoCtrl.text.isNotEmpty) {
                  final raw = promoCtrl.text;
                  final days = resolveProviderPromoDurationDays(raw);
                  if (days == null) {
                    setDialogState(() {
                      promoError = promoValidationErrorMessage(raw);
                    });
                    return;
                  }
                  codeToRedeem = raw;
                  daysToRedeem = days;
                }
                Navigator.pop(dialogCtx);
                if (codeToRedeem != null) {
                  final code = codeToRedeem;
                  final days = daysToRedeem > 0
                      ? daysToRedeem
                      : kProviderSubscriptionDurationDays;
                  final now = DateTime.now();
                  final expiry = now.add(Duration(days: days));
                  isProviderMembershipPaid = true;
                  providerMembershipExpiryDate = expiry;
                  providerMembershipPurchasedDate = now;
                  setState(() => _isQueueOpen = true);
                  await LocalStorageHelper.setString('provider_membership_paid', 'true');
                  await LocalStorageHelper.setString('provider_membership_expiry', expiry.toIso8601String());
                  await LocalStorageHelper.setString('provider_membership_purchased', now.toIso8601String());
                  await LocalStorageHelper.setString('provider_membership_promo', code);
                  final hist = [
                    {
                      'id': 'MEM-${now.millisecondsSinceEpoch}',
                      'plan': providerMembershipPlanName,
                      'amount': 0.0,
                      'purchased_at': now.toIso8601String(),
                      'valid_from': now.toIso8601String(),
                      'valid_until': expiry.toIso8601String(),
                      'status': 'ACTIVE',
                      'payment_method': 'Promo Code ($code)',
                      'transaction_ref': 'PROMO-$code-${now.millisecondsSinceEpoch}',
                      'promo_code': code,
                    }
                  ];
                  providerMembershipHistory = hist;
                  await LocalStorageHelper.setString('provider_membership_history', jsonEncode(hist));
                  if (_providerId != null) {
                    await ProviderRepository().updateProvider(_providerId!, {'is_active': true, 'is_open': true, 'is_verified': true});
                    await ProviderRepository().setOpenStatus(_providerId!, true);
                    try {
                      await NotificationService().notifySubscriptionActivated(
                        providerId: _providerId!,
                        expiryDate: expiry,
                        amount: 0.0,
                      );
                    } catch (_) {}
                  }
                  _snack('🎉 Promo $code Activated! Store & Queue are now OPEN (${promoDurationLabel(days)}).');
                } else {
                  await _payProviderSubscription();
                }
              },
              icon: Icon(isPromoApplied ? Icons.card_giftcard : Icons.payment, size: 16, color: Colors.white),
              label: Text(
                isPromoApplied
                    ? 'Claim ${promoDurationLabel(appliedPromoDays)}'
                    : 'Pay ₹99/yr via Razorpay',
                  style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: isPromoApplied ? const Color(0xFF059669) : const Color(0xFF001F5C),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _payProviderSubscription() async {
    final now = DateTime.now();
    final expiry = now.add(const Duration(days: kProviderSubscriptionDurationDays));
    final txnRef = 'SUB-${now.millisecondsSinceEpoch}';

    void finalizeActivation(String paymentMethod, String finalRef) async {
      isProviderMembershipPaid = true;
      providerMembershipExpiryDate = expiry;
      providerMembershipPurchasedDate = now;
      setState(() => _isQueueOpen = true);
      await LocalStorageHelper.setString('provider_membership_paid', 'true');
      await LocalStorageHelper.setString('provider_membership_expiry', expiry.toIso8601String());
      await LocalStorageHelper.setString('provider_membership_purchased', now.toIso8601String());
      final hist = [
        {
          'id': 'MEM-${now.millisecondsSinceEpoch}',
          'plan': providerMembershipPlanName,
          'amount': kProviderAnnualSubscriptionFee,
          'purchased_at': now.toIso8601String(),
          'valid_from': now.toIso8601String(),
          'valid_until': expiry.toIso8601String(),
          'status': 'ACTIVE',
          'payment_method': paymentMethod,
          'transaction_ref': finalRef,
        }
      ];
      providerMembershipHistory = hist;
      await LocalStorageHelper.setString('provider_membership_history', jsonEncode(hist));

      if (_providerId != null) {
        await ProviderRepository().updateProvider(_providerId!, {
          'is_active': true,
          'is_open': true,
          'is_verified': true,
        });
        await ProviderRepository().setOpenStatus(_providerId!, true);
        try {
          await NotificationService().notifySubscriptionActivated(
            providerId: _providerId!,
            expiryDate: expiry,
            amount: kProviderAnnualSubscriptionFee,
          );
        } catch (_) {}
      }
    }

    final outcome = await RazorpayPaymentService.payProviderSubscription(
      amount: kProviderAnnualSubscriptionFee,
      transactionRef: txnRef,
      providerId: _providerId,
      prefillName: userFullName.isNotEmpty ? userFullName : null,
      prefillEmail: userEmail.isNotEmpty ? userEmail : null,
      prefillContact: userPhone.isNotEmpty ? userPhone : null,
    );
    if (!outcome.succeeded) {
      if (outcome.message != null) {
        _snack(outcome.message!);
      }
      return;
    }

    finalizeActivation(outcome.paymentMethod, outcome.transactionRef);
    _snack('● Provider Membership Active! Store & Queue are now OPEN & LIVE.');
  }

  Widget _buildMembershipBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, color: Color(0xFFDC2626), size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Listing Inactive · ₹99/yr Membership Due',
                  style: GoogleFonts.poppins(
                      fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF991B1B)),
                ),
                Text(
                  'Pay ₹99/yr fee to open your store & go live to customers.',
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
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            child: Text('Pay ₹99',
                style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  Timer? _pollingTimer;

  String? _providerId;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _pulseAnimation =
        Tween<double>(begin: 0.85, end: 1.15).animate(_pulseController);

    _resolveProviderId().then((_) {
      _fetchQueue();
      _pollingTimer = Timer.periodic(const Duration(seconds: 5), (_) => _fetchQueue());
    });
  }

  /// Resolve the actual provider ID:
  ///  - Production: look up providers.profile_id = currentUser.id
  ///  - Dev bypass: use kDevProviderId
  Future<void> _resolveProviderId() async {
    if (kDevelopmentAuthBypass) {
      _providerId = kDevProviderId;
      return;
    }
    try {
      final uid = AuthService.currentUser?.id;
      if (uid == null) return;
      final prov = await ProviderRepository().getByProfileId(uid);
      _providerId = prov?['id'] as String?;
      _isQueueOpen = isProviderMembershipActive && (prov?['is_open'] == true);
    } catch (_) {}
  }

  Future<void> _fetchQueue() async {
    if (_providerId == null) return;
    try {
      final data = await _repo.getProviderQueue(_providerId!);
      if (!isProviderMembershipActive && _isQueueOpen) {
        _isQueueOpen = false;
        ProviderRepository().setOpenStatus(_providerId!, false);
      }
      if (mounted) {
        setState(() {
          _queue = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _serving =>
      _queue.where((b) => b['status'] == 'in_progress').toList();

  List<Map<String, dynamic>> get _waiting =>
      _queue.where((b) => b['status'] == 'upcoming').toList();

  Map<String, dynamic>? get _servingToken =>
      _serving.isNotEmpty ? _serving.first : null;

  String _displayToken(Map<String, dynamic> booking) {
    final display = booking['token_display'] as String?;
    if (display != null && display.isNotEmpty) return display;
    final num = booking['token_number'];
    return 'TK-${num.toString().padLeft(3, '0')}';
  }

  Future<void> _callNext() async {
    if (!_ensureCanOperateQueue()) return;
    if (_providerId == null || _isActing) return;
    setState(() => _isActing = true);
    try {
      await _repo.callNext(_providerId!);
      await _fetchQueue();
      _snack('✅ Next patient called!');
    } catch (e, st) {
      _snack(CrashShieldService.instance.reportAndFormat(
        'queue_call_next',
        e,
        stack: st,
        fallback: 'Could not call the next token. Please try again.',
      ));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _holdCurrent() async {
    if (!_ensureCanOperateQueue()) return;
    if (_providerId == null || _isActing || _servingToken == null) return;
    setState(() => _isActing = true);
    try {
      await _repo.holdCurrent(_providerId!);
      await _fetchQueue();
      _snack('⏸ Token put on hold');
    } catch (e, st) {
      _snack(CrashShieldService.instance.reportAndFormat(
        'queue_hold_current',
        e,
        stack: st,
        fallback: 'Could not place token on hold. Please try again.',
      ));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _skipNext() async {
    if (!_ensureCanOperateQueue()) return;
    if (_providerId == null || _isActing || _waiting.isEmpty) return;
    setState(() => _isActing = true);
    try {
      await _repo.skipNext(_providerId!);
      await _fetchQueue();
      _snack('⏭ Token skipped');
    } catch (e, st) {
      _snack(CrashShieldService.instance.reportAndFormat(
        'queue_skip_next',
        e,
        stack: st,
        fallback: 'Could not skip token right now. Please try again.',
      ));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _completeToken(String bookingId) async {
    if (!_ensureCanOperateQueue()) return;
    if (_isActing) return;
    
    // Find booking details
    final booking = _queue.firstWhere(
      (b) => (b['id'] as String?) == bookingId,
      orElse: () => _servingToken != null && (_servingToken!['id'] as String?) == bookingId
          ? _servingToken!
          : <String, dynamic>{},
    );

    if (booking['status'] == 'expired' || isBookingExpired(booking)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ Expired appointments cannot be completed.'),
            backgroundColor: Color(0xFFBA1A1A),
          ),
        );
      }
      return;
    }

    final tokenDisplay = booking['token_display'] as String? ?? 'Token';
    final customerName = (booking['profiles']?['full_name'] as String?) ??
        (booking['customer_name'] as String?) ??
        'Customer';
    final service = booking['service'] as String? ?? 'Service';
    
    final amountCtrl = TextEditingController(text: '500');
    bool markSettled = true;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.circle,
                      color: Color(0xFF059669), size: 14),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Complete & Settle',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$tokenDisplay · $customerName',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, fontSize: 14),
                ),
                Text(
                  service,
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: const Color(0xFF737685)),
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () {
                    setDialogState(() {
                      markSettled = !markSettled;
                    });
                  },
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
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Mark Customer Payment as Settled',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: markSettled
                                ? const Color(0xFF059669)
                                : const Color(0xFF1B1C1C),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (markSettled) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Customer Fee Received (₹)',
                      prefixIcon: const Icon(Icons.currency_rupee, size: 16),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogCtx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Confirm & Complete',
                    style: TextStyle(color: Colors.white)),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true) return;

    final settledAmt = markSettled
        ? (double.tryParse(amountCtrl.text.trim()) ?? 500.0)
        : null;

    setState(() => _isActing = true);
    try {
      await _repo.updateStatus(bookingId, 'completed', providerSettledAmount: settledAmt);
      await _fetchQueue();
      _snack(settledAmt != null
          ? '● Token completed & ₹${settledAmt.toInt()} payment settled!'
          : '● Token completed');
    } catch (e, st) {
      _snack(CrashShieldService.instance.reportAndFormat(
        'queue_complete_token',
        e,
        stack: st,
        fallback: 'Could not complete this token right now. Please try again.',
      ));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    final isSuccess = msg.startsWith('●') || msg.contains('settled') || msg.contains('completed');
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
                msg.replaceFirst(RegExp(r'^[●✅▶🔒⚠️]\s*', unicode: true), ''),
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

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Color _statusColor(String? status) {
    switch (status) {
      case 'in_progress':
        return const Color(0xFF0052CC);
      case 'upcoming':
        return const Color(0xFF059669);
      case 'postponed':
        return const Color(0xFFD97706);
      default:
        return const Color(0xFF737685);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Queue Management',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        actions: [
          Row(
            children: [
              Text(
                (isProviderMembershipActive && _isQueueOpen) ? 'Open' : 'Closed',
                style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12),
              ),
              Switch(
                value: isProviderMembershipActive && _isQueueOpen,
                activeColor: const Color(0xFF47A1FF),
                onChanged: (v) => _toggleQueueOpen(v),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              const SizedBox(width: 8),
            ],
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _fetchQueue,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isProviderMembershipActive) _buildMembershipBanner(),
                    // ── Now Serving Hero ──
                    _buildNowServingHero().animate().fadeIn(duration: 350.ms),
                    const SizedBox(height: 16),

                    // ── Stats ──
                    Row(
                      children: [
                        _buildStatPill('Waiting', '${_waiting.length}',
                            const Color(0xFF059669)),
                        const SizedBox(width: 8),
                        _buildStatPill('Serving',
                            '${_serving.length}', const Color(0xFF0052CC)),
                      ],
                    ).animate().fadeIn(duration: 350.ms, delay: 100.ms),
                    const SizedBox(height: 16),

                    // ── Action buttons ──
                    _buildActionToolbar()
                        .animate()
                        .fadeIn(duration: 350.ms, delay: 150.ms),
                    const SizedBox(height: 24),

                    // ── Waiting Queue ──
                    _buildSectionHeader(
                        '⏳ Waiting (${_waiting.length})',
                        const Color(0xFF059669)),
                    const SizedBox(height: 8),
                    _waiting.isEmpty
                        ? _buildEmptyBox('No customers in waiting queue')
                        : Column(
                            children: _waiting
                                .asMap()
                                .entries
                                .map((e) =>
                                    _buildTokenCard(e.value, position: e.key + 1))
                                .toList(),
                          ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildNowServingHero() {
    final token = _servingToken;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0052CC), Color(0xFF003DA3)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0052CC).withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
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
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.white70,
                  letterSpacing: 1.5,
                ),
              ),
              AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (_, child) =>
                    Transform.scale(scale: _pulseAnimation.value, child: child),
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF4ADE80),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          token == null
              ? Text(
                  'No active token',
                  style: GoogleFonts.poppins(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.white54,
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayToken(token),
                      style: GoogleFonts.poppins(
                        fontSize: 42,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      token['profiles']?['full_name'] as String? ??
                          'Customer',
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      token['service'] as String? ?? '',
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    // Complete current button
                    GestureDetector(
                      onTap: _isActing
                          ? null
                          : () => _completeToken(token['id'] as String),
                      child: Opacity(
                        opacity: _canOperateQueue ? 1.0 : 0.45,
                        child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4ADE80).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: const Color(0xFF4ADE80).withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.task_alt,
                                color: Color(0xFF4ADE80), size: 16),
                            const SizedBox(width: 6),
                            Text(
                              'Mark Complete',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF4ADE80),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ),
                  ],
                ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildServingStat('In Queue', '${_waiting.length}'),
              const SizedBox(width: 24),
              _buildServingStat('Est. Wait',
                  '~${_waiting.length * 15} min'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildServingStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: GoogleFonts.poppins(fontSize: 10, color: Colors.white60)),
        Text(value,
            style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.white)),
      ],
    );
  }

  Widget _buildStatPill(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(value,
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            Text(label,
                style: GoogleFonts.poppins(
                    fontSize: 10,
                    color: color.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _buildActionToolbar() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _buildActionButton('Call Next', Icons.skip_next,
            const Color(0xFF0052CC), _canOperateQueue ? _callNext : null),
        _buildActionButton(
            'Hold',
            Icons.pause_outlined,
            const Color(0xFFD97706),
            _canOperateQueue && _servingToken != null ? _holdCurrent : null),
        _buildActionButton(
            'Skip Next',
            Icons.double_arrow,
            const Color(0xFF7C3AED),
            _canOperateQueue && _waiting.isNotEmpty ? _skipNext : null),
      ],
    );
  }

  Widget _buildActionButton(
      String label, IconData icon, Color color, VoidCallback? onTap) {
    final disabled = onTap == null || _isActing;
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: Opacity(
        opacity: disabled ? 0.45 : 1.0,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                  color: color.withValues(alpha: 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 16),
              const SizedBox(width: 6),
              Text(label,
                  style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color color) {
    return Text(
      title,
      style: GoogleFonts.poppins(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: const Color(0xFF1B1C1C)),
    );
  }

  Widget _buildEmptyBox(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E2E1)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF059669).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.circle,
                size: 20, color: Color(0xFF059669)),
          ),
          const SizedBox(height: 8),
          Text(message,
              style: GoogleFonts.poppins(
                  fontSize: 13, color: const Color(0xFF737685))),
        ],
      ),
    );
  }

  Widget _buildTokenCard(Map<String, dynamic> booking, {int? position}) {
    final status = booking['status'] as String? ?? 'upcoming';
    final color = _statusColor(status);
    final tokenDisplay = _displayToken(booking);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE4E2E1)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 4,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          // Position badge
          if (position != null)
            Container(
              width: 28,
              height: 28,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F2FF),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Text(
                '$position',
                style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0052CC)),
              ),
            ),
          // Token badge
          Container(
            width: 60,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            alignment: Alignment.center,
            child: Text(
              tokenDisplay,
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: color,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Customer',
                  style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1B1C1C)),
                ),
                Text(
                  booking['service'] as String? ?? 'Service',
                  style: GoogleFonts.poppins(
                      fontSize: 11, color: const Color(0xFF737685)),
                ),
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    status.replaceAll('_', ' ').toUpperCase(),
                    style: GoogleFonts.poppins(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: color),
                  ),
                ),
              ],
            ),
          ),

          // Mini actions
          Row(
            children: [
              if (status == 'upcoming') ...[
                _buildMiniBtn(Icons.pause_outlined,
                    const Color(0xFFD97706), () async {
                  if (!_ensureCanOperateQueue()) return;
                  await _repo.updateStatus(
                      booking['id'] as String, 'postponed');
                  _fetchQueue();
                }),
                const SizedBox(width: 4),
                _buildMiniBtn(Icons.check, const Color(0xFF0052CC), () async {
                  if (!_ensureCanOperateQueue()) return;
                  // Mark as in_progress manually
                  await _repo.updateStatus(
                      booking['id'] as String, 'in_progress');
                  _fetchQueue();
                }),
              ],
              if (status == 'in_progress')
                _buildMiniBtn(Icons.task_alt, const Color(0xFF059669),
                    () => _completeToken(booking['id'] as String)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniBtn(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: _canOperateQueue ? 1.0 : 0.45,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }
}
