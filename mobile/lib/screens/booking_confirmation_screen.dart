import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../globals.dart' as g;
import '../widgets/address_picker_sheet.dart';
import 'payment_screen.dart';

class BookingConfirmationScreen extends StatefulWidget {
  final double serviceFee;
  final String serviceName;
  final List<Map<String, dynamic>> selectedServices;
  final String providerId;
  final String? providerName;
  final String? category;
  final String? bookingDate;
  final DateTime? queueDate;
  final String? bookingTime;
  final bool isProviderOpen;

  const BookingConfirmationScreen({
    super.key,
    this.serviceFee = 500.0,
    this.serviceName = 'Comprehensive Consultation',
    this.selectedServices = const [],
    this.providerId = '',
    this.providerName,
    this.category,
    this.bookingDate,
    this.queueDate,
    this.bookingTime,
    this.isProviderOpen = true,
  });

  @override
  State<BookingConfirmationScreen> createState() => _BookingConfirmationScreenState();
}

class _BookingConfirmationScreenState extends State<BookingConfirmationScreen> {
  // Only UPI is supported for MVP
  final String _selectedPaymentMethod = 'upi';
  late String _selectedVisitAddress;

  @override
  void initState() {
    super.initState();
    if (g.activeBookingAddress.trim().isNotEmpty) {
      _selectedVisitAddress = g.activeBookingAddress.trim();
    } else if (g.isCustomSearchAddress && g.activeSearchAddress.trim().isNotEmpty) {
      _selectedVisitAddress = g.activeSearchAddress.trim();
    } else if (g.userSavedAddresses.isNotEmpty) {
      _selectedVisitAddress = g.userSavedAddresses.first['address'] ?? '';
    } else {
      _selectedVisitAddress = '';
    }
  }

  IconData _getCategoryIcon(String cat) {
    final lower = cat.toLowerCase();
    if (lower.contains('electric')) return Icons.bolt;
    if (lower.contains('plumb')) return Icons.plumbing;
    if (lower.contains('carpenter')) return Icons.handyman;
    if (lower.contains('clean')) return Icons.cleaning_services;
    if (lower.contains('doctor') || lower.contains('clinic') || lower.contains('health')) {
      return Icons.medical_services_outlined;
    }
    if (lower.contains('salon') || lower.contains('barber')) return Icons.content_cut;
    if (lower.contains('food') || lower.contains('restaurant')) return Icons.restaurant;
    return Icons.business_center_outlined;
  }

