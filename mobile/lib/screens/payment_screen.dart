import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'live_queue_tracking_screen.dart';
import '../globals.dart';
import '../services/auth_service.dart';
import '../services/crash_shield_service.dart';
import '../services/env_config.dart';
import '../services/insforge_repository.dart';
import '../services/razorpay_payment_service.dart';

/// Token-X Razorpay-only Payment Checkout Screen.
/// Processes customer booking token payments strictly through Razorpay
/// (which supports UPI, GPay, PhonePe, Paytm, Cards, Wallets & Netbanking).
class PaymentScreen extends StatefulWidget {
  final double baseFee;
  final double payableAmount;
  final String providerId;
  final String providerName;
  final String serviceName;
  final String paymentMethod;
  final String? bookingAddress;
  final DateTime? queueDate;
  final String? bookingTime;

  const PaymentScreen({
    super.key,
    this.baseFee = 500.0,
    this.payableAmount = kCustomerTokenFee,
    this.providerId = '',
    this.providerName = '',
    this.serviceName = 'Consultation',
    this.paymentMethod = 'razorpay',
    this.bookingAddress,
    this.queueDate,
    this.bookingTime,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final TextEditingController _promoCtrl = TextEditingController();
  bool _isPromoApplied = false;
  String? _promoError;
  bool _isProcessing = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _promoCtrl.dispose();
    super.dispose();
  }

  double get _effectivePayableAmount =>
      _isPromoApplied ? 0.0 : widget.payableAmount;

  bool get _hasRazorpayEnabled =>
      RazorpayPaymentService.isConfigured ||
      EnvConfig.razorpayFunctionsBaseUrl.trim().isNotEmpty;

  void _applyPromoCode() {
    final raw = _promoCtrl.text;
    if (isValidBookingFreePromoCode(raw)) {
      setState(() {
        _isPromoApplied = true;
        _promoError = null;
        _statusMessage = null;
        _isError = false;
      });
    } else {
      setState(() {
        _isPromoApplied = false;
        _promoError = promoValidationErrorMessage(raw);
      });
    }
  }

  void _removePromoCode() {
    setState(() {
      _isPromoApplied = false;
      _promoCtrl.clear();
      _promoError = null;
    });
  }

  Future<void> _confirmFreeBookingWithPromo() async {
    if (_isProcessing) return;
    setState(() {
      _isProcessing = true;
      _statusMessage = 'Promo $kFreePromoCode applied! Generating your free token...';
      _isError = false;
    });
    final promoRef = 'PROMO-$kFreePromoCode-${DateTime.now().millisecondsSinceEpoch}';
    await _completeBookingAfterVerifiedPayment(
      paymentReference: promoRef,
      amountOverride: 0.0,
      isPromo: true,
    );
  }

  Future<void> _payWithRazorpay() async {
    if (_isProcessing) return;

    // If user typed a promo code but tapped Pay without tapping Apply,
    // validate and honor/block it before opening Checkout.
    if (!_isPromoApplied && _promoCtrl.text.isNotEmpty) {
      final raw = _promoCtrl.text;
      if (isValidBookingFreePromoCode(raw)) {
        setState(() {
          _isPromoApplied = true;
          _promoError = null;
          _statusMessage = null;
          _isError = false;
        });
        await _confirmFreeBookingWithPromo();
        return;
      }
      setState(() {
        _promoError = promoValidationErrorMessage(raw);
        _statusMessage = null;
        _isError = false;
      });
      return;
    }

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Opening Checkout...';
      _isError = false;
    });

    final outcome = await RazorpayPaymentService.startCheckout(
      amountInRupees: widget.payableAmount,
      description: 'Token-X Booking: ${widget.serviceName}',
      paymentType: RazorpayPaymentType.bookingToken,
      providerId:
          widget.providerId.isNotEmpty ? widget.providerId : kDevProviderId,
      userId: kDevelopmentAuthBypass
          ? kDevCustomerId
          : AuthService.currentUser?.id,
    );

    if (!mounted) return;
    if (outcome.isPaid) {
      setState(() {
        _statusMessage = 'Payment verified! Generating your token...';
        _isError = false;
      });
      await _completeBookingAfterVerifiedPayment(
        paymentReference: outcome.paymentId,
      );
      return;
    }

