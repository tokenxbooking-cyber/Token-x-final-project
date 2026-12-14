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
  bool _isProcessing = false;
  String? _statusMessage;
  bool _isError = false;

  bool get _hasRazorpayEnabled =>
      RazorpayPaymentService.isConfigured ||
      EnvConfig.razorpayFunctionsBaseUrl.trim().isNotEmpty;

  Future<void> _payWithRazorpay() async {
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Opening Token-X Razorpay Checkout...';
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
  }) async {
    try {
      final repo = BookingRepository();
      final customerId = kDevelopmentAuthBypass
          ? kDevCustomerId
          : (AuthService.currentUser?.id ?? kDevCustomerId);

      final txnIdNote = (paymentReference != null && paymentReference.isNotEmpty)
          ? ' | Razorpay Txn: $paymentReference'
          : '';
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
        amountPaid: widget.payableAmount,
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
      CrashShieldService.instance.recordError('booking_after_payment', e, st);
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _statusMessage =
            'Payment received, but your token could not be confirmed right now. Please check Bookings or contact support.';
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
                    '₹${widget.payableAmount.toStringAsFixed(2)} → Token-X',
                    'Pay online via Razorpay (UPI, Cards, Netbanking) to reserve your token',
                    Icons.confirmation_number_outlined,
                    const Color(0xFFFFC107),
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
            const SizedBox(height: 24),

            // ── Razorpay Gateway Checkout Card (Token-X) ─────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _hasRazorpayEnabled
                      ? const Color(0xFF0052CC)
                      : const Color(0xFFE4E2E1),
                  width: _hasRazorpayEnabled ? 1.5 : 1,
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
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.shield_outlined,
                          color: Color(0xFF0052CC),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Razorpay Checkout · Token-X',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF1B1C1C),
                              ),
                            ),
                            Text(
                              'UPI, GPay, PhonePe, Cards, Wallets & Netbanking',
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
                      onPressed: _isProcessing ? null : _payWithRazorpay,
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.lock_outline,
                              size: 18,
                              color: Colors.white,
                            ),
                      label: Text(
                        'Pay ₹${widget.payableAmount.toStringAsFixed(0)} via Razorpay (Token-X)',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _hasRazorpayEnabled
                            ? const Color(0xFF0052CC)
                            : const Color(0xFF475569),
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
                  'Secured by Razorpay Checkout · Token-X',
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