  // ── Fee model ───────────────────────────────────────────────────────────────
  // Customer pays ONLY ₹20 token fee to TokenX upfront to reserve a queue token.
  // Provider's service fee is paid directly to the provider via their QR / UPI
  // once the customer visits the provider or the service is completed.
  double get _baseFee => widget.serviceFee;          // Paid directly to Provider later
  double get _tokenFee => g.kCustomerTokenFee;       // ₹20.00 → TokenX
  double get _totalPayableNow => _tokenFee;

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
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Confirm Booking',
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
            // Provider Info Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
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
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: const Color(0xFFE3F2FD),
                        child: Icon(
                          _getCategoryIcon(widget.category ?? widget.serviceName),
                          color: const Color(0xFF0052CC),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.providerName ?? widget.serviceName,
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF1B1C1C),
                              ),
                            ),
                            Text(
                              '${widget.category ?? widget.serviceName} • Verified Provider',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: const Color(0xFF737685),
                              ),
                            ),
                            if (widget.serviceName.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE3F2FD),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  widget.selectedServices.length > 1
                                      ? '${widget.selectedServices.length} Services (1 Single Token): ${widget.serviceName}'
                                      : 'Service: ${widget.serviceName}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0052CC),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (widget.bookingDate != null || widget.bookingTime != null) ...[
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: Color(0xFFE4E2E1)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (widget.bookingDate != null) ...[
                          const Icon(Icons.calendar_today_outlined, size: 16, color: Color(0xFF0052CC)),
                          const SizedBox(width: 6),
                          Text(
                            widget.bookingDate!,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF1B1C1C),
                            ),
                          ),
                          const SizedBox(width: 16),
                        ],
                        if (widget.bookingTime != null) ...[
                          const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF0052CC)),
                          const SizedBox(width: 6),
                          Text(
                            widget.bookingTime!,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF1B1C1C),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (!widget.isProviderOpen) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3E0),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFFCC80)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, size: 16, color: Color(0xFFE65100)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Advance Booking: Provider is currently closed. Token reservation will be queued for when service resumes.',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFFB7410E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Itemized Transaction & Price Breakdown Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Token Fee Breakdown',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildFeeRow(
                    widget.selectedServices.length > 1
                        ? 'Single Token Fee (${widget.selectedServices.length} Services • Pay Now)'
                        : 'TokenX Token Fee (Pay Now)',
                    '₹${_tokenFee.toStringAsFixed(2)}',
                    isHighlight: true,
                  ),
                  const SizedBox(height: 8),
                  if (widget.selectedServices.length > 1) ...[
                    for (final svc in widget.selectedServices) ...[
                      _buildFeeRow(
                        '${svc['name'] ?? 'Service'} (${svc['duration'] ?? 30} mins • At visit)',
                        ((svc['fee'] as num?)?.toDouble() ?? 0.0) > 0
                            ? '₹${(svc['fee'] as num).toStringAsFixed(0)}'
                            : 'As per service',
                      ),
                      const SizedBox(height: 6),
                    ],
                    _buildFeeRow(
                      'Combined Provider Fee (Pay at visit)',
                      _baseFee > 0 ? '₹${_baseFee.toStringAsFixed(0)}' : 'As per service',
                    ),
                  ] else
                    _buildFeeRow(
                      widget.serviceName.isNotEmpty
                          ? '${widget.serviceName} (Pay at visit)'
                          : 'Provider Fee (Pay directly at visit)',
                      _baseFee > 0 ? '₹${_baseFee.toStringAsFixed(0)}' : 'As per service',
                    ),
                  const Divider(height: 24, color: Color(0xFFE4E2E1)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Total Payable Now',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF003D9B),
                              ),
                            ),
                            Text(
                              'Pay provider directly via their QR / UPI on visit or completion',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: const Color(0xFF737685),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '₹${_totalPayableNow.toStringAsFixed(2)}',
                        style: GoogleFonts.poppins(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0052CC),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Visit / Service Address Card (optional / searchable for another person)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(Icons.location_on_outlined,
                        color: Color(0xFF0052CC), size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Service / Booking Address',
                          style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1B1C1C),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _selectedVisitAddress.isNotEmpty
                              ? _selectedVisitAddress
                              : 'Using default / clinic visit (tap Change to search an address)',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: const Color(0xFF737685),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      final picked = await showAddressPickerSheet(
                        context,
                        title: 'Select Service Address',
                      );
                      if (picked != null && mounted) {
                        setState(() {
                          _selectedVisitAddress = picked.displayName;
                          g.activeBookingAddress = picked.displayName;
                        });
                      }
                    },
                    child: Text(
                      _selectedVisitAddress.isEmpty ? 'Add' : 'Change',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0052CC),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Payment Methods — UPI only for MVP
            Text(
              'Payment Method',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF0052CC), width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3F2FD),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.qr_code_scanner, color: Color(0xFF0052CC), size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('UPI Payment',
                            style: GoogleFonts.poppins(
                                fontSize: 15, fontWeight: FontWeight.bold, color: const Color(0xFF1B1C1C))),
                        Text('GPay · PhonePe · Paytm · Any UPI App',
                            style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685))),
                      ],
                    ),
                  ),
                  const Icon(Icons.check_circle, color: Color(0xFF0052CC), size: 22),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Confirm Button Actions
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFC3C6D6)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(
                        'Go Back',
                        style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFF737685)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => PaymentScreen(
                              baseFee: _baseFee,
                              payableAmount: _totalPayableNow,
                              providerId: widget.providerId,
                              providerName: widget.providerName ?? '',
                              serviceName: widget.serviceName,
                              paymentMethod: _selectedPaymentMethod,
                              bookingAddress: _selectedVisitAddress,
                              queueDate: widget.queueDate,
                              bookingTime: widget.bookingTime,
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0052CC),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(
                        'Pay ₹${_totalPayableNow.toStringAsFixed(2)}',
                        style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeeRow(String label, String value, {bool isHighlight = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: isHighlight ? FontWeight.w600 : FontWeight.w400,
              color: isHighlight ? const Color(0xFF0052CC) : const Color(0xFF434654),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: isHighlight ? FontWeight.bold : FontWeight.w600,
            color: isHighlight ? const Color(0xFF0052CC) : const Color(0xFF1B1C1C),
          ),
        ),
      ],
    );
  }
}
