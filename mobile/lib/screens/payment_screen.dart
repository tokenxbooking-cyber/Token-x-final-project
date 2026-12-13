import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_upi_india/flutter_upi_india.dart';

import 'live_queue_tracking_screen.dart';
import '../globals.dart';
import '../services/insforge_repository.dart';
import '../services/auth_service.dart';
import '../services/crash_shield_service.dart';
import '../services/env_config.dart';
import '../services/razorpay_payment_service.dart';
import '../services/upi_payment_helper.dart';

// ─────────────────────────────────────────────────────────────────────────────
// TOKEN-X VERIFIED UPI INTENT PAYMENT FLOW
//
// 1. Queries and detects all installed UPI apps on the phone (GPay, PhonePe, Paytm, BHIM, etc.).
// 2. Displays their real native app icons and names.
// 3. Launches UPI intent directly to the chosen app for ₹20 TokenX fee.
// 4. Automatically verifies the returned transaction status (success / submitted).
// 5. Issues token automatically upon verified payment without any manual "I've paid" button.
// ─────────────────────────────────────────────────────────────────────────────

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
    this.paymentMethod = 'upi',
    this.bookingAddress,
    this.queueDate,
    this.bookingTime,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  bool _isLoadingApps = true;
  bool _isProcessing = false;
  List<ApplicationMeta> _installedApps = [];
  String? _statusMessage;
  bool _isError = false;

  bool get _hasRazorpayEnabled =>
      RazorpayPaymentService.isConfigured ||
      EnvConfig.razorpayFunctionsBaseUrl.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadInstalledUpiApps();
  }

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
      providerId: widget.providerId.isNotEmpty ? widget.providerId : kDevProviderId,
      userId: kDevelopmentAuthBypass ? kDevCustomerId : AuthService.currentUser?.id,
    );

    if (!mounted) return;
    if (outcome.isPaid) {
      setState(() {
        _statusMessage = 'Payment verified! Generating your token...';
        _isError = false;
      });
      await _completeBookingAfterVerifiedPayment(
        paymentReference: outcome.paymentId,
        paymentLabel: 'Razorpay',
      );
      return;
    }

    setState(() {
      _isProcessing = false;
      _statusMessage = outcome.message;
      _isError = outcome.status != RazorpayOutcomeStatus.unconfigured;
    });
  }

  Future<void> _loadInstalledUpiApps() async {
    setState(() {
      _isLoadingApps = true;
      _statusMessage = null;
    });

    try {
      final apps = await TokenXUpiService.loadInstalledUpiApps();
      if (!mounted) return;
      setState(() {
        _installedApps = apps;
        _isLoadingApps = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _installedApps = [];
        _isLoadingApps = false;
        _statusMessage = CrashShieldService.instance.reportAndFormat(
          'upi_detect_apps',
          e,
          fallback: 'Could not check installed UPI apps right now. Please tap Re-check below.',
        );
        _isError = true;
      });
    }
  }

  Future<void> _payWithApp(ApplicationMeta appMeta) async {
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Opening ${appMeta.upiApplication.getAppName()}...';
      _isError = false;
    });

    try {
      final txnRef = 'TXN${DateTime.now().millisecondsSinceEpoch}';
      final response = await TokenXUpiService.initiateMerchantTransaction(
        app: appMeta.upiApplication,
        transactionRef: txnRef,
        amount: widget.payableAmount,
        transactionNote: 'TokenX Token: ${widget.serviceName}',
      );

      final status = response.status;

      if (TokenXUpiService.isTransactionSuccessful(status)) {
        // Payment verified by UPI app intent response
        setState(() {
          _statusMessage = 'Payment verified! Generating your token...';
          _isError = false;
        });
        await _completeBookingAfterVerifiedPayment(
          paymentReference: response.txnId,
          paymentLabel: 'UPI',
        );
      } else {
        if (!mounted) return;
        setState(() {
          _isProcessing = false;
          _statusMessage = TokenXUpiService.friendlyPaymentStatusMessage(status);
          _isError = true;
        });
      }
    } catch (e, st) {
      CrashShieldService.instance.recordError('upi_booking_payment', e, st);
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _statusMessage = TokenXUpiService.friendlyPaymentError(
          e,
          fallback: 'Payment failed. Please try again.',
        );
        _isError = true;
      });
    }
  }

  Future<void> _completeBookingAfterVerifiedPayment({
    String? paymentReference,
    String paymentLabel = 'UPI',
  }) async {
    try {
      final repo = BookingRepository();
      final customerId = kDevelopmentAuthBypass
          ? kDevCustomerId
          : (AuthService.currentUser?.id ?? kDevCustomerId);

      final txnIdNote = (paymentReference != null && paymentReference.isNotEmpty)
          ? ' | $paymentLabel Txn: $paymentReference'
          : '';
      final slotNote = (widget.bookingTime != null && widget.bookingTime!.trim().isNotEmpty)
          ? ' | Slot: ${widget.bookingTime!.trim()}'
          : '';
      final extraNote = '$slotNote$txnIdNote';

      final booking = await repo.createBooking(
        providerId: widget.providerId.isNotEmpty ? widget.providerId : kDevProviderId,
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
      final providerId = booking['provider_id'] as String? ?? widget.providerId;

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
          'UPI Payment',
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
                    '₹${widget.payableAmount.toStringAsFixed(2)} → TokenX',
                    'Pay via installed UPI app to reserve queue token',
                    Icons.confirmation_number_outlined,
                    const Color(0xFFFFC107),
                  ),
                  const SizedBox(height: 8),
                  _splitRow(
                    widget.baseFee > 0
                        ? '₹${widget.baseFee.toStringAsFixed(0)} → Pay directly to Provider'
                        : 'Service fee → Pay directly to Provider',
                    'Scan provider QR / UPI at visit or after service completion',
                    Icons.qr_code_2_outlined,
                    const Color(0xFF4CAF50),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ── Razorpay Gateway Checkout Card (Token-X) ─────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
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
                          size: 22,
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
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF1B1C1C),
                              ),
                            ),
                            Text(
                              'Verified UPI, GPay, PhonePe, Cards & Netbanking',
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
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: _isProcessing ? null : _payWithRazorpay,
                      icon: const Icon(Icons.lock_outline, size: 18, color: Colors.white),
                      label: Text(
                        _hasRazorpayEnabled
                            ? 'Pay ₹${widget.payableAmount.toStringAsFixed(0)} via Razorpay (Token-X)'
                            : 'Pay ₹${widget.payableAmount.toStringAsFixed(0)} via Razorpay (Awaiting Key ID)',
                        style: GoogleFonts.poppins(
                          fontSize: 13.5,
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
            const SizedBox(height: 22),

            // ── Section Title ─────────────────────────────────────────────
            Text(
              'Or Select Installed UPI App to Pay',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Token is allocated only after payment is verified by your UPI app',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: const Color(0xFF737685),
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

            // ── Installed UPI Apps List ───────────────────────────────────
            if (_isLoadingApps)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 40),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE4E2E1)),
                ),
                child: Column(
                  children: [
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Detecting installed UPI apps on your phone...',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: const Color(0xFF737685),
                      ),
                    ),
                  ],
                ),
              )
            else if (_installedApps.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE4E2E1)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.account_balance_wallet_outlined,
                        size: 48, color: Color(0xFF737685)),
                    const SizedBox(height: 12),
                    Text(
                      'No UPI Apps Found',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1B1C1C),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Please install Google Pay, PhonePe, Paytm, or BHIM on this phone to proceed with token booking.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        color: const Color(0xFF737685),
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _loadInstalledUpiApps,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Re-check Installed Apps'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0052CC),
                        side: const BorderSide(color: Color(0xFF0052CC)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE4E2E1)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _installedApps.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: Color(0xFFF0EDED)),
                  itemBuilder: (context, index) {
                    final appMeta = _installedApps[index];
                    final appName = appMeta.upiApplication.getAppName();

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      leading: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8F9FA),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE4E2E1)),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: appMeta.iconImage(48),
                        ),
                      ),
                      title: Text(
                        appName,
                        style: GoogleFonts.poppins(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1B1C1C),
                        ),
                      ),
                      subtitle: Text(
                        'Tap to pay ₹${widget.payableAmount.toStringAsFixed(0)} & verify',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: const Color(0xFF737685),
                        ),
                      ),
                      trailing: _isProcessing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 16,
                              color: Color(0xFF0052CC),
                            ),
                      onTap: _isProcessing ? null : () => _payWithApp(appMeta),
                    );
                  },
                ),
              ),

            const SizedBox(height: 24),

            // ── Verified payment security footer ──────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.verified_user_outlined,
                    size: 15, color: Color(0xFF059669)),
                const SizedBox(width: 6),
                Text(
                  'Verified UPI Intent Transaction by TokenX',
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
