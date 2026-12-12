import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/auth_service.dart';
import '../services/crash_shield_service.dart';
import 'firebase_otp_screen.dart';

class PhoneAuthScreen extends StatefulWidget {
  final bool isLogin;
  const PhoneAuthScreen({super.key, this.isLogin = false});

  @override
  State<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  final TextEditingController _phoneController = TextEditingController();
  bool _isLoading = false;

  Future<void> _handleSendOtp() async {
    String phone = _phoneController.text.trim();
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid WhatsApp mobile number'),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      await AuthService.sendWhatsAppOtp(
        phoneNumber: phone,
        isLogin: widget.isLogin,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Verification code sent to WhatsApp: $phone'),
          backgroundColor: const Color(0xFF25D366),
        ),
      );

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => FirebaseOtpScreen(
            phoneNumber: phone,
            verificationId: 'whatsapp',
            isLogin: widget.isLogin,
          ),
        ),
      );
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'phone_send_otp',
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

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final titleText = widget.isLogin ? 'Login with WhatsApp' : 'Register with WhatsApp';

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Image.asset(
          'assets/images/logo.png',
          height: 28,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 36),

              // WhatsApp Branded Icon
              Center(
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: const Color(0xFF25D366).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF25D366).withValues(alpha: 0.3),
                      width: 2,
                    ),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.chat_bubble_rounded,
                      size: 42,
                      color: Color(0xFF25D366),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              Text(
                titleText,
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1B1C1C),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'We will send a 6-digit verification code directly to your WhatsApp number.',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: const Color(0xFF434654),
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 36),

              // Phone field
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    color: const Color(0xFF1B1C1C),
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: InputDecoration(
                    hintText: '98765 43210',
                    hintStyle: GoogleFonts.poppins(
                      color: const Color(0xFF9E9E9E),
                      fontWeight: FontWeight.normal,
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
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFF0F0F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFF0F0F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF25D366), width: 2),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                ),
              ),

              const SizedBox(height: 12),
              Text(
                'Enter your 10-digit WhatsApp number',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: const Color(0xFF737685),
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 32),

              // Send OTP button
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _handleSendOtp,
                  icon: _isLoading
                      ? const SizedBox.shrink()
                      : const Icon(Icons.send_rounded, size: 20, color: Colors.white),
                  label: _isLoading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(
                          'Send WhatsApp Code',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 2,
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // Powered by badge
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.security, size: 15, color: Color(0xFF25D366)),
                  const SizedBox(width: 6),
                  Text(
                    'Instant WhatsApp OTP Verification',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF737685),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
