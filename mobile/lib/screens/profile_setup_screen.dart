import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'home_screen.dart';
import '../globals.dart';
import '../widgets/address_picker_sheet.dart';
import '../services/insforge_repository.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/whatsapp_service.dart';
import '../services/local_storage_helper.dart';
import '../services/crash_shield_service.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _streetController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();
  final _zipController = TextEditingController();

  bool _isSaving = false;
  bool _isPhoneVerified = false;
  String _verifiedPhoneNumber = '';
  bool _isSendingOtp = false;

  @override
  void initState() {
    super.initState();
    // Pre-fill from globals (set during role selection / previous saves)
    _nameController.text = userFullName;
    _emailController.text = userEmail;
    _phoneController.text = userPhone.startsWith('+91')
        ? userPhone.substring(3).trim()
        : userPhone;
    _cityController.text = userCity;

    // If user phone is already present and matches global state, mark as verified
    if (userPhone.isNotEmpty) {
      _isPhoneVerified = true;
      _verifiedPhoneNumber = WhatsAppService.normalizePhoneNumber(userPhone);
    }
  }

  /// Verifies WhatsApp phone number and handles account unification
  Future<void> _promptVerifyPhone(String rawPhone) async {
    final cleanDigits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (cleanDigits.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid 10-digit mobile number to verify.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }

    final formattedPhone = WhatsAppService.normalizePhoneNumber(rawPhone);

    setState(() => _isSendingOtp = true);
    try {
      await WhatsAppService.sendOtp(phone: formattedPhone, purpose: 'login');
      if (!mounted) return;
      setState(() => _isSendingOtp = false);

      await _showOtpVerificationSheet(formattedPhone);
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _isSendingOtp = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'profile_send_otp',
              e,
              stack: st,
              fallback: 'Could not send verification code. Please try again.',
            ),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  /// Opens the 6-digit WhatsApp OTP verification sheet
  Future<void> _showOtpVerificationSheet(String formattedPhone) async {
    final List<TextEditingController> controllers =
        List.generate(6, (_) => TextEditingController());
    final List<FocusNode> focusNodes = List.generate(6, (_) => FocusNode());
    bool isVerifyingCode = false;
    String? otpError;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: EdgeInsets.only(
                top: 24,
                left: 24,
                right: 24,
                bottom: MediaQuery.of(context).viewInsets.bottom + 28,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Handle pill
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // WhatsApp Icon
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: const Color(0xFF25D366).withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.chat_bubble_rounded,
                        color: Color(0xFF25D366),
                        size: 32,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  Text(
                    'Verify WhatsApp Number',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Enter the 6-digit verification code sent to\n$formattedPhone',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      color: const Color(0xFF434654),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 6 Digit inputs
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(6, (i) {
                      return SizedBox(
                        width: 44,
                        height: 52,
                        child: TextField(
                          controller: controllers[i],
                          focusNode: focusNodes[i],
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          maxLength: 1,
                          onChanged: (val) {
                            if (val.length == 1 && i < 5) {
                              focusNodes[i + 1].requestFocus();
                            } else if (val.isEmpty && i > 0) {
                              focusNodes[i - 1].requestFocus();
                            }
                          },
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1B1C1C),
                          ),
                          decoration: InputDecoration(
                            counterText: '',
                            contentPadding: EdgeInsets.zero,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                  color: Color(0xFF25D366), width: 2),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),

                  if (otpError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      otpError!,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFFBA1A1A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  // Verify button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: isVerifyingCode
                          ? null
                          : () async {
                              final code =
                                  controllers.map((c) => c.text).join().trim();
                              if (code.length != 6) {
                                setModalState(() => otpError =
                                    'Please enter all 6 digits of the OTP.');
                                return;
                              }

                              setModalState(() {
                                isVerifyingCode = true;
                                otpError = null;
                              });

                              try {
                                // 1. Verify code
                                await WhatsAppService.verifyOtp(
                                  phone: formattedPhone,
                                  code: code,
                                );

                                // 2. Check if this phone number is ALREADY used by an existing account
                                final existing = await ProfileRepository()
                                    .getByPhone(formattedPhone);

                                if (existing != null) {
                                  // CRITICAL: Account Unification!
                                  // Log user directly into the existing account (e.g. factower@gmail.com)
                                  AuthService.setCurrentSessionUser(
                                    id: existing['id'] as String,
                                    email: existing['email'],
                                    phone: existing['phone'] ?? formattedPhone,
                                    name: existing['full_name'],
                                    city: existing['city'],
                                  );

                                  await LocalStorageHelper.setString(
                                      'last_active_role', 'Customer');

                                  if (!sheetCtx.mounted) return;
                                  Navigator.pop(sheetCtx); // Close modal

                                  if (!mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '✅ Account found! Logged in as ${existing['email'] ?? existing['full_name'] ?? formattedPhone}.',
                                      ),
                                      backgroundColor: const Color(0xFF059669),
                                      duration: const Duration(seconds: 4),
                                    ),
                                  );

                                  // Persist active session to local storage
                                  try {
                                    await LocalStorageHelper.setString('is_logged_in', 'true');
                                    await LocalStorageHelper.setString('last_active_role', 'Customer');
                                    if (existing['id'] != null) await LocalStorageHelper.setString('user_id', existing['id']);
                                    if (existing['full_name'] != null) await LocalStorageHelper.setString('user_full_name', existing['full_name']);
                                    if (existing['email'] != null) await LocalStorageHelper.setString('user_email', existing['email']);
                                    if (existing['phone'] != null) await LocalStorageHelper.setString('user_phone', existing['phone']);
                                    if (existing['city'] != null) await LocalStorageHelper.setString('user_city', existing['city']);
                                  } catch (_) {}

                                  // Navigate straight to HomeScreen — DO NOT CREATE A NEW ACCOUNT!
                                  if (!context.mounted) return;
                                  Navigator.pushAndRemoveUntil(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) => const HomeScreen()),
                                    (route) => false,
                                  );
                                  return;
                                }

                                // 3. No existing account found on this phone:
                                // Mark phone as verified and allow creating a new account profile!
                                if (!sheetCtx.mounted) return;
                                Navigator.pop(sheetCtx);

                                if (!mounted) return;
                                setState(() {
                                  _isPhoneVerified = true;
                                  _verifiedPhoneNumber = formattedPhone;
                                  userPhone = formattedPhone;
                                });

                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      '✅ WhatsApp number verified! You can now complete and save your new profile.',
                                    ),
                                    backgroundColor: Color(0xFF25D366),
                                  ),
                                );
                              } catch (e) {
                                setModalState(() {
                                  isVerifyingCode = false;
                                  otpError = e
                                      .toString()
                                      .replaceAll('Exception: ', '');
                                });
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: isVerifyingCode
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : Text(
                              'Verify Code',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 12),
                  // Resend text button
                  TextButton(
                    onPressed: () async {
                      try {
                        await WhatsAppService.sendOtp(
                            phone: formattedPhone, purpose: 'login');
                        setModalState(() => otpError = null);
                        if (!sheetCtx.mounted) return;
                        ScaffoldMessenger.of(sheetCtx).showSnackBar(
                          const SnackBar(
                            content: Text('A fresh code was sent to your WhatsApp!'),
                            backgroundColor: Color(0xFF25D366),
                          ),
                        );
                      } catch (e) {
                        setModalState(() => otpError = 'Resend failed: $e');
                      }
                    },
                    child: Text(
                      'Resend Code via WhatsApp',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF25D366),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _saveProfile() async {
    final rawPhone = _phoneController.text.trim();

    // If customer entered a phone number that is not verified yet, require verification!
    if (rawPhone.isNotEmpty && !_isPhoneVerified) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please verify your WhatsApp phone number before saving.'),
          backgroundColor: Color(0xFFE65100),
        ),
      );
      await _promptVerifyPhone(rawPhone);
      return;
    }

    setState(() => _isSaving = true);
    try {
      final fullName = _nameController.text.trim();
      final email = _emailController.text.trim();
      String phone = rawPhone;
      if (phone.isNotEmpty && !phone.startsWith('+')) {
        phone = '+91$phone';
      }
      final city = _cityController.text.trim();

      // Always save to InsForge DB (with real user ID or dev fallback)
      final currentUid = AuthService.currentUser?.id ??
          AuthService.currentFirebaseUser?.uid ??
          kDevCustomerId;

      // Upsert profile in database
      await ProfileRepository().upsert(
        id: currentUid,
        role: 'customer',
        fullName: fullName.isNotEmpty ? fullName : null,
        phone: phone.isNotEmpty ? phone : null,
        email: email.isNotEmpty ? email : null,
        city: city.isNotEmpty ? city : null,
      );

      // Update global state so UI reflects changes immediately
      if (fullName.isNotEmpty) {
        userFullName = fullName;
        userName = fullName.split(' ').first;
      }
      if (email.isNotEmpty) userEmail = email;
      if (phone.isNotEmpty) userPhone = phone;
      if (city.isNotEmpty) userCity = city;

      // Welcome notification
      try {
        await NotificationService().createNotification(
          userId: currentUid,
          title: 'Welcome to TokenX! 🎉',
          body: 'Hi ${fullName.isNotEmpty ? fullName : 'there'}, your account is ready. Discover top local providers and book your tokens with ease.',
          type: 'System',
        );
      } catch (_) {}

      // WhatsApp Welcome Message
      if (phone.isNotEmpty) {
        try {
          await WhatsAppService.sendWelcomeMessage(
            phone: phone,
            name: fullName.isNotEmpty ? fullName : 'there',
            role: 'Customer',
          );
        } catch (_) {}
      }

      if (!mounted) return;
      try {
        await LocalStorageHelper.setString('is_logged_in', 'true');
        await LocalStorageHelper.setString('last_active_role', 'Customer');
        if (fullName.isNotEmpty) await LocalStorageHelper.setString('user_full_name', fullName);
        if (email.isNotEmpty) await LocalStorageHelper.setString('user_email', email);
        if (phone.isNotEmpty) await LocalStorageHelper.setString('user_phone', phone);
        if (city.isNotEmpty) await LocalStorageHelper.setString('user_city', city);
        final uid = AuthService.currentUser?.id ?? AuthService.currentFirebaseUser?.uid;
        if (uid != null && uid.isNotEmpty) {
          await LocalStorageHelper.setString('user_id', uid);
        }
      } catch (_) {}

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated successfully ✓')),
      );

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const HomeScreen()),
        (route) => false,
      );
    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'profile_save',
              e,
              stack: st,
              fallback: 'Could not save your profile right now. Please try again.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _streetController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _zipController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Image.asset('assets/images/logo.png', height: 28),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Text(
                'Complete Your Profile',
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1B1C1C),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Help us personalize your booking experience',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: const Color(0xFF434654),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // Profile Picture Placeholder
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: const Color(0xFF0052CC).withValues(alpha: 0.3),
                            width: 2),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.person,
                          size: 48,
                          color: Color(0xFF0052CC),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tap to upload picture',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF737685),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Full Name
              _buildEditableField('Full Name', 'Enter full name', _nameController),
              const SizedBox(height: 16),

              // Email
              _buildEditableField('Email Address', 'Enter email', _emailController),
              const SizedBox(height: 16),

              // Phone with WhatsApp Verification
              _buildPhoneFieldWithVerification(),

              const SizedBox(height: 24),
              const Divider(color: Color(0xFFE4E2E1), thickness: 1),
              const SizedBox(height: 24),

              // Location Details
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Location Details',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1B1C1C),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // City picker
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'City / Area',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF434654),
                    ),
                  ),
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: () async {
                      final picked = await showAddressPickerSheet(
                        context,
                        title: 'Select Your City / Area',
                      );
                      if (picked != null) {
                        setState(() {
                          final c = (picked.city != null && picked.city!.trim().isNotEmpty)
                              ? picked.city!.trim()
                              : picked.shortName;
                          _cityController.text = c;
                          _stateController.text = picked.state ?? '';
                          _streetController.text = picked.displayName;
                        });
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFF0F0F0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.location_on_outlined,
                              size: 20, color: Color(0xFF737685)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _cityController.text.isNotEmpty
                                  ? _cityController.text
                                  : 'Tap to select city / address',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                color: _cityController.text.isNotEmpty
                                    ? const Color(0xFF1B1C1C)
                                    : const Color(0xFF9E9E9E),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(Icons.keyboard_arrow_down,
                              color: Color(0xFF737685)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 40),

              // Buttons
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 1,
                    textStyle: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2),
                        )
                      : const Text('Save Profile'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (context) => const HomeScreen()),
                      (route) => false,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE3F2FD),
                    foregroundColor: const Color(0xFF0052CC),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 0,
                    textStyle: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Skip for now'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEditableField(
    String label,
    String hint,
    TextEditingController controller, {
    String? prefixText,
    TextInputType? keyboardType,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF434654),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 48,
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            style: GoogleFonts.poppins(
              fontSize: 16,
              color: const Color(0xFF1B1C1C),
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: GoogleFonts.poppins(
                fontSize: 14,
                color: const Color(0xFF9E9E9E),
              ),
              prefixText: prefixText,
              prefixStyle: GoogleFonts.poppins(
                fontSize: 16,
                color: const Color(0xFF1B1C1C),
                fontWeight: FontWeight.w500,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFF0F0F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFF0F0F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFF003D9B)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPhoneFieldWithVerification() {
    final cleanDigits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    final canVerify = cleanDigits.length >= 10 && !_isPhoneVerified;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Phone Number (WhatsApp)',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF434654),
              ),
            ),
            if (_isPhoneVerified)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F8EE),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF25D366)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, size: 12, color: Color(0xFF25D366)),
                    const SizedBox(width: 4),
                    Text(
                      'Verified ✓',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF128C7E),
                      ),
                    ),
                  ],
                ),
              )
            else if (cleanDigits.length >= 10)
              InkWell(
                onTap: _isSendingOtp ? null : () => _promptVerifyPhone(_phoneController.text),
                child: Text(
                  'Verify via WhatsApp',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF25D366),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 48,
          child: TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            onChanged: (val) {
              final norm = WhatsAppService.normalizePhoneNumber(val);
              setState(() {
                if (_isPhoneVerified && norm != _verifiedPhoneNumber) {
                  _isPhoneVerified = false;
                }
              });
            },
            style: GoogleFonts.poppins(
              fontSize: 16,
              color: const Color(0xFF1B1C1C),
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: '98765 43210',
              hintStyle: GoogleFonts.poppins(
                fontSize: 14,
                color: const Color(0xFF9E9E9E),
              ),
              prefixText: '+91 ',
              prefixStyle: GoogleFonts.poppins(
                fontSize: 16,
                color: const Color(0xFF1B1C1C),
                fontWeight: FontWeight.w600,
              ),
              prefixIcon: const Icon(
                Icons.chat_bubble_outline_rounded,
                color: Color(0xFF25D366),
                size: 20,
              ),
              suffixIcon: _isPhoneVerified
                  ? const Icon(Icons.check_circle, color: Color(0xFF25D366), size: 20)
                  : (canVerify
                      ? TextButton(
                          onPressed: _isSendingOtp
                              ? null
                              : () => _promptVerifyPhone(_phoneController.text),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: _isSendingOtp
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                  'Verify',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF25D366),
                                  ),
                                ),
                        )
                      : null),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFF0F0F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: _isPhoneVerified
                      ? const Color(0xFF25D366)
                      : const Color(0xFFF0F0F0),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFF25D366), width: 1.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
