import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../globals.dart' as g;
import 'package:firebase_auth/firebase_auth.dart' as fb;
import '../services/insforge_repository.dart';
import '../services/auth_service.dart';
import 'home_screen.dart';
import 'search_screen.dart';
import 'booking_history_screen.dart';
import 'help_support_screen.dart';
import 'security_privacy_screen.dart';
import 'role_selection_screen.dart';
import 'notifications_screen.dart';
import '../widgets/address_picker_sheet.dart';
import '../services/map_config.dart';

class CustomerProfileScreen extends StatefulWidget {
  const CustomerProfileScreen({super.key});

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  final int _selectedIndex = 3;
  int _bookingsCount = 0;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final fbUser = fb.FirebaseAuth.instance.currentUser;
    if (fbUser != null) {
      if (g.userFullName.isEmpty && fbUser.displayName != null && fbUser.displayName!.isNotEmpty) {
        g.userFullName = fbUser.displayName!;
        g.userName = g.userFullName.trim().split(RegExp(r'\s+')).first;
      }
      if (g.userEmail.isEmpty && fbUser.email != null) {
        g.userEmail = fbUser.email!;
      }
      if (g.userPhone.isEmpty && fbUser.phoneNumber != null) {
        g.userPhone = fbUser.phoneNumber!;
      }
    }

