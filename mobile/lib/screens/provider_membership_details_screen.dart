import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../globals.dart';
import '../services/insforge_repository.dart';
import '../services/local_storage_helper.dart';
import '../services/notification_service.dart';
import '../services/razorpay_payment_service.dart';
import '../widgets/provider_membership_card.dart';

/// Full-page Membership Details screen opened from Profile > Financials > More.
/// Displays the TokenX Pro Partner card at the top followed by exact dates,
/// times, payment gateway details, store-access rules, and payment history.
class ProviderMembershipDetailsScreen extends StatefulWidget {
  final String? providerId;
  final String? businessName;
  final String? prefillEmail;
  final String? prefillPhone;
  final VoidCallback? onMembershipUpdated;

  const ProviderMembershipDetailsScreen({
    super.key,
    this.providerId,
    this.businessName,
    this.prefillEmail,
    this.prefillPhone,
    this.onMembershipUpdated,
  });

  @override
  State<ProviderMembershipDetailsScreen> createState() =>
      _ProviderMembershipDetailsScreenState();
}

class _ProviderMembershipDetailsScreenState
    extends State<ProviderMembershipDetailsScreen> {
  final TextEditingController _promoCtrl = TextEditingController();
  bool _isPromoApplied = false;
  String? _appliedPromoCode;
  int _appliedPromoDays = 0;
  String? _promoError;
  bool _isProcessing = false;

  @override
  void dispose() {
    _promoCtrl.dispose();
    super.dispose();
  }

  void _applyPromoCode() {
    final raw = _promoCtrl.text;
    final days = resolveProviderPromoDurationDays(raw);
    if (days != null) {
      setState(() {
        _isPromoApplied = true;
        _appliedPromoCode = raw;
        _appliedPromoDays = days;
        _promoError = null;
      });
    } else {
      setState(() {
        _isPromoApplied = false;
        _appliedPromoCode = null;
        _appliedPromoDays = 0;
        _promoError = promoValidationErrorMessage(raw);
      });
    }
  }

  void _removePromoCode() {
    setState(() {
      _isPromoApplied = false;
      _appliedPromoCode = null;
      _appliedPromoDays = 0;
      _promoCtrl.clear();
      _promoError = null;
    });
  }

  Future<void> _activateMembership({
    required double amount,
    required int durationDays,
    required String paymentMethod,
    required String transactionRef,
    String? promoCode,
  }) async {
    final now = DateTime.now();
    final expiry = now.add(Duration(days: durationDays));

    isProviderMembershipPaid = true;
    providerMembershipPurchasedDate = now;
    providerMembershipExpiryDate = expiry;

    for (final item in providerMembershipHistory) {
      if (item['status'] == 'ACTIVE') {
        item['status'] = 'RENEWED';
      }
    }
    providerMembershipHistory.insert(0, <String, dynamic>{
      'id': 'MEM-${now.millisecondsSinceEpoch}',
      'plan': providerMembershipPlanName,
      'amount': amount,
      'purchased_at': now.toIso8601String(),
      'valid_from': now.toIso8601String(),
      'valid_until': expiry.toIso8601String(),
      'status': 'ACTIVE',
      'payment_method': paymentMethod,
      'transaction_ref': transactionRef,
      if (promoCode != null) 'promo_code': promoCode,
    });

    await LocalStorageHelper.setString('provider_membership_paid', 'true');
    await LocalStorageHelper.setString(
      'provider_membership_expiry',
      expiry.toIso8601String(),
    );
    await LocalStorageHelper.setString(
      'provider_membership_purchased',
      now.toIso8601String(),
    );
    await LocalStorageHelper.setString(
      'provider_membership_history',
      jsonEncode(providerMembershipHistory),
    );
    if (promoCode != null) {
      await LocalStorageHelper.setString(
        'provider_membership_promo',
        promoCode,
      );
    }

    final pid = widget.providerId;
    if (pid != null && pid.isNotEmpty) {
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
    }

    widget.onMembershipUpdated?.call();

    if (mounted) {
      setState(() {
        _isPromoApplied = false;
        _appliedPromoCode = null;
        _appliedPromoDays = 0;
        _promoCtrl.clear();
        _promoError = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            promoCode != null
                ? 'Promo $promoCode activated until ${formatMembershipDate(expiry)}. Store is unlocked.'
                : 'Annual Membership activated until ${formatMembershipDate(expiry)}. Store is unlocked.',
            style: GoogleFonts.poppins(fontSize: 13),
          ),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    }
  }

  DateTime? _resolveActivatedDate() {
    if (providerMembershipPurchasedDate != null) {
      return providerMembershipPurchasedDate;
    }
    if (providerMembershipHistory.isNotEmpty) {
      final raw = providerMembershipHistory.first['purchased_at']?.toString();
      if (raw != null && raw.isNotEmpty) {
        return DateTime.tryParse(raw);
      }
    }
    return null;
  }

  Map<String, dynamic>? get _latestTransaction =>
      providerMembershipHistory.isNotEmpty
          ? providerMembershipHistory.first
          : null;

  Future<void> _handleRenewOrActivate() async {
    if (_isProcessing) return;

    // Auto-validate/apply typed promo code even if user skipped tapping Apply.
    String? promoToRedeem = _isPromoApplied ? _appliedPromoCode : null;
    int promoDaysToRedeem = _appliedPromoDays;
    if (promoToRedeem == null && _promoCtrl.text.isNotEmpty) {
      final raw = _promoCtrl.text;
      final days = resolveProviderPromoDurationDays(raw);
      if (days == null) {
        setState(() {
          _promoError = promoValidationErrorMessage(raw);
        });
        return;
      }
      setState(() {
        _isPromoApplied = true;
        _appliedPromoCode = raw;
        _appliedPromoDays = days;
        _promoError = null;
      });
      promoToRedeem = raw;
      promoDaysToRedeem = days;
    }

    setState(() => _isProcessing = true);

    try {
      if (promoToRedeem != null) {
        final code = promoToRedeem;
        final days = promoDaysToRedeem > 0
            ? promoDaysToRedeem
            : kProviderSubscriptionDurationDays;
        await _activateMembership(
          amount: 0.0,
          durationDays: days,
          paymentMethod: 'Promo Code ($code)',
          transactionRef: 'PROMO-$code-${DateTime.now().millisecondsSinceEpoch}',
          promoCode: code,
        );
        return;
      }

      final txnRef = 'SUB-${DateTime.now().millisecondsSinceEpoch}';
      final outcome = await RazorpayPaymentService.payProviderSubscription(
        amount: kProviderAnnualSubscriptionFee,
        transactionRef: txnRef,
        providerId: widget.providerId,
        prefillName: widget.businessName ??
            (userFullName.isNotEmpty ? userFullName : null),
        prefillEmail: widget.prefillEmail ??
            (userEmail.isNotEmpty ? userEmail : null),
        prefillContact: widget.prefillPhone ??
            (userPhone.isNotEmpty ? userPhone : null),
      );

      if (!mounted) return;
      if (!outcome.succeeded) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              outcome.message ?? 'Payment cancelled. Please try again.',
              style: GoogleFonts.poppins(fontSize: 13),
            ),
            backgroundColor: const Color(0xFF1E293B),
          ),
        );
        return;
      }

      await _activateMembership(
        amount: kProviderAnnualSubscriptionFee,
        durationDays: kProviderSubscriptionDurationDays,
        paymentMethod: outcome.paymentMethod,
        transactionRef: outcome.transactionRef,
      );
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isActive = isProviderMembershipActive;
    final expiry = providerMembershipExpiryDate;
    final activated = _resolveActivatedDate();
    final isExpired = !isActive && expiry != null;
    final latest = _latestTransaction;
    final latestAmt =
        (latest?['amount'] as num?)?.toDouble() ?? kProviderAnnualSubscriptionFee;
    final latestMethod =
        latest?['payment_method']?.toString() ?? 'Razorpay (Token-X)';
    final latestRef = latest?['transaction_ref']?.toString() ?? '—';

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Membership Details',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Hero Card on Top (without redundant action buttons inside the card)
                ProviderMembershipCard(
                  isActive: isActive,
                  planName: providerMembershipPlanName,
                  annualFee: kProviderAnnualSubscriptionFee,
                  expiryDate: expiry,
                  showActions: false,
                ),
                const SizedBox(height: 16),

                // Store Access Status Alert when expired/inactive
                if (!isActive)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.lock_outline,
                          color: Color(0xFFDC2626),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isExpired
                                ? 'Your membership has ended and your store is currently locked. Renew your ₹99/yr plan via Razorpay to reopen your storefront.'
                                : 'Your annual membership is not activated yet. Activate for ₹99/yr via Razorpay to open your store.',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF991B1B),
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Detailed Subscription Info Card (Dates, Times, Fee, Method, Ref)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Subscription Summary',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1B1C1C),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _detailRow(
                        'Plan Name',
                        latest?['plan']?.toString() ??
                            providerMembershipPlanName,
                      ),
                      _divider(),
                      _detailRow(
                        'Validity Cycle',
                        '1 Year (365 Days from activation)',
                      ),
                      _divider(),
                      _detailRow(
                        'Status',
                        isActive
                            ? 'Active · Storefront Unlocked'
                            : (isExpired
                                ? 'Expired · Storefront Locked'
                                : 'Inactive · Payment Required'),
                        valueColor: isActive
                            ? const Color(0xFF059669)
                            : const Color(0xFFDC2626),
                      ),
                      _divider(),
                      _detailRow(
                        'Amount Paid',
                        latestAmt == 0
                            ? 'FREE (Promo Applied)'
                            : '₹${latestAmt.toStringAsFixed(2)} / year',
                      ),
                      _divider(),
                      _detailRow(
                        'Activated Date & Time',
                        activated != null
                            ? formatMembershipDateTime(activated)
                            : 'Not Activated',
                      ),
                      _divider(),
                      _detailRow(
                        'Valid Until Date & Time',
                        expiry != null
                            ? formatMembershipDateTime(expiry)
                            : 'Not Activated',
                        valueColor: isActive
                            ? const Color(0xFF0052CC)
                            : const Color(0xFFDC2626),
                      ),
                      _divider(),
                      _detailRow('Payment Gateway', latestMethod),
                      _divider(),
                      _detailRow('Transaction Ref', latestRef),
                      if (widget.businessName != null &&
                          widget.businessName!.trim().isNotEmpty) ...[
                        _divider(),
                        _detailRow(
                          'Registered Store',
                          widget.businessName!.trim(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Benefits Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Included Annual Benefits',
                        style: GoogleFonts.poppins(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1B1C1C),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _benefitItem('Unlimited live tokens & queue bookings'),
                      _benefitItem(
                        'Real-time queue & availability status for customers',
                      ),
                      _benefitItem(
                        '100% of your service fee kept directly by you',
                      ),
                      _benefitItem(
                        'Store automatically stays open only while plan is active',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Payment History
                Text(
                  'Activation & Payment History',
                  style: GoogleFonts.poppins(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1B1C1C),
                  ),
                ),
                const SizedBox(height: 10),
                if (providerMembershipHistory.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      children: [
                        const Icon(
                          Icons.receipt_long_outlined,
                          size: 36,
                          color: Color(0xFF9E9E9E),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No membership transactions recorded yet.',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: const Color(0xFF737685),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...providerMembershipHistory.map(_buildHistoryItem),
              ],
            ),
          ),

          // Bottom Action Bar
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_isPromoApplied)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF6EE7B7)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle,
                            color: Color(0xFF059669),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Promo $_appliedPromoCode applied! ${promoDurationLabel(_appliedPromoDays)}.',
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF065F46),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove promo code',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: _isProcessing ? null : _removePromoCode,
                            icon: const Icon(
                              Icons.close,
                              size: 16,
                              color: Color(0xFF065F46),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 40,
                            child: TextField(
                              controller: _promoCtrl,
                              enabled: !_isProcessing,
                              keyboardType: TextInputType.text,
                              autocorrect: false,
                              textCapitalization: TextCapitalization.characters,
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Have a promo code? (CAPS, no spaces)',
                                hintStyle: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.normal,
                                  color: Colors.grey[500],
                                  letterSpacing: 0,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 40,
                          child: ElevatedButton(
                            onPressed: _isProcessing ? null : _applyPromoCode,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF001F5C),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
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
                    if (_promoError != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _promoError!,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: const Color(0xFFDC2626),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _isProcessing ? null : _handleRenewOrActivate,
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              _isPromoApplied
                                  ? Icons.card_giftcard
                                  : Icons.lock_open,
                              color: Colors.white,
                              size: 18,
                            ),
                      label: Text(
                        _isPromoApplied
                            ? 'Activate ${promoDurationLabel(_appliedPromoDays)} (₹0)'
                            : (isActive
                                ? 'Renew / Extend (₹${kProviderAnnualSubscriptionFee.toInt()}/yr via Razorpay)'
                                : 'Pay ₹${kProviderAnnualSubscriptionFee.toInt()}/yr via Razorpay & Unlock Store'),
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isPromoApplied
                            ? const Color(0xFF059669)
                            : const Color(0xFF001F5C),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value, {Color? valueColor}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          flex: 4,
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: const Color(0xFF737685),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 6,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: valueColor ?? const Color(0xFF1B1C1C),
            ),
          ),
        ),
      ],
    );
  }

  Widget _divider() => const Divider(height: 18, color: Color(0xFFF1F5F9));

  Widget _benefitItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: Icon(Icons.check_circle, size: 14, color: Color(0xFF059669)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: const Color(0xFF374151),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryItem(Map<String, dynamic> h) {
    final amt = (h['amount'] as num?)?.toDouble() ??
        kProviderAnnualSubscriptionFee;
    final status = h['status']?.toString() ?? 'ACTIVE';
    final purchasedAtStr = h['purchased_at']?.toString();
    final pDate =
        purchasedAtStr != null ? DateTime.tryParse(purchasedAtStr) : null;
    final validUntilStr = h['valid_until']?.toString();
    final vDate =
        validUntilStr != null ? DateTime.tryParse(validUntilStr) : null;
    final method = h['payment_method']?.toString() ?? 'Razorpay (Token-X)';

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
              Expanded(
                child: Text(
                  h['plan']?.toString() ?? providerMembershipPlanName,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1B1C1C),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                amt == 0 ? 'FREE (Promo)' : '₹${amt.toInt()}',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0052CC),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            pDate != null
                ? 'Activated: ${formatMembershipDateTime(pDate)}'
                : 'Activated',
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: const Color(0xFF4B5563),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            vDate != null
                ? 'Valid Until: ${formatMembershipDateTime(vDate)}'
                : '1 Year Validity',
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: const Color(0xFF059669),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '$method · Ref: ${h['transaction_ref'] ?? h['id'] ?? '—'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    color: const Color(0xFF9CA3AF),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
  }
}
