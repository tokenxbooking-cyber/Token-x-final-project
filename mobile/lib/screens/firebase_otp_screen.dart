import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/auth_service.dart';
import '../services/insforge_repository.dart';
import '../services/local_storage_helper.dart';
import '../services/crash_shield_service.dart';
import 'profile_setup_screen.dart';
import 'provider_profile_setup_screen.dart';
import 'home_screen.dart';
import 'provider_dashboard_screen.dart';
import '../globals.dart';

/// OTP verification screen for WhatsApp & Phone Auth.
class FirebaseOtpScreen extends StatefulWidget {
  final String phoneNumber;
  final String verificationId;
  final bool isLogin;

  const FirebaseOtpScreen({
    super.key,
    required this.phoneNumber,
    required this.verificationId,
    this.isLogin = false,
  });

  @override
  State<FirebaseOtpScreen> createState() => _FirebaseOtpScreenState();
}

class _FirebaseOtpScreenState extends State<FirebaseOtpScreen> {
  late List<FocusNode> _focusNodes;
  late List<TextEditingController> _controllers;
  Timer? _timer;
  int _timeLeft = 60;
  bool _isVerifying = false;

  bool get isWhatsApp => widget.verificationId == 'whatsapp';

  @override
  void initState() {
    super.initState();
    _focusNodes = List.generate(6, (_) => FocusNode());
    _controllers = List.generate(6, (_) => TextEditingController());
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _timeLeft = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_timeLeft > 0) {
        setState(() => _timeLeft--);
      } else {
        t.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final n in _focusNodes) {
      n.dispose();
    }
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _onChanged(String value, int index) {
    if (value.length == 1 && index < 5) {
      _focusNodes[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _controllers.map((c) => c.text).join();
    if (otp.length != 6) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Please enter all 6 digits')));
      return;
    }

    setState(() => _isVerifying = true);
    try {
      if (isWhatsApp) {
        await AuthService.verifyWhatsAppOtp(
          phoneNumber: widget.phoneNumber,
          otp: otp,
          isLogin: widget.isLogin,
        );
      } else {
        await AuthService.verifyPhoneOtp(
          verificationId: widget.verificationId,
          otp: otp,
          phoneNumber: widget.phoneNumber,
          isLogin: widget.isLogin,
        );
      }

      if (!mounted) return;
      await _navigateNext();
    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'otp_verify',
              e,
              stack: st,
              fallback: 'Verification failed. Please check the code and try again.',
            ),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  Future<void> _handleResend() async {
    try {
      if (isWhatsApp) {
        await AuthService.sendWhatsAppOtp(
          phoneNumber: widget.phoneNumber,
          isLogin: widget.isLogin,
        );
      } else {
        await AuthService.sendPhoneOtp(
          phoneNumber: widget.phoneNumber,
          onCodeSent: (_) {},
          onError: (e) => throw Exception(e),
        );
      }
      _startTimer();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A fresh verification code was sent to your WhatsApp!'),
          backgroundColor: Color(0xFF25D366),
        ),
      );
    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'otp_resend',
              e,
              stack: st,
              fallback: 'Could not resend verification code. Please try again.',
            ),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  Future<void> _navigateNext() async {
    final curUser = AuthService.currentUser;
    final userId = curUser?.id ?? '';

    // Check existing profile in InsForge DB
    Map<String, dynamic>? profile;
    if (userId.isNotEmpty) {
      profile = await ProfileRepository().getById(userId);
    }
    if (profile == null) {
      profile = await ProfileRepository().getByPhone(widget.phoneNumber);
    }

    if (profile != null) {
      AuthService.setCurrentSessionUser(
        id: profile['id'] as String,
        email: profile['email'],
        phone: profile['phone'] ?? widget.phoneNumber,
        name: profile['full_name'],
        city: profile['city'],
      );
      if (profile['full_name'] != null && profile['full_name'].toString().isNotEmpty) {
        userFullName = profile['full_name'];
        userName = userFullName.split(' ').first;
      }
      if (profile['email'] != null) userEmail = profile['email'];
      if (profile['phone'] != null) userPhone = profile['phone'];
      if (profile['city'] != null) userCity = profile['city'];
    }

    if (!mounted) return;

    // Persist login state to local storage for seamless cold start restoration
    await LocalStorageHelper.setString('is_logged_in', 'true');
    await LocalStorageHelper.setString('user_id', userId);
    await LocalStorageHelper.setString('user_email', userEmail);
    await LocalStorageHelper.setString('user_full_name', userFullName);
    await LocalStorageHelper.setString('user_phone', userPhone);
    await LocalStorageHelper.setString('user_city', userCity);

    if (selectedRole == 'Customer') {
      await LocalStorageHelper.setString('last_active_role', 'Customer');
      if (!mounted) return;
      // If customer has already completed full name, route straight to HomeScreen
      if (userFullName.isNotEmpty && profile != null) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      } else {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const ProfileSetupScreen()),
          (route) => false,
        );
      }
    } else {
      // Provider flow
      await LocalStorageHelper.setString('last_active_role', 'Individual Service Provider');
      if (!mounted) return;
      final authId = profile != null ? (profile['id'] as String) : userId;
      final cleanEmail = userEmail.trim().isNotEmpty ? userEmail.trim() : null;
      var provider = await ProviderRepository().getByProfileId(
        authId,
        email: cleanEmail,
      );
      if (provider == null && userId.isNotEmpty && userId != authId) {
        provider = await ProviderRepository().getByProfileId(
          userId,
          email: cleanEmail,
        );
      }
      if (!mounted) return;
      if (provider != null) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const ProviderDashboardScreen()),
          (route) => false,
        );
      } else {
        await clearProviderMembershipState();
        if (!mounted) return;
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const ProviderProfileSetupScreen()),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final brandColor = isWhatsApp ? const Color(0xFF25D366) : const Color(0xFF0052CC);

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Image.asset('assets/images/logo.png', height: 28),
        actions: const [SizedBox(width: 48)],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 32, left: 16, right: 16, bottom: 24),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Icon
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: brandColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: brandColor.withValues(alpha: 0.25),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        isWhatsApp ? Icons.chat_bubble_rounded : Icons.sms_outlined,
                        size: 32,
                        color: brandColor,
                      ),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      isWhatsApp ? 'Verify WhatsApp OTP' : 'Verify Your Number',
                      style: GoogleFonts.poppins(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1B1C1C),
                      ),
                    ),
                    const SizedBox(height: 8),
                    RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: const Color(0xFF434654),
                        ),
                        children: [
                          TextSpan(
                            text: isWhatsApp
                                ? "We've sent a 6-digit code to your WhatsApp at\n"
                                : "We've sent a 6-digit code to\n",
                          ),
                          TextSpan(
                            text: widget.phoneNumber,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: isWhatsApp
                                  ? const Color(0xFF128C7E)
                                  : const Color(0xFF1B1C1C),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),

                    // OTP input boxes
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(6, (i) {
                        return SizedBox(
                          width: 44,
                          height: 52,
                          child: TextField(
                            controller: _controllers[i],
                            focusNode: _focusNodes[i],
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            maxLength: 1,
                            onChanged: (v) => _onChanged(v, i),
                            style: GoogleFonts.poppins(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF1B1C1C),
                            ),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: '–',
                              hintStyle: GoogleFonts.poppins(
                                  color: const Color(0xFF9E9E9E)),
                              contentPadding: EdgeInsets.zero,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    const BorderSide(color: Color(0xFFF0F0F0)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    const BorderSide(color: Color(0xFFF0F0F0)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    BorderSide(color: brandColor, width: 2),
                              ),
                              filled: true,
                              fillColor: Colors.white,
                            ),
                          ),
                        );
                      }),
                    ),

                    const SizedBox(height: 24),

                    // Timer / Resend
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _timeLeft > 0 ? 'Resend code in  ' : '',
                          style: GoogleFonts.poppins(
                              fontSize: 13, color: const Color(0xFF737685)),
                        ),
                        if (_timeLeft > 0)
                          Text(
                            '00:${_timeLeft.toString().padLeft(2, '0')}',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: brandColor,
                            ),
                          )
                        else
                          GestureDetector(
                            onTap: _handleResend,
                            child: Text(
                              'Resend on WhatsApp',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: brandColor,
                              ),
                            ),
                          ),
                      ],
                    ),

                    const SizedBox(height: 32),

                    // Verify Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isVerifying ? null : _verifyOtp,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: brandColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 2,
                          textStyle: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: _isVerifying
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : const Text('Verify Code'),
                      ),
                    ),

                    const SizedBox(height: 16),

                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 0),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Change WhatsApp number',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: brandColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
