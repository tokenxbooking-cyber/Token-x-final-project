import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/provider_model.dart';
import '../../services/insforge_repository.dart';
import '../individual_my_services_screen.dart';
import '../individual_availability_screen.dart';
import '../individual_current_job_screen.dart';
import '../individual_provider_profile_screen.dart';
import '../provider_bookings_screen.dart';
import '../help_support_screen.dart';
import '../security_privacy_screen.dart';

/// Unified Profile & Settings tab for the provider dashboard.
/// Merges all practice management, service controls, financials, and account settings
/// into a single seamless, non-redundant interface.
class DashboardProfileTab extends StatefulWidget {
  final ProviderModel provider;
  final int tokensServedToday;
  final double weekEarnings;
  final bool isQueueOpen;
  final ValueChanged<bool>? onToggleStatus;
  final VoidCallback onGoToEarnings;
  final VoidCallback onGoToSchedule;
  final VoidCallback onShowUpiDialog;
  final VoidCallback onShowLogoutDialog;

  const DashboardProfileTab({
    super.key,
    required this.provider,
    required this.tokensServedToday,
    required this.weekEarnings,
    this.isQueueOpen = true,
    this.onToggleStatus,
    required this.onGoToEarnings,
    required this.onGoToSchedule,
    required this.onShowUpiDialog,
    required this.onShowLogoutDialog,
  });

  @override
  State<DashboardProfileTab> createState() => _DashboardProfileTabState();
}

class _DashboardProfileTabState extends State<DashboardProfileTab> {
  late bool _isAvailable;
  double _locationRadius = 10.0;
  bool _newBookingAlerts = true;
  bool _cancellationNotices = true;
  late String _address;
  late String _phone;
  List<Map<String, dynamic>> _reviews = [];

  @override
  void initState() {
    super.initState();
    _isAvailable = widget.isQueueOpen;
    _address = widget.provider.address;
    _phone = widget.provider.phone;
    _loadReviews();
  }

  Future<void> _loadReviews() async {
    if (widget.provider.id.isEmpty) return;
    try {
      final revs = await ReviewRepository().getReviewsByProvider(widget.provider.id);
      if (mounted) {
        setState(() {
          _reviews = revs;
        });
      }
    } catch (_) {}
  }

  double get _effectiveRating {
    if (_reviews.isNotEmpty) {
      double total = 0.0;
      int count = 0;
      for (final r in _reviews) {
        final val = double.tryParse(r['rating']?.toString() ?? '0') ?? 0.0;
        if (val > 0) {
          total += val;
          count++;
        }
      }
      if (count > 0) {
        final avg = total / count;
        // Rating can NEVER be 0.0; minimum is 1.0, maximum is 5.0
        return double.parse(avg.clamp(1.0, 5.0).toStringAsFixed(1));
      }
    }
    if (widget.provider.rating > 0) {
      return double.parse(widget.provider.rating.clamp(1.0, 5.0).toStringAsFixed(1));
    }
    return 5.0; // Baseline default for provider, NEVER 0.0
  }

