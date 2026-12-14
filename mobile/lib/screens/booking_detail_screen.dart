import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'chat_interface_screen.dart';
import 'browse_categories_screen.dart';
import 'live_queue_tracking_screen.dart';
import '../services/insforge_repository.dart';
import '../services/notification_service.dart';

class BookingDetailScreen extends StatefulWidget {
  final Map<String, dynamic>? booking;
  final String initialStatus; // 'upcoming', 'scheduled', 'postponed', 'expired', 'completed'

  const BookingDetailScreen({
    super.key,
    this.booking,
    this.initialStatus = 'upcoming',
  });

  @override
  State<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

class _BookingDetailScreenState extends State<BookingDetailScreen> {
  late Map<String, dynamic> _bookingData;
  late DateTime _appointmentDate;
  late String _appointmentTime;
  late String _currentStatus;

  @override
  void initState() {
    super.initState();
    _bookingData = widget.booking != null ? Map<String, dynamic>.from(widget.booking!) : {};
    _currentStatus = _bookingData['status']?.toString() ?? widget.initialStatus;

    final qDateStr = _bookingData['queue_date']?.toString();
    if (qDateStr != null && qDateStr.isNotEmpty) {
      try {
        _appointmentDate = DateTime.parse(qDateStr);
      } catch (_) {
        _appointmentDate = DateTime.now();
      }
    } else {
      if (_currentStatus == 'expired') {
        _appointmentDate = DateTime.now().subtract(const Duration(days: 35));
      } else if (_currentStatus == 'postponed') {
        _appointmentDate = DateTime.now().add(const Duration(days: 28));
      } else {
        _appointmentDate = DateTime.now();
      }
    }

    _appointmentTime = _bookingData['scheduled_time']?.toString() ?? '10:30 AM';

    // Auto-expire check: If appointment date has passed or booking is expired
    if (isBookingExpired(_bookingData) || widget.initialStatus == 'expired' || _currentStatus == 'expired') {
      _currentStatus = 'expired';
      _bookingData['status'] = 'expired';
    }
  }

  String get _bookingId => _bookingData['id']?.toString() ?? 'BK-2024-12345';

  String get _tokenDisplay {
    if (_bookingData['token_display'] != null &&
        _bookingData['token_display'].toString().isNotEmpty) {
      return _bookingData['token_display'].toString();
    }
    final num = _bookingData['token_number'];
    if (num != null) {
      return 'TK-${num.toString().padLeft(3, '0')}';
    }
    return 'MS-001';
  }

  int get _tokenNumber => (_bookingData['token_number'] as num?)?.toInt() ?? 1;

  Map<String, dynamic>? get _provider =>
      _bookingData['providers'] as Map<String, dynamic>?;

  String get _providerName =>
      _provider?['business_name']?.toString() ??
      _bookingData['provider_name']?.toString() ??
      'Service Provider';

  String get _providerCategory =>
      _provider?['category']?.toString() ??
      _bookingData['category']?.toString() ??
      'Professional Service';

  String get _providerPhone =>
      _provider?['phone']?.toString() ?? '+91 98765 43210';

  String get _providerAddress =>
      _provider?['address']?.toString() ?? 'Main Market, City Center';

  String get _providerId =>
      _bookingData['provider_id']?.toString() ??
      _provider?['id']?.toString() ??
      '';

  String get _serviceName =>
      _bookingData['service']?.toString() ?? 'General Appointment';

  double get _feePaid {
    final f = _bookingData['fee_paid'] ?? _bookingData['amount_paid'] ?? 0;
    if (f is num) return f.toDouble();
    return double.tryParse(f.toString()) ?? 0.0;
  }

  bool get _isActive =>
      _currentStatus == 'upcoming' ||
      _currentStatus == 'confirmed' ||
      _currentStatus == 'serving' ||
      _currentStatus == 'in_progress' ||
      _currentStatus == 'scheduled';

  Future<void> _postponeToDate(DateTime newDate) async {
    setState(() {
      _appointmentDate = newDate;
      _currentStatus = 'postponed';
      _bookingData['status'] = 'postponed';
      _bookingData['queue_date'] = newDate.toIso8601String().substring(0, 10);
    });

    final id = _bookingData['id']?.toString();
    if (id != null && id.isNotEmpty) {
      try {
        await BookingRepository().updateStatus(
          id,
          'postponed',
          sendNotification: false,
        );
      } catch (_) {}
    }

    final custId = _bookingData['customer_id']?.toString() ?? '';
    final provId = _providerId;
    final formattedDate = '${newDate.day.toString().padLeft(2, '0')}/${newDate.month.toString().padLeft(2, '0')}/${newDate.year}';
    NotificationService().notifyBookingPostponed(
      customerId: custId,
      providerId: provId,
      tokenDisplay: _tokenDisplay,
      providerName: _providerName,
      customerName: 'Customer',
      newDate: formattedDate,
    );
  }

  void _showPostponeModal() {
    if (_currentStatus == 'completed') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Completed appointments cannot be postponed or rescheduled.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }

    if (_currentStatus == 'expired') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Expired appointments cannot be postponed. Please book a new token.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Postpone Appointment',
                    style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Appointments cannot be cancelled. If not used within 30 days of auto-postponement, it will expire permanently.',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: const Color(0xFF737685),
                ),
              ),
              const SizedBox(height: 24),

              // Option 1: Auto-postpone for 1 Month (+30 Days)
              ElevatedButton(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final messenger = ScaffoldMessenger.of(context);
                  final newDate = DateTime.now().add(const Duration(days: 30));
                  await _postponeToDate(newDate);
                  navigator.pop();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        'Appointment postponed for 30 days until ${_appointmentDate.day}/${_appointmentDate.month}/${_appointmentDate.year}. Must be used before expiry.',
                      ),
                      backgroundColor: const Color(0xFF003D9B),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: const Color(0xFF0052CC),
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.update, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Auto-Postpone for 30 Days (1 Month)',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Option 2: Choose Custom Date within 30 Days
              OutlinedButton(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final messenger = ScaffoldMessenger.of(context);
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now().add(const Duration(days: 3)),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 30)),
                  );
                  if (picked != null) {
                    await _postponeToDate(picked);
                    navigator.pop();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          'Appointment postponed to ${picked.day}/${picked.month}/${picked.year}.',
                        ),
                        backgroundColor: const Color(0xFF003D9B),
                      ),
                    );
                  }
                },
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  minimumSize: const Size(double.infinity, 48),
                  side: const BorderSide(color: Color(0xFF003D9B)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.calendar_month, color: Color(0xFF003D9B), size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Select Date (Within 30 Days)',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF003D9B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  void _showCancellationPolicyInfo() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.info_outline, color: Color(0xFF003D9B)),
              const SizedBox(width: 8),
              Text(
                'Policy Details',
                style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Text(
            '1. Cancellation: Appointments CANNOT be cancelled by customer.\n\n2. Auto-Postpone: If unattended, appointment auto-postpones for 1 month (30 days) with the same provider.\n\n3. Expiry: If not redeemed within 30 days of auto-postponement, the appointment EXPIRES automatically.',
            style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF434654), height: 1.4),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF003D9B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                'Understood',
                style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isExpired = _currentStatus == 'expired';
    final bool isPostponed = _currentStatus == 'postponed';
    final bool isCompleted = _currentStatus == 'completed';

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
          'Booking Details',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top Distinct Token Hero Card ──
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  colors: [Color(0xFF003D9B), Color(0xFF001F5C)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF003D9B).withValues(alpha: 0.3),
                    blurRadius: 16,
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
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: isExpired
                                    ? const Color(0xFFF87171)
                                    : isPostponed
                                        ? const Color(0xFFFCD34D)
                                        : const Color(0xFF4ADE80),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isExpired
                                  ? 'EXPIRED'
                                  : isPostponed
                                      ? 'POSTPONED'
                                      : isCompleted
                                          ? 'COMPLETED'
                                          : 'CONFIRMED',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'ID: ${_bookingId.length > 8 ? _bookingId.substring(0, 8).toUpperCase() : _bookingId}',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'TOKEN NUMBER',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.8),
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _tokenDisplay,
                    style: GoogleFonts.poppins(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(color: Colors.white24, height: 1),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _providerName,
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            _providerCategory,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _serviceName,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Primary Action: Track Live Queue (if active) ──
            if (_isActive) ...[
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LiveQueueTrackingScreen(
                          bookingId: _bookingId,
                          tokenNumber: _tokenNumber,
                          tokenDisplay: _tokenDisplay,
                          providerId: _providerId,
                          providerName: _providerName,
                          serviceName: _serviceName,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.radar, color: Colors.white, size: 22),
                  label: Text(
                    'Track Live Queue Position',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Policy Alert Banner
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isExpired ? const Color(0xFFFFDAD6) : const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isExpired ? const Color(0xFFBA1A1A) : const Color(0xFFF59E0B),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isExpired ? Icons.event_busy : Icons.lock_clock,
                    color: isExpired ? const Color(0xFFBA1A1A) : const Color(0xFFD97706),
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isExpired
                          ? 'Expired Notice: Scheduled appointment date & time has passed without check-in. This token has expired.'
                          : 'Policy: Appointments cannot be cancelled. Auto-postpones for 30 days. If unused after 30 days, it expires.',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isExpired ? const Color(0xFF93000A) : const Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Provider Info Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE4E2E1)),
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
                  Text(
                    'Provider Details',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF003D9B).withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            _providerName.isNotEmpty ? _providerName[0].toUpperCase() : 'P',
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF003D9B),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _providerName,
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF1B1C1C),
                              ),
                            ),
                            Text(
                              _providerAddress,
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: const Color(0xFF737685),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_providerPhone.isNotEmpty) ...[
                    const Divider(height: 20, color: Color(0xFFE4E2E1)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.phone, size: 16, color: Color(0xFF0052CC)),
                            const SizedBox(width: 8),
                            Text(
                              _providerPhone,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                color: const Color(0xFF1B1C1C),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        OutlinedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    ChatInterfaceScreen(providerName: _providerName),
                              ),
                            );
                          },
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF0052CC)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          ),
                          child: Text(
                            'Chat',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF0052CC),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Appointment Date, Time & Fee Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE4E2E1)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.calendar_today,
                          color: isExpired ? const Color(0xFFBA1A1A) : const Color(0xFF0052CC),
                          size: 20),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Appointment Date',
                            style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685)),
                          ),
                          Text(
                            '${_appointmentDate.day.toString().padLeft(2, '0')}/${_appointmentDate.month.toString().padLeft(2, '0')}/${_appointmentDate.year}',
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isExpired ? const Color(0xFFBA1A1A) : const Color(0xFF1B1C1C),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Divider(height: 24, color: Color(0xFFE4E2E1)),
                  Row(
                    children: [
                      Icon(Icons.schedule,
                          color: isExpired ? const Color(0xFFBA1A1A) : const Color(0xFF0052CC),
                          size: 20),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Time Slot',
                            style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685)),
                          ),
                          Text(
                            _appointmentTime,
                            style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF1B1C1C)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Divider(height: 24, color: Color(0xFFE4E2E1)),
                  Row(
                    children: [
                      const Icon(Icons.currency_rupee, color: Color(0xFF059669), size: 20),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Amount Paid',
                            style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685)),
                          ),
                          Text(
                            '₹${_feePaid.toStringAsFixed(2)} (Paid via UPI)',
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF059669),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Status Timeline Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Status Timeline',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1B1C1C),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isExpired
                              ? const Color(0xFFFFDAD6)
                              : (isPostponed
                                  ? const Color(0xFFFEF3C7)
                                  : isCompleted
                                      ? const Color(0xFFD1FAE5)
                                      : const Color(0xFFD3E4FF)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          isExpired
                              ? 'Expired'
                              : (isPostponed
                                  ? 'Postponed'
                                  : isCompleted
                                      ? 'Completed'
                                      : 'Confirmed'),
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isExpired
                                ? const Color(0xFF93000A)
                                : (isPostponed
                                    ? const Color(0xFF92400E)
                                    : isCompleted
                                        ? const Color(0xFF059669)
                                        : const Color(0xFF001C38)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildTimelineStep(title: 'Booked', status: _StepStatus.completed),
                      _buildTimelineStep(title: 'Confirmed', status: _StepStatus.completed),
                      _buildTimelineStep(
                        title: isExpired ? 'Expired' : (isPostponed ? 'Postponed' : 'Scheduled'),
                        status: isExpired ? _StepStatus.expired : _StepStatus.active,
                      ),
                      _buildTimelineStep(
                        title: 'Completed',
                        status: isCompleted ? _StepStatus.completed : _StepStatus.pending,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Actions Bottom Row
            if (isCompleted) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF6EE7B7)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.circle, color: Color(0xFF059669), size: 14),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Appointment completed & payment settled. Cannot be postponed.',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF065F46),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const BrowseCategoriesScreen()),
                          );
                        },
                        icon: const Icon(Icons.add, color: Colors.white, size: 18),
                        label: Text(
                          'Book New Token',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF003D9B),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: _showCancellationPolicyInfo,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFC3C6D6)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Policy Info',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF737685),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (!isExpired) ...[
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _showPostponeModal,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF003D9B),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Postpone / Reschedule',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: _showCancellationPolicyInfo,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFC3C6D6)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Policy Info',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF737685),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ] else ...[
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const BrowseCategoriesScreen()),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF003D9B),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Token Expired - Book New Token',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineStep({required String title, required _StepStatus status}) {
    Color bgColor;
    Widget innerWidget;

    switch (status) {
      case _StepStatus.completed:
        bgColor = const Color(0xFF003D9B);
        innerWidget = const Icon(Icons.check, size: 16, color: Colors.white);
        break;
      case _StepStatus.active:
        bgColor = Colors.white;
        innerWidget = Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: Color(0xFF003D9B),
            shape: BoxShape.circle,
          ),
        );
        break;
      case _StepStatus.expired:
        bgColor = const Color(0xFFBA1A1A);
        innerWidget = const Icon(Icons.close, size: 16, color: Colors.white);
        break;
      case _StepStatus.pending:
        bgColor = const Color(0xFFE4E2E1);
        innerWidget = Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
        );
        break;
    }

    return Column(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
            border: status == _StepStatus.active ? Border.all(color: const Color(0xFF003D9B), width: 2) : null,
          ),
          alignment: Alignment.center,
          child: innerWidget,
        ),
        const SizedBox(height: 4),
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: status == _StepStatus.active ? FontWeight.w600 : FontWeight.w400,
            color: status == _StepStatus.expired
                ? const Color(0xFFBA1A1A)
                : (status == _StepStatus.pending ? const Color(0xFF737685) : const Color(0xFF003D9B)),
          ),
        ),
      ],
    );
  }
}

enum _StepStatus { completed, active, pending, expired }