    final insUser = AuthService.currentUser;
    final userId = fbUser?.uid ?? insUser?.id ?? (g.kDevelopmentAuthBypass ? g.kDevCustomerId : null);
    if (userId != null) {
      if (g.userEmail.isEmpty && insUser?.email != null) {
        g.userEmail = insUser!.email!;
      }
      if (g.userPhone.isEmpty && insUser?.phone != null) {
        g.userPhone = insUser!.phone!;
      }
      try {
        final profile = await ProfileRepository().getById(userId, email: fbUser?.email ?? insUser?.email ?? g.userEmail);
        if (profile != null && mounted) {
          setState(() {
            if (profile['full_name'] != null && (profile['full_name'] as String).isNotEmpty) {
              g.userFullName = profile['full_name'];
              g.userName = g.userFullName.trim().split(RegExp(r'\s+')).first;
            }
            if (profile['email'] != null) g.userEmail = profile['email'];
            if (profile['phone'] != null) g.userPhone = profile['phone'];
            if (profile['city'] != null) g.userCity = profile['city'];
          });
        }
      } catch (_) {}

      // Fetch live customer bookings count
      try {
        final bookings = await BookingRepository().getCustomerBookings(userId);
        if (mounted) {
          setState(() {
            _bookingsCount = bookings.length;
          });
        }
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  void _snack(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), duration: 2.seconds));
  }

  String get _initials {
    final clean = g.userFullName.trim();
    if (clean.isEmpty) return 'U';
    final parts = clean.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    if (parts.isNotEmpty && parts[0].isNotEmpty) {
      return parts[0][0].toUpperCase();
    }
    return 'U';
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  DIALOGS
  // ══════════════════════════════════════════════════════════════════════════

  // ── Edit Profile ──────────────────────────────────────────────────────────
  void _showEditProfileDialog() {
    final nameCtrl = TextEditingController(text: g.userFullName);
    final emailCtrl = TextEditingController(text: g.userEmail);
    final phoneCtrl = TextEditingController(text: g.userPhone.startsWith('+91') ? g.userPhone.substring(3).trim() : g.userPhone);
    final cityCtrl = TextEditingController(text: g.userCity);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, localSet) => Container(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle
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
                  'Edit Profile',
                  style: GoogleFonts.poppins(
                      fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 20),
                _dialogField(nameCtrl, 'Full Name', Icons.person_outline),
                const SizedBox(height: 14),
                _dialogField(emailCtrl, 'Email Address', Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress),
                const SizedBox(height: 14),
                _dialogField(phoneCtrl, 'Phone Number', Icons.phone_outlined,
                    keyboardType: TextInputType.phone, prefixText: '+91 '),
                const SizedBox(height: 14),
                _dialogField(cityCtrl, 'City', Icons.location_city_outlined),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFE4E2E1)),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text('Cancel',
                            style: GoogleFonts.poppins(
                                color: const Color(0xFF737685))),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          final newName = nameCtrl.text.trim();
                          final newEmail = emailCtrl.text.trim();
                          String newPhone = phoneCtrl.text.trim();
                          if (newPhone.isNotEmpty && !newPhone.startsWith('+')) {
                            newPhone = '+91$newPhone';
                          }
                          final newCity = cityCtrl.text.trim();
                          
                          // Save to globals
                          setState(() {
                            g.userFullName = newName;
                            g.userEmail = newEmail;
                            g.userPhone = newPhone;
                            g.userCity = formatCityName(newCity);
                            if (g.userFullName.isNotEmpty) {
                              g.userName = g.userFullName.split(' ').first;
                            }
                          });

                          // Save to InsForge DB
                          try {
                            final currentUid = fb.FirebaseAuth.instance.currentUser?.uid ??
                                AuthService.currentUser?.id ??
                                g.kDevCustomerId;
                            await ProfileRepository().upsert(
                              id: currentUid,
                              role: 'customer',
                              fullName: newName.isNotEmpty ? newName : null,
                              phone: newPhone.isNotEmpty ? newPhone : null,
                              email: newEmail.isNotEmpty ? newEmail : null,
                              city: newCity.isNotEmpty ? newCity : null,
                            );
                            if (context.mounted) Navigator.pop(ctx);
                            _snack('✅ Profile updated in DB');
                          } catch (e) {
                            if (context.mounted) Navigator.pop(ctx);
                            _snack('⚠️ Saved locally, DB sync failed');
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF001F5C),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                        ),
                        child: Text('Save Changes',
                            style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Saved Addresses ────────────────────────────────────────────────────────
  void _showAddressesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, localSet) => Container(
          height: MediaQuery.of(ctx).size.height * 0.65,
          decoration: const BoxDecoration(
            color: Color(0xFFF4F6FA),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Header
              Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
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
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Saved Addresses',
                            style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.bold)),
                        TextButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showAddAddressDialog();
                          },
                          icon: const Icon(Icons.add,
                              color: Color(0xFF0052CC), size: 18),
                          label: Text('Add',
                              style: GoogleFonts.poppins(
                                  color: const Color(0xFF0052CC),
                                  fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: g.userSavedAddresses.isEmpty
                    ? Center(
                        child: Text('No saved addresses',
                            style: GoogleFonts.poppins(
                                color: const Color(0xFF737685))),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: g.userSavedAddresses.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final addr = g.userSavedAddresses[i];
                          final iconData =
                              addr['label'] == 'Home'
                                  ? Icons.home_outlined
                                  : addr['label'] == 'Work'
                                      ? Icons.work_outline
                                      : Icons.location_on_outlined;
                          return Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                    color: Colors.black
                                        .withValues(alpha: 0.04),
                                    blurRadius: 6)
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
                                  child: Icon(iconData,
                                      color: const Color(0xFF0052CC),
                                      size: 20),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(addr['label'] ?? '',
                                          style: GoogleFonts.poppins(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14)),
                                      const SizedBox(height: 2),
                                      Text(addr['address'] ?? '',
                                          style: GoogleFonts.poppins(
                                              fontSize: 12,
                                              color: const Color(0xFF737685))),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: Color(0xFFBA1A1A), size: 20),
                                  onPressed: () {
                                    localSet(() =>
                                        g.userSavedAddresses.removeAt(i));
                                    setState(() {});
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddAddressDialog() {
    final labelCtrl = TextEditingController();
    String selectedAddress = '';
    double? selectedLat;
    double? selectedLng;
    
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Add Address',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _dialogField(labelCtrl, 'Label (e.g. Home, Work)',
                Icons.label_outline),
            const SizedBox(height: 12),
            AddressAutocompleteField(
              label: 'Full Address',
              icon: Icons.location_on_outlined,
              onPlaceSelected: (result) {
                selectedAddress = result.displayName;
                selectedLat = result.latitude;
                selectedLng = result.longitude;
                final detectedCity = result.city ?? extractCityName(result.displayName);
                if (detectedCity.isNotEmpty) {
                  g.userCity = formatCityName(detectedCity);
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (labelCtrl.text.isNotEmpty && selectedAddress.isNotEmpty) {
                setState(() {
                  g.userSavedAddresses.add({
                    'label': labelCtrl.text.trim(),
                    'address': selectedAddress,
                    'lat': selectedLat.toString(),
                    'lng': selectedLng.toString(),
                  });
                  if (g.userCity.isEmpty) {
                    final detectedCity = extractCityName(selectedAddress);
                    if (detectedCity.isNotEmpty) {
                      g.userCity = formatCityName(detectedCity);
                    }
                  }
                });
                Navigator.pop(context);
                _snack('✅ Address saved');
              } else {
                _snack('Please select an address from suggestions');
              }
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF001F5C)),
            child: Text('Add',
                style:
                    GoogleFonts.poppins(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ── Payment Method (UPI) ───────────────────────────────────────────────────
  void _showPaymentMethodSheet() {
    final upiCtrl = TextEditingController(text: g.userUpiId);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(24)),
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
                      borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 20),
              Text('Payment Method',
                  style: GoogleFonts.poppins(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                'TokenX currently supports UPI payments across Chhattisgarh.',
                style: GoogleFonts.poppins(
                    fontSize: 12, color: const Color(0xFF737685)),
              ),
              const SizedBox(height: 20),
              // UPI info banner
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F2FD),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: const Color(0xFF0052CC)
                          .withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.qr_code,
                        color: Color(0xFF0052CC), size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('UPI (GPay, PhonePe, Paytm)',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: const Color(0xFF001F5C))),
                          Text('Only payment method (MVP)',
                              style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: const Color(0xFF737685))),
                        ],
                      ),
                    ),
                    const Icon(Icons.check_circle,
                        color: Color(0xFF059669), size: 20),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _dialogField(upiCtrl, 'Your UPI ID (optional)',
                  Icons.account_balance_wallet_outlined,
                  keyboardType: TextInputType.emailAddress),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    final upi = upiCtrl.text.trim();
                    setState(() => g.userUpiId = upi);
                    
                    try {
                      if (upi.isNotEmpty) {
                        final currentUid = fb.FirebaseAuth.instance.currentUser?.uid ??
                            AuthService.currentUser?.id ??
                            g.kDevCustomerId;
                        await ProfileRepository().updateUpiId(currentUid, upi);
                      }
                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      if (mounted) _snack('✅ UPI ID saved to DB');
                    } catch (e) {
                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                      if (mounted) _snack('⚠️ Saved locally, DB sync failed');
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF001F5C),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    elevation: 0,
                  ),
                  child: Text('Save',
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Notifications Sheet ────────────────────────────────────────────────────
  void _showNotificationsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, localSet) => Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(24)),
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
                        borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 20),
              Text('Notification Preferences',
                  style: GoogleFonts.poppins(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              _notifToggle(
                ctx,
                localSet,
                'Push Notifications',
                'Booking updates & token alerts',
                Icons.notifications_outlined,
                g.notificationsEnabled,
                (v) {
                  localSet(() => g.notificationsEnabled = v);
                  setState(() {});
                },
              ),
              const Divider(height: 24),
              _notifToggle(
                ctx,
                localSet,
                'Email Notifications',
                'Receipts & booking summaries',
                Icons.email_outlined,
                g.emailNotificationsEnabled,
                (v) {
                  localSet(() => g.emailNotificationsEnabled = v);
                  setState(() {});
                },
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _snack('✅ Preferences saved');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF001F5C),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    elevation: 0,
                  ),
                  child: Text('Done',
                      style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _notifToggle(
    BuildContext ctx,
    StateSetter localSet,
    String title,
    String subtitle,
    IconData icon,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFE3F2FD),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: const Color(0xFF0052CC), size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, fontSize: 14)),
              Text(subtitle,
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: const Color(0xFF737685))),
            ],
          ),
        ),
        Switch(
          value: value,
          activeColor: const Color(0xFF001F5C),
          onChanged: onChanged,
        ),
      ],
    );
  }

  // ── Language Picker ────────────────────────────────────────────────────────
  void _showLanguagePicker() {
    final languages = [
      'English (IN)',
      'Hindi (हिन्दी)',
      'Marathi (मराठी)',
      'Bengali (বাংলা)',
      'Tamil (தமிழ்)',
      'Telugu (తెలుగు)',
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, localSet) => Container(
          padding: const EdgeInsets.all(24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(24)),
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
                        borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 20),
              Text('Select Language',
                  style: GoogleFonts.poppins(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ...languages.map((lang) => InkWell(
                    onTap: () {
                      setState(() => g.selectedLanguage = lang);
                      Navigator.pop(ctx);
                      _snack('Language set to $lang');
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 12, horizontal: 4),
                      child: Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          Text(lang,
                              style: GoogleFonts.poppins(
                                  fontSize: 15,
                                  fontWeight: g.selectedLanguage == lang
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: g.selectedLanguage == lang
                                      ? const Color(0xFF001F5C)
                                      : const Color(0xFF1B1C1C))),
                          if (g.selectedLanguage == lang)
                            const Icon(Icons.check_circle,
                                color: Color(0xFF001F5C), size: 20),
                        ],
                      ),
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  // ── Logout Confirm ─────────────────────────────────────────────────────────
  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Log Out?',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text(
          'You will be returned to the role selection screen.',
          style: GoogleFonts.poppins(
              fontSize: 13, color: const Color(0xFF737685)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(context); // Close confirmation dialog
              await AuthService.signOut();
              g.userName = '';
              g.userFullName = '';
              g.userEmail = '';
              g.userPhone = '';
              g.userCity = '';
              g.userUpiId = '';
              g.selectedRole = 'Customer';
              if (!mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                    builder: (_) => const RoleSelectionScreen()),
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

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: Image.asset('assets/images/logo.png', height: 28,
            errorBuilder: (_, __, ___) => Text('TokenX',
                style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 20))),
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_none,
                    color: Colors.white),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const NotificationsScreen())),
              ),
              if (g.notificationsEnabled)
                const Positioned(
                  top: 12,
                  right: 12,
                  child: CircleAvatar(
                      radius: 4, backgroundColor: Color(0xFFBA1A1A)),
                ),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Profile Header Card ──────────────────────────────────────
            _buildProfileHeader().animate().fadeIn(duration: 300.ms),
            const SizedBox(height: 24),

            // ── Stats Row ────────────────────────────────────────────────
            _buildStatsRow().animate().fadeIn(delay: 50.ms),
            const SizedBox(height: 24),

            // ── Account Settings ─────────────────────────────────────────
            _sectionLabel('Account Settings'),
            const SizedBox(height: 10),
            _buildMenuCard([
              _MenuItem(
                icon: Icons.person_outline,
                title: 'Edit Profile',
                subtitle: g.userFullName.isNotEmpty ? g.userFullName : 'Tap to set up your profile',
                color: const Color(0xFF0052CC),
                onTap: _showEditProfileDialog,
              ),
              _MenuItem(
                icon: Icons.location_on_outlined,
                title: 'Saved Addresses',
                subtitle: '${g.userSavedAddresses.length} saved',
                color: const Color(0xFF059669),
                onTap: _showAddressesSheet,
              ),
              _MenuItem(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Payment Method',
                subtitle: g.userUpiId.isNotEmpty ? g.userUpiId : 'UPI / Online Payment',
                color: const Color(0xFF7C3AED),
                onTap: _showPaymentMethodSheet,
              ),
              _MenuItem(
                icon: Icons.swap_horiz,
                title: 'Switch Role',
                subtitle: 'Change to Provider or Business',
                color: const Color(0xFFD97706),
                onTap: () => Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const RoleSelectionScreen()),
                  (_) => false,
                ),
              ),
            ]).animate().fadeIn(delay: 100.ms),
            const SizedBox(height: 24),

            // ── Preferences ───────────────────────────────────────────────
            _sectionLabel('Preferences'),
            const SizedBox(height: 10),
            _buildMenuCard([
              _MenuItem(
                icon: Icons.notifications_none,
                title: 'Notifications',
                subtitle: g.notificationsEnabled ? 'Enabled' : 'Disabled',
                color: const Color(0xFF0052CC),
                onTap: _showNotificationsSheet,
                trailing: Switch(
                  value: g.notificationsEnabled,
                  activeColor: const Color(0xFF001F5C),
                  onChanged: (v) =>
                      setState(() => g.notificationsEnabled = v),
                ),
              ),
              _MenuItem(
                icon: Icons.language_outlined,
                title: 'Language',
                subtitle: g.selectedLanguage,
                color: const Color(0xFF059669),
                onTap: _showLanguagePicker,
              ),
            ]).animate().fadeIn(delay: 150.ms),
            const SizedBox(height: 24),

            // ── Support & Security ────────────────────────────────────────
            _sectionLabel('Support & Security'),
            const SizedBox(height: 10),
            _buildMenuCard([
              _MenuItem(
                icon: Icons.help_outline,
                title: 'Help & Support',
                color: const Color(0xFF0052CC),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const HelpSupportScreen())),
              ),
              _MenuItem(
                icon: Icons.security_outlined,
                title: 'Security & Privacy',
                color: const Color(0xFF059669),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            const SecurityPrivacyScreen())),
              ),
              _MenuItem(
                icon: Icons.info_outline,
                title: 'About TokenX',
                subtitle: 'Version 1.0.0 · Chhattisgarh',
                color: const Color(0xFF737685),
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: 'TokenX',
                  applicationVersion: '1.0.0 (MVP)',
                  applicationLegalese:
                      '© 2026 TokenX. All rights reserved.',
                ),
              ),
            ]).animate().fadeIn(delay: 200.ms),
            const SizedBox(height: 28),

            // ── Log Out ───────────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                onPressed: _confirmLogout,
                icon: const Icon(Icons.logout,
                    color: Color(0xFFBA1A1A), size: 20),
                label: Text(
                  'Log Out',
                  style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFBA1A1A)),
                ),
                style: OutlinedButton.styleFrom(
                  side:
                      const BorderSide(color: Color(0xFFBA1A1A), width: 1.5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ).animate().fadeIn(delay: 250.ms),
            const SizedBox(height: 40),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  // ── Profile Header ─────────────────────────────────────────────────────────
  Widget _buildProfileHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          // Avatar
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white38, width: 2),
            ),
            child: Center(
              child: Text(
                _initials,
                style: GoogleFonts.poppins(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.white),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  g.userFullName.isNotEmpty ? g.userFullName : 'Your Profile',
                  style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(Icons.email_outlined,
                        color: Colors.white60, size: 13),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        g.userEmail.isNotEmpty ? g.userEmail : 'No email added',
                        style: GoogleFonts.poppins(
                            fontSize: 12, color: Colors.white70),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(Icons.phone_outlined,
                        color: Colors.white60, size: 13),
                    const SizedBox(width: 4),
                    Text(
                      g.userPhone.isNotEmpty ? g.userPhone : 'No phone added',
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
                if (g.userCity.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(Icons.location_city_outlined,
                          color: Colors.white60, size: 13),
                      const SizedBox(width: 4),
                      Text(formatCityName(g.userCity),
                          style: GoogleFonts.poppins(
                              fontSize: 12, color: Colors.white70)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          // Edit button
          IconButton(
            icon: const Icon(Icons.edit_outlined,
                color: Colors.white70, size: 22),
            onPressed: _showEditProfileDialog,
          ),
        ],
      ),
    );
  }

  // ── Stats Row ──────────────────────────────────────────────────────────────
  Widget _buildStatsRow() {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BookingHistoryScreen()),
              ).then((_) => _loadProfile());
            },
            borderRadius: BorderRadius.circular(14),
            child: _statCard('Bookings', '$_bookingsCount', Icons.confirmation_number,
                const Color(0xFF0052CC)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            onTap: _showAddressesSheet,
            borderRadius: BorderRadius.circular(14),
            child: _statCard('Addresses', '${g.userSavedAddresses.length}',
                Icons.location_on_outlined, const Color(0xFF059669)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            onTap: _showEditProfileDialog,
            borderRadius: BorderRadius.circular(14),
            child: Builder(builder: (context) {
              final rawCity = g.userCity.isNotEmpty
                  ? g.userCity
                  : (g.activeSearchAddress.isNotEmpty
                      ? extractCityName(g.activeSearchAddress)
                      : (g.userSavedAddresses.isNotEmpty ? extractCityName(g.userSavedAddresses.first['address']) : ''));
              final displayCity = formatCityName(rawCity);
              return _statCard('City', displayCity.isEmpty ? '—' : displayCity,
                  Icons.location_city_outlined, const Color(0xFFD97706));
            }),
          ),
        ),
      ],
    );
  }

  Widget _statCard(
      String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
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
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 8),
          FittedBox(
            child: Text(value,
                style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1B1C1C))),
          ),
          Text(label,
              style: GoogleFonts.poppins(
                  fontSize: 10, color: const Color(0xFF737685))),
        ],
      ),
    );
  }

  // ── Menu Card ──────────────────────────────────────────────────────────────
  Widget _buildMenuCard(List<_MenuItem> items) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        children: items.asMap().entries.map((e) {
          final item = e.value;
          final isLast = e.key == items.length - 1;
          return Column(
            children: [
              InkWell(
                onTap: item.onTap,
                borderRadius: BorderRadius.vertical(
                  top: e.key == 0
                      ? const Radius.circular(16)
                      : Radius.zero,
                  bottom:
                      isLast ? const Radius.circular(16) : Radius.zero,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 13),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: item.color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(item.icon,
                            color: item.color, size: 20),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.title,
                                style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF1B1C1C))),
                            if (item.subtitle != null)
                              Text(item.subtitle!,
                                  style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: const Color(0xFF737685)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                      item.trailing ??
                          const Icon(Icons.chevron_right,
                              color: Color(0xFFC3C6D6), size: 20),
                    ],
                  ),
                ),
              ),
              if (!isLast)
                const Divider(
                    height: 1, indent: 16, endIndent: 16,
                    color: Color(0xFFF0EDED)),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _sectionLabel(String label) => Text(
        label,
        style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF1B1C1C)),
      );

  // ── Dialog field helper ────────────────────────────────────────────────────
  Widget _dialogField(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
    String? prefixText,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.poppins(
            color: const Color(0xFF737685), fontSize: 13),
        prefixText: prefixText,
        prefixStyle: GoogleFonts.poppins(
            color: const Color(0xFF1B1C1C), fontSize: 14, fontWeight: FontWeight.w500),
        prefixIcon:
            Icon(icon, color: const Color(0xFF0052CC), size: 20),
        filled: true,
        fillColor: const Color(0xFFF4F6FA),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: Color(0xFF0052CC), width: 2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      style: GoogleFonts.poppins(
          fontSize: 14, color: const Color(0xFF1B1C1C)),
    );
  }

  // ── Bottom Nav ─────────────────────────────────────────────────────────────
  Widget _buildBottomNav() {
    return BottomNavigationBar(
      currentIndex: _selectedIndex,
      onTap: (index) {
        if (index == 0) {
          Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (_) => const HomeScreen()));
        } else if (index == 1) {
          Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (_) => const SearchScreen()));
        } else if (index == 2) {
          Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                  builder: (_) => const BookingHistoryScreen()));
        }
      },
      type: BottomNavigationBarType.fixed,
      backgroundColor: Colors.white,
      selectedItemColor: const Color(0xFF003D9B),
      unselectedItemColor: const Color(0xFF737685),
      selectedLabelStyle: GoogleFonts.poppins(
          fontSize: 12, fontWeight: FontWeight.w600),
      unselectedLabelStyle:
          GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w400),
      items: const [
        BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home'),
        BottomNavigationBarItem(
            icon: Icon(Icons.search_outlined),
            activeIcon: Icon(Icons.search),
            label: 'Search'),
        BottomNavigationBarItem(
            icon: Icon(Icons.confirmation_number_outlined),
            activeIcon: Icon(Icons.confirmation_number),
            label: 'Bookings'),
        BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person),
            label: 'Profile'),
      ],
    );
  }
}

// ── Data class for menu items ──────────────────────────────────────────────────
class _MenuItem {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback onTap;
  final Widget? trailing;

  const _MenuItem({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.color,
    required this.onTap,
    this.trailing,
  });
}