    setState(() {
      _isProcessing = false;
      _statusMessage = outcome.message;
      _isError = outcome.status != RazorpayOutcomeStatus.unconfigured;
    });
  }

  Future<void> _completeBookingAfterVerifiedPayment({
    String? paymentReference,
    double? amountOverride,
    bool isPromo = false,
  }) async {
    try {
      final repo = BookingRepository();
      final customerId = kDevelopmentAuthBypass
          ? kDevCustomerId
          : (AuthService.currentUser?.id ?? kDevCustomerId);

      final txnIdNote = (paymentReference != null && paymentReference.isNotEmpty)
          ? (isPromo
              ? ' | Promo Code: $kFreePromoCode | Txn: $paymentReference'
              : ' | Razorpay Txn: $paymentReference')
          : (isPromo ? ' | Promo Code: $kFreePromoCode' : '');
      final slotNote =
          (widget.bookingTime != null && widget.bookingTime!.trim().isNotEmpty)
              ? ' | Slot: ${widget.bookingTime!.trim()}'
              : '';
      final extraNote = '$slotNote$txnIdNote';

      final booking = await repo.createBooking(
        providerId:
            widget.providerId.isNotEmpty ? widget.providerId : kDevProviderId,
        customerId: customerId,
        service: widget.serviceName,
        amountPaid: amountOverride ?? widget.payableAmount,
        queueDate: widget.queueDate,
        bookingAddress: (widget.bookingAddress != null &&
                widget.bookingAddress!.trim().isNotEmpty)
            ? '${widget.bookingAddress!.trim()}$extraNote'
            : (activeBookingAddress.trim().isNotEmpty
                ? '${activeBookingAddress.trim()}$extraNote'
                : (extraNote.isNotEmpty ? extraNote.substring(3) : null)),
      );

      final bookingId = booking['id'] as String? ?? '';
      final tokenNumber = booking['token_number'] as int? ?? 0;
      final tokenDisplay = booking['token_display'] as String? ?? '';
      final providerId =
          booking['provider_id'] as String? ?? widget.providerId;

      await Future.delayed(const Duration(milliseconds: 500));

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => LiveQueueTrackingScreen(
            bookingId: bookingId,
            tokenNumber: tokenNumber,
            tokenDisplay: tokenDisplay,
            providerId: providerId,
            providerName: widget.providerName,
            serviceName: widget.serviceName,
          ),
        ),
      );
    } catch (e, st) {
      CrashShieldService.instance.recordError(
        isPromo ? 'booking_after_promo' : 'booking_after_payment',
        e,
        st,
      );
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _statusMessage = e is StateError
            ? e.message.toString()
            : (isPromo
                ? 'Could not confirm your free token right now. Please try again.'
                : 'Payment received, but your token could not be confirmed right now. Please check Bookings or contact support.');
        _isError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: _isProcessing ? null : () => Navigator.pop(context),
        ),
        title: Text(
          'Payment',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Amount card ───────────────────────────────────────────────
            Container(
              width: double.infinity,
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
                  Text(
                    widget.serviceName,
                    style: GoogleFonts.poppins(
                        fontSize: 13, color: Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  if (_isPromoApplied) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '₹${widget.payableAmount.toStringAsFixed(2)}',
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            color: Colors.white60,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '₹0.00 (FREE)',
                          style: GoogleFonts.poppins(
                            fontSize: 30,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF6EE7B7),
                          ),
                        ),
                      ],
                    ),
                  ] else
                    Text(
                      '₹${widget.payableAmount.toStringAsFixed(2)}',
                      style: GoogleFonts.poppins(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  const SizedBox(height: 14),
                  const Divider(color: Colors.white24),
                  const SizedBox(height: 10),
                  _splitRow(
                    _isPromoApplied
                        ? '₹0.00 → Promo $kFreePromoCode applied'
                        : '₹${_effectivePayableAmount.toStringAsFixed(2)} → Token-X',
                    _isPromoApplied
                        ? 'Token booking fee waived — no payment required'
                        : 'Pay online via UPI, Cards, or Netbanking to reserve your token',
                    _isPromoApplied
                        ? Icons.card_giftcard
                        : Icons.confirmation_number_outlined,
                    _isPromoApplied
                        ? const Color(0xFF6EE7B7)
                        : const Color(0xFFFFC107),
                  ),
                  const SizedBox(height: 8),
                  _splitRow(
                    widget.baseFee > 0
                        ? '₹${widget.baseFee.toStringAsFixed(0)} → Pay at Visit'
                        : 'Service fee → Pay directly at visit',
                    'Settle provider service fee directly at visit or completion',
                    Icons.storefront_outlined,
                    const Color(0xFF4CAF50),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // ── Promo Code card ───────────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _isPromoApplied
                      ? const Color(0xFF10B981)
                      : const Color(0xFFE5E7EB),
                  width: _isPromoApplied ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.discount_outlined,
                        size: 17,
                        color: Color(0xFF001F5C),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Have a Promo Code?',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1F2937),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_isPromoApplied)
                    Container(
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
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Promo $kFreePromoCode applied! Token fee waived (₹0.00).',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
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
                              size: 18,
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
                            height: 42,
                            child: TextField(
                              controller: _promoCtrl,
                              enabled: !_isProcessing,
                              keyboardType: TextInputType.text,
                              autocorrect: false,
                              textCapitalization: TextCapitalization.characters,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Enter promo code (CAPS, no spaces)',
                                hintStyle: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.normal,
                                  color: Colors.grey[500],
                                  letterSpacing: 0,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                    color: Color(0xFFD1D5DB),
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  borderSide: const BorderSide(
                                    color: Color(0xFF001F5C),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 42,
                          child: ElevatedButton(
                            onPressed: _isProcessing ? null : _applyPromoCode,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF001F5C),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              elevation: 0,
                            ),
                            child: Text(
                              'Apply',
                              style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_promoError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _promoError!,
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: const Color(0xFFDC2626),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),

            // ── Checkout Card (Checkout or Free Promo) ───────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _isPromoApplied
                      ? const Color(0xFF059669)
                      : (_hasRazorpayEnabled
                          ? const Color(0xFF0052CC)
                          : const Color(0xFFE4E2E1)),
                  width: (_isPromoApplied || _hasRazorpayEnabled) ? 1.5 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (_isPromoApplied) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.card_giftcard,
                            color: Color(0xFF059669),
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isPromoApplied
                                  ? 'Free Token Checkout'
                                  : 'Checkout',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF1B1C1C),
                              ),
                            ),
                            Text(
                              _isPromoApplied
                                  ? 'No online payment required with promo $kFreePromoCode'
                                  : 'UPI, GPay, PhonePe, Cards, Wallets & Netbanking',
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                color: const Color(0xFF737685),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _isProcessing
                          ? null
                          : (_isPromoApplied
                              ? _confirmFreeBookingWithPromo
                              : _payWithRazorpay),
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
                                  ? Icons.check_circle_outline
                                  : Icons.lock_outline,
                              size: 18,
                              color: Colors.white,
                            ),
                      label: Text(
                        _isPromoApplied
                            ? 'Confirm Free Token (₹0)'
                            : 'Pay ₹${widget.payableAmount.toStringAsFixed(0)}',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isPromoApplied
                            ? const Color(0xFF059669)
                            : (_hasRazorpayEnabled
                                ? const Color(0xFF0052CC)
                                : const Color(0xFF475569)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ── Status / Processing banner ────────────────────────────────
            if (_statusMessage != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _isError
                      ? const Color(0xFFFFEBEE)
                      : const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isError
                        ? const Color(0xFFFFCDD2)
                        : const Color(0xFFA5D6A7),
                  ),
                ),
                child: Row(
                  children: [
                    if (_isProcessing)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        _isError
                            ? Icons.error_outline
                            : Icons.check_circle_outline,
                        color: _isError
                            ? const Color(0xFFC62828)
                            : const Color(0xFF2E7D32),
                        size: 20,
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: _isError
                              ? const Color(0xFFC62828)
                              : const Color(0xFF2E7D32),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // ── Verified payment security footer ──────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.verified_user_outlined,
                    size: 15, color: Color(0xFF059669)),
                const SizedBox(width: 6),
                Text(
                  'Secured Checkout',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF737685),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _splitRow(
      String title, String subtitle, IconData icon, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 14),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              Text(subtitle,
                  style: GoogleFonts.poppins(
                      fontSize: 11, color: Colors.white60)),
            ],
          ),
        ),
      ],
    );
  }
}