  @override
  void didUpdateWidget(DashboardProfileTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isQueueOpen != widget.isQueueOpen) {
      _isAvailable = widget.isQueueOpen;
    }
    if (oldWidget.provider.address != widget.provider.address) {
      _address = widget.provider.address;
    }
    if (oldWidget.provider.phone != widget.provider.phone) {
      _phone = widget.provider.phone;
    }
    if (oldWidget.provider.id != widget.provider.id) {
      _loadReviews();
    }
  }

  void _showAddressDialog() {
    final ctrl = TextEditingController(text: _address);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE4E2E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Business Address',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'This address will be shown to customers when they book tokens or search for services.',
                style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: ctrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Enter complete business address with landmark',
                  prefixIcon: const Padding(
                    padding: EdgeInsets.only(bottom: 36),
                    child: Icon(Icons.location_on_outlined, color: Color(0xFF0052CC)),
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF0052CC), width: 1.8),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () async {
                    final newAddr = ctrl.text.trim();
                    setState(() => _address = newAddr);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Address updated successfully ✅')),
                    );
                    if (widget.provider.id.isNotEmpty) {
                      await ProviderRepository().updateProvider(
                        widget.provider.id,
                        {'address': newAddr},
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF001F5C),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    'Save Address',
                    style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPhoneDialog() {
    final ctrl = TextEditingController(text: _phone);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE4E2E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Contact Number',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Primary business contact used for booking verification and customer support.',
                style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  hintText: '+91 9876543210',
                  prefixIcon: const Icon(Icons.phone_outlined, color: Color(0xFF0052CC)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF0052CC), width: 1.8),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () async {
                    final newPhone = ctrl.text.trim();
                    setState(() => _phone = newPhone);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Contact number updated ✅')),
                    );
                    if (widget.provider.id.isNotEmpty) {
                      await ProviderRepository().updateProvider(
                        widget.provider.id,
                        {'phone': newPhone},
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF001F5C),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    'Save Contact',
                    style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showVerificationStatusSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE4E2E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.verified_user, color: Color(0xFF2E7D32), size: 24),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Verification Documents',
                      style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Status: Verified & Approved ✅',
                      style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF2E7D32), fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            _documentStatusTile('Govt Photo ID (Aadhaar / Voter ID)', 'Verified', true),
            _documentStatusTile('Trade / Professional License', 'Verified', true),
            _documentStatusTile('Business Registration Certificate', 'Verified', true),
            const SizedBox(height: 16),
            Text(
              'Your documents have been verified by TokenX onboarding team. Your profile displays the Verified badge to customers.',
              style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685)),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Close', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _documentStatusTile(String title, String status, bool isVerified) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(
            isVerified ? Icons.check_circle : Icons.pending,
            color: isVerified ? const Color(0xFF2E7D32) : const Color(0xFFD97706),
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isVerified ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              status,
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isVerified ? const Color(0xFF2E7D32) : const Color(0xFFD97706),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showNotificationsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) => Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE4E2E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Notification Preferences',
                style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'Control which alerts you receive in real-time.',
                style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685)),
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('New Booking Alerts', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: Text('Get notified when a customer books a token', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685))),
                value: _newBookingAlerts,
                activeColor: const Color(0xFF0052CC),
                onChanged: (val) {
                  setSheetState(() => _newBookingAlerts = val);
                  setState(() => _newBookingAlerts = val);
                },
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Cancellation Notices', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600)),
                subtitle: Text('Get notified when an appointment is cancelled', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685))),
                value: _cancellationNotices,
                activeColor: const Color(0xFF0052CC),
                onChanged: (val) {
                  setSheetState(() => _cancellationNotices = val);
                  setState(() => _cancellationNotices = val);
                },
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF001F5C),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text('Done', style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasLogo = widget.provider.logoUrl != null && widget.provider.logoUrl!.isNotEmpty;
    final missingRequired = _getMissingRequiredFields(widget.provider);

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            backgroundColor: const Color(0xFF001F5C),
            automaticallyImplyLeading: false,
            actions: [
              IconButton(
                icon: const Icon(Icons.remove_red_eye_outlined, color: Colors.white),
                tooltip: 'View Public Profile',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const IndividualProviderProfileScreen(isPublicView: true),
                  ),
                ),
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
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Business photo with star indicator if missing
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          CircleAvatar(
                            radius: 40,
                            backgroundColor: Colors.white24,
                            backgroundImage: hasLogo
                                ? NetworkImage(widget.provider.logoUrl!)
                                : null,
                            child: hasLogo
                                ? null
                                : Text(
                                    widget.provider.businessName.isNotEmpty
                                        ? widget.provider.businessName[0].toUpperCase()
                                        : 'P',
                                    style: GoogleFonts.poppins(
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                          if (!hasLogo)
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFFD600),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.star, color: Color(0xFF001F5C), size: 11),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.provider.businessName,
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        widget.provider.category,
                        style: GoogleFonts.poppins(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.star, color: Color(0xFFFFD600), size: 14),
                          const SizedBox(width: 4),
                          Text(
                            '${_effectiveRating.toStringAsFixed(1)} rating (${_reviews.length} ${_reviews.length == 1 ? 'review' : 'reviews'})',
                            style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12),
                          ),
                          if (widget.provider.isVerified) ...[
                            const SizedBox(width: 10),
                            const Icon(Icons.verified, color: Color(0xFF60CFFF), size: 14),
                            const SizedBox(width: 4),
                            Text(
                              'Verified',
                              style: GoogleFonts.poppins(
                                color: const Color(0xFF60CFFF),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (missingRequired.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 24),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFD600).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFFFFD600).withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star, color: Color(0xFFFFD600), size: 12),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '${missingRequired.length} required field(s) missing',
                                  style: GoogleFonts.poppins(
                                    color: const Color(0xFFFFD600),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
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
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                if (missingRequired.isNotEmpty) ...[
                  _requiredFieldsLegend(),
                  const SizedBox(height: 16),
                ],

                // ── Quick Stats Row ───────────────────────────────────────────
                Row(
                  children: [
                    Expanded(
                      child: _profileStat(
                        'Tokens Today',
                        '${widget.tokensServedToday}',
                        const Color(0xFF0052CC),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _profileStat(
                        'This Week',
                        '₹${(widget.weekEarnings / 1000).toStringAsFixed(1)}K',
                        const Color(0xFF0052CC),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _profileStat(
                        'Rating',
                        '★ ${_effectiveRating.toStringAsFixed(1)}',
                        const Color(0xFFD97706),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Provider Status Toggle Card (Merged from Settings) ────────
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _isAvailable
                          ? const Color(0xFF059669).withValues(alpha: 0.25)
                          : const Color(0xFFE4E2E1),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: _isAvailable
                              ? const Color(0xFF059669)
                              : const Color(0xFF737685),
                          shape: BoxShape.circle,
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
                                  'Provider Status',
                                  style: GoogleFonts.poppins(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF1B1C1C),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: _isAvailable
                                        ? const Color(0xFFE8F5E9)
                                        : const Color(0xFFF5F5F5),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    _isAvailable ? 'ONLINE' : 'OFFLINE',
                                    style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: _isAvailable
                                          ? const Color(0xFF2E7D32)
                                          : const Color(0xFF757575),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _isAvailable
                                  ? 'You are visible & receiving requests.'
                                  : 'You are currently offline.',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: const Color(0xFF737685),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _isAvailable,
                        activeColor: const Color(0xFF0052CC),
                        onChanged: (val) {
                          setState(() => _isAvailable = val);
                          widget.onToggleStatus?.call(val);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Practice & Service Management (Merged) ───────────────────
                _profileMenuSection('Practice Info', [
                  _profileMenuItem(
                    context,
                    Icons.design_services_outlined,
                    'My Services',
                    'Add, edit, pricing & availability',
                    const Color(0xFF0052CC),
                    () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const IndividualMyServicesScreen(),
                        ),
                      );
                    },
                    isRequired: true,
                  ),
                  _profileMenuItem(
                    context,
                    Icons.schedule_outlined,
                    'Working Hours & Availability',
                    'Status rules & daily schedule',
                    const Color(0xFF0052CC),
                    () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const IndividualAvailabilityScreen(),
                        ),
                      );
                    },
                    isRequired: true,
                  ),
                  _profileMenuItem(
                    context,
                    Icons.engineering_outlined,
                    'Current Active Job',
                    'Active task job timer & controls',
                    const Color(0xFF0052CC),
                    () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const IndividualCurrentJobScreen(),
                        ),
                      );
                    },
                  ),
                  _profileMenuItem(
                    context,
                    Icons.location_on_outlined,
                    'Business Address',
                    _address.isNotEmpty ? _address : 'Tap to set address',
                    const Color(0xFF0052CC),
                    _showAddressDialog,
                    isRequired: true,
                  ),
                  _profileMenuItem(
                    context,
                    Icons.phone_outlined,
                    'Contact Number',
                    _phone.isNotEmpty ? _phone : 'Tap to set phone',
                    const Color(0xFF0052CC),
                    _showPhoneDialog,
                    isRequired: true,
                  ),
                  _profileMenuItem(
                    context,
                    Icons.confirmation_number_outlined,
                    'Booking History',
                    'Past tokens & appointment history',
                    const Color(0xFF7C3AED),
                    () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ProviderBookingsScreen(),
                        ),
                      );
                    },
                  ),
                ]),
                const SizedBox(height: 16),

                // ── Customer Ratings & Reviews Card ───────────────────────────
                _buildCustomerReviewsCard(),
                const SizedBox(height: 16),

                // ── Service Controls & Coverage (Merged from Settings) ────────
                _profileMenuSection('Service Controls', [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: const Icon(Icons.radar_outlined, color: Color(0xFF0052CC), size: 18),
                                ),
                                const SizedBox(width: 14),
                                Text(
                                  'Service Location Radius',
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF1B1C1C),
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE3F2FD),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${_locationRadius.round()} km',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF0052CC),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: const Color(0xFF0052CC),
                            inactiveTrackColor: const Color(0xFFE4E2E1),
                            thumbColor: const Color(0xFF001F5C),
                            overlayColor: const Color(0xFF0052CC).withValues(alpha: 0.15),
                            trackHeight: 4,
                          ),
                          child: Slider(
                            value: _locationRadius,
                            min: 1,
                            max: 30,
                            divisions: 29,
                            onChanged: (val) => setState(() => _locationRadius = val),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFF0EDED)),
                  _profileMenuItem(
                    context,
                    Icons.badge_outlined,
                    'Verification Documents',
                    'Govt ID, License, Certificates',
                    const Color(0xFF0052CC),
                    _showVerificationStatusSheet,
                    trailingWidget: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Verified ✅',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF2E7D32),
                        ),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 16),

                // ── Financials & Payouts ──────────────────────────────────────
                _profileMenuSection('Financials', [
                  _profileMenuItem(
                    context,
                    Icons.qr_code,
                    'UPI ID for Settlement',
                    'Configured for direct payments',
                    const Color(0xFF0052CC),
                    widget.onShowUpiDialog,
                    isRequired: true,
                  ),
                  _profileMenuItem(
                    context,
                    Icons.account_balance_wallet_outlined,
                    'Earnings & Statements',
                    'Weekly revenue breakdown',
                    const Color(0xFF059669),
                    widget.onGoToEarnings,
                  ),
                ]),
                const SizedBox(height: 16),

                // ── Preferences & Account (Unified) ───────────────────────────
                _profileMenuSection('Account & Preferences', [
                  _profileMenuItem(
                    context,
                    Icons.notifications_active_outlined,
                    'Booking Notifications',
                    _newBookingAlerts ? 'Alerts active' : 'Alerts paused',
                    const Color(0xFF0052CC),
                    _showNotificationsSheet,
                  ),
                  _profileMenuItem(
                    context,
                    Icons.remove_red_eye_outlined,
                    'View Public Profile',
                    'Preview how customers see you',
                    const Color(0xFF0052CC),
                    () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const IndividualProviderProfileScreen(isPublicView: true),
                        ),
                      );
                    },
                  ),
                  _profileMenuItem(
                    context,
                    Icons.security_outlined,
                    'Security & Privacy',
                    'Data protection & login security',
                    const Color(0xFF059669),
                    () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SecurityPrivacyScreen(),
                        ),
                      );
                    },
                  ),
                  _profileMenuItem(
                    context,
                    Icons.help_outline,
                    'Help & Support',
                    'FAQs & TokenX support desk',
                    const Color(0xFF737685),
                    () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const HelpSupportScreen(),
                        ),
                      );
                    },
                  ),
                ]),
                const SizedBox(height: 24),

                // ── Log Out Button ────────────────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: widget.onShowLogoutDialog,
                    icon: const Icon(Icons.logout, color: Color(0xFFBA1A1A), size: 19),
                    label: Text(
                      'Log Out',
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFBA1A1A),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFBA1A1A), width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 32),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  List<String> _getMissingRequiredFields(ProviderModel p) {
    final missing = <String>[];
    if (p.logoUrl == null || p.logoUrl!.isEmpty) missing.add('Business Photo');
    if (_phone.isEmpty) missing.add('Contact Number');
    if (_address.isEmpty) missing.add('Address');
    if (p.category.isEmpty) missing.add('Category');
    return missing;
  }

  Widget _requiredFieldsLegend() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFFFFD600).withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.star, color: Color(0xFFFFD600), size: 14),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Fields marked with ★ are required to show real-time business info to customers.',
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: const Color(0xFF7B5800),
              ),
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
            color: color.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 10,
              color: const Color(0xFF737685),
            ),
            textAlign: TextAlign.center,
          ),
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
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              title,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF737685),
                letterSpacing: 0.8,
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF0EDED)),
          ...items,
        ],
      ),
    );
  }

  Widget _profileMenuItem(
    BuildContext context,
    IconData icon,
    String label,
    String subtitle,
    Color color,
    VoidCallback onTap, {
    bool isRequired = false,
    Widget? trailingWidget,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        label,
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1B1C1C),
                        ),
                      ),
                      if (isRequired) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.star, color: Color(0xFFFFD600), size: 12),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: const Color(0xFF737685),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (trailingWidget != null) ...[
              trailingWidget,
              const SizedBox(width: 6),
            ],
            const Icon(Icons.chevron_right, color: Color(0xFFC3C6D6), size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomerReviewsCard() {
    final ratingScore = _effectiveRating;
    final reviewsCount = _reviews.length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E2E1), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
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
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.star_rounded, color: Color(0xFFFFB400), size: 20),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Ratings & Reviews',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.star, color: Color(0xFFFFB400), size: 13),
                    const SizedBox(width: 4),
                    Text(
                      ratingScore.toStringAsFixed(1),
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1B1C1C),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            reviewsCount > 0
                ? 'Average score of ${ratingScore.toStringAsFixed(1)} based on $reviewsCount verified customer review${reviewsCount == 1 ? '' : 's'}.'
                : 'Baseline rating 5.0. No customer reviews have been submitted yet.',
            style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685)),
          ),
          if (_reviews.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Divider(color: Color(0xFFF0F0F0), height: 1),
            const SizedBox(height: 12),
            ..._reviews.take(3).map((rev) {
              final cName = (rev['customer_name'] as String?)?.isNotEmpty == true
                  ? (rev['customer_name'] as String)
                  : ((rev['name'] as String?)?.isNotEmpty == true ? (rev['name'] as String) : 'Customer');
              final revRating = double.tryParse(rev['rating']?.toString() ?? '5') ?? 5.0;
              final comment = rev['comment']?.toString() ?? '';
              final dateRaw = rev['created_at']?.toString() ?? '';
              String displayDate = 'Recently';
              if (dateRaw.isNotEmpty) {
                final dt = DateTime.tryParse(dateRaw);
                if (dt != null) {
                  displayDate = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
                }
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFBF9F8),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE4E2E1)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 12,
                                backgroundColor: const Color(0xFF0052CC).withValues(alpha: 0.1),
                                child: Text(
                                  cName.isNotEmpty ? cName[0].toUpperCase() : 'C',
                                  style: GoogleFonts.poppins(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF0052CC),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                cName,
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF1B1C1C),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              const Icon(Icons.star_rounded, color: Color(0xFFFFB400), size: 14),
                              const SizedBox(width: 2),
                              Text(
                                revRating.toStringAsFixed(1),
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                displayDate,
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  color: const Color(0xFF737685),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (comment.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          '"$comment"',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            fontStyle: FontStyle.italic,
                            color: const Color(0xFF434654),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}