import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'home_screen.dart';
import '../globals.dart';
import '../services/whatsapp_service.dart';
import '../services/insforge_repository.dart';
import '../services/crash_shield_service.dart';

class ResetPasswordScreen extends StatefulWidget {
  final String email;
  final String initialCode;
  final String phoneNumber;
  final bool isWhatsAppOtp;

  const ResetPasswordScreen({
    super.key,
    this.email = '',
    this.initialCode = '',
    this.phoneNumber = '',
    this.isWhatsAppOtp = false,
  });

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();

  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;
  bool _isResending = false;
  String? _errorMessage;

  // Password strength state:
  // 0: Empty, 1: Weak, 2: Fair, 3: Medium, 4: Strong
  int _strengthScore = 0;
  String _strengthLabel = 'Too short';
  Color _strengthColor = const Color(0xFFE4E2E1);

  @override
  void initState() {
    super.initState();
    if (widget.initialCode.isNotEmpty) {
      _codeController.text = _extractCode(widget.initialCode);
    }
  }

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  String _extractCode(String input) {
    final trimmed = input.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null && uri.queryParameters.containsKey('oobCode')) {
        return uri.queryParameters['oobCode']!;
      }
    }
    return trimmed;
  }

  void _calculateStrength(String password) {
    if (password.isEmpty) {
      setState(() {
        _strengthScore = 0;
        _strengthLabel = 'Empty';
        _strengthColor = const Color(0xFFE4E2E1);
      });
      return;
    }

    int score = 0;
    if (password.length >= 6) score++;
    if (password.length >= 8) score++;
    if (RegExp(r'[A-Z]').hasMatch(password) && RegExp(r'[a-z]').hasMatch(password)) score++;
    if (RegExp(r'[0-9]').hasMatch(password)) score++;
    if (RegExp(r'[!@#\$%^&*(),.?":{}|<>]').hasMatch(password)) score++;

    // Map to 1-4 scale
    int mappedScore = 1;
    String label = 'Weak';
    Color color = const Color(0xFFBA1A1A); // Red

    if (score >= 4) {
      mappedScore = 4;
      label = 'Strong';
      color = const Color(0xFF059669); // Green
    } else if (score == 3) {
      mappedScore = 3;
      label = 'Medium';
      color = const Color(0xFF0060A8); // Blue
    } else if (score == 2) {
      mappedScore = 2;
      label = 'Fair';
      color = const Color(0xFFE65100); // Orange
    } else {
      mappedScore = 1;
      label = 'Weak';
      color = const Color(0xFFBA1A1A); // Red
    }

    setState(() {
      _strengthScore = mappedScore;
      _strengthLabel = label;
      _strengthColor = color;
    });
  }

  Future<void> _handleResetPassword() async {
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;
    final rawCode = _codeController.text.trim();
    final code = _extractCode(rawCode);

    if (newPassword.isEmpty) {
      setState(() => _errorMessage = 'Please enter a new password.');
      return;
    }

    if (newPassword.length < 6) {
      setState(() => _errorMessage = 'Password must be at least 6 characters long.');
      return;
    }

    if (newPassword != confirmPassword) {
      setState(() => _errorMessage = 'Passwords do not match. Please re-check.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (widget.isWhatsAppOtp) {
        if (code.length != 6) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'Please enter the 6-digit verification code sent to your WhatsApp.';
          });
          return;
        }

        await WhatsAppService.verifyOtp(
          phone: widget.phoneNumber,
          code: code,
        );

        String? associatedEmail;
        try {
          final profile = await ProfileRepository().getByPhone(widget.phoneNumber);
          if (profile != null) {
            associatedEmail = profile['email']?.toString();
            // Automatically log in the user into the active session!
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

            // Also trigger Firebase password reset email so their email password can be saved
            if (associatedEmail != null && associatedEmail.isNotEmpty) {
              try {
                await AuthService.sendPasswordResetEmail(associatedEmail);
              } catch (_) {}
            }
          }
        } catch (_) {}

        if (!mounted) return;
        await _showWhatsAppResetSuccessDialog(associatedEmail);
        return;
      }

      if (code.isNotEmpty) {
        // Reset password using the code from email
        await AuthService.confirmPasswordReset(
          code: code,
          newPassword: newPassword,
        );
      } else if (AuthService.currentFirebaseUser != null) {
        // User is currently authenticated
        await AuthService.updatePassword(newPassword);
      } else {
        // Inform user to enter code or check email
        setState(() {
          _isLoading = false;
          _errorMessage = widget.email.isNotEmpty
              ? 'Please enter the reset code from the email sent to ${widget.email}, or tap the link in the email.'
              : 'Please enter the reset code from your email link.';
        });
        if (!mounted) return;
        showDialog(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                const Icon(Icons.mark_email_read_outlined, color: Color(0xFF0052CC), size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Verification Code Needed',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16)),
                ),
              ],
            ),
            content: Text(
              'To protect your account, Firebase requires the verification code or link sent to ${widget.email.isNotEmpty ? widget.email : "your email"}.\n\nPlease check your Inbox and Spam/Junk folder (from noreply@tokenx-b0035.firebaseapp.com), copy the link or code, and paste it into the field.',
              style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF434654)),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogCtx);
                  _handleResendEmail();
                },
                child: const Text('Resend Email'),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(dialogCtx);
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null && data!.text!.trim().isNotEmpty) {
                    _codeController.text = _extractCode(data.text!.trim());
                    setState(() {});
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0052CC)),
                child: const Text('Paste from Clipboard', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
        return;
      }

      if (!mounted) return;

      // Show success dialog
      await _showResetSuccessDialog();
    } on FirebaseAuthException catch (e) {
      String msg = 'Failed to reset password.';
      if (e.code == 'expired-action-code') {
        msg = 'This reset link/code has expired. Please request a new one.';
      } else if (e.code == 'invalid-action-code') {
        msg = 'Invalid reset code or link. Please check your email and paste the full link.';
      } else if (e.code == 'weak-password') {
        msg = 'The password is too weak. Please choose a stronger password.';
      } else if (e.message != null && e.message!.isNotEmpty) {
        msg = e.message!;
      }
      if (mounted) setState(() => _errorMessage = msg);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showWhatsAppResetSuccessDialog(String? email) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.check_circle, color: Color(0xFF25D366), size: 28),
            const SizedBox(width: 10),
            Text(
              'Identity Verified!',
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your WhatsApp verification is complete! You are already verified and can enter TokenX immediately.',
              style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF434654)),
            ),
            if (email != null && email.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0052CC).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.mark_email_read_outlined, color: Color(0xFF0052CC), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'A Firebase password sync link was also sent to $email for traditional email logins.',
                        style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF0052CC)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const HomeScreen()),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0052CC),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              'Enter TokenX Now',
              style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showResetSuccessDialog() async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.check_circle, color: Color(0xFF059669), size: 28),
            const SizedBox(width: 10),
            Text(
              'Password Reset!',
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: Text(
          'Your password has been successfully updated. You can now log in with your new password.',
          style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF434654)),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0052CC),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              'Back to Login',
              style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleResendWhatsApp() async {
    if (widget.phoneNumber.isEmpty) return;
    setState(() => _isResending = true);
    try {
      await WhatsAppService.sendOtp(
        phone: widget.phoneNumber,
        purpose: 'forgot_password',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ New reset code sent to your WhatsApp!'),
          backgroundColor: Color(0xFF25D366),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'reset_resend_whatsapp',
              e,
              stack: st,
              fallback: 'Could not resend verification code. Please try again.',
            ),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _handleResendEmail() async {
    if (widget.email.isEmpty) {
      setState(() => _errorMessage = 'No email specified to resend link.');
      return;
    }
    setState(() => _isResending = true);
    try {
      await AuthService.sendPasswordResetEmail(widget.email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ New password reset email sent to ${widget.email}'),
          backgroundColor: const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'reset_resend_email',
              e,
              stack: st,
              fallback: 'Could not resend reset email right now. Please try again.',
            ),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isResending = false);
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
        automaticallyImplyLeading: true,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Reset Password',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
          child: Center(
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxWidth: 448),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Text(
                      'Please create a strong password that you don\'t use on any other website.',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF434654),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // WhatsApp / Email notice banner
                  if (widget.isWhatsAppOtp && widget.phoneNumber.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F8EE),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFA3E9B8)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.chat_bubble_rounded, size: 20, color: Color(0xFF25D366)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Reset code sent to WhatsApp:',
                                  style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF555555)),
                                ),
                                Text(
                                  widget.phoneNumber,
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF128C7E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: _isResending ? null : _handleResendWhatsApp,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: _isResending
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : Text(
                                    'Resend',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF25D366),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ] else if (widget.email.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE3F2FD),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF90CAF9)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.mark_email_read_outlined, size: 20, color: Color(0xFF0052CC)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Reset email sent to:',
                                  style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF555555)),
                                ),
                                Text(
                                  widget.email,
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF001F5C),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: _isResending ? null : _handleResendEmail,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: _isResending
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : Text(
                                    'Resend',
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
                    const SizedBox(height: 20),
                  ],

                  // New Password Field
                  Text(
                    'New Password',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _newPasswordController,
                    obscureText: _obscureNewPassword,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      color: const Color(0xFF1B1C1C),
                    ),
                    onChanged: (val) {
                      _calculateStrength(val);
                      if (_errorMessage != null) {
                        setState(() => _errorMessage = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Enter new password',
                      hintStyle: GoogleFonts.poppins(
                        fontSize: 14,
                        color: const Color(0xFF9E9E9E),
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureNewPassword ? Icons.visibility_off : Icons.visibility,
                          color: const Color(0xFFC3C6D6),
                          size: 20,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscureNewPassword = !_obscureNewPassword;
                          });
                        },
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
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
                        borderSide: const BorderSide(color: Color(0xFF0052CC)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Password Strength Indicator Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Password Strength',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF434654),
                        ),
                      ),
                      Text(
                        _strengthLabel,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _strengthColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  // 4 Dynamic Strength Bars
                  Row(
                    children: List.generate(4, (index) {
                      final isFilled = index < _strengthScore;
                      Color barColor = const Color(0xFFE4E2E1); // surface-variant grey
                      if (isFilled) {
                        if (_strengthScore == 1) {
                          barColor = const Color(0xFFBA1A1A); // Red
                        } else if (_strengthScore == 2) {
                          barColor = index == 0 ? const Color(0xFFBA1A1A) : const Color(0xFF0060A8); // Red then blue/orange
                        } else if (_strengthScore == 3) {
                          barColor = const Color(0xFF0060A8); // Blue
                        } else {
                          barColor = const Color(0xFF059669); // Green
                        }
                      }
                      return Expanded(
                        child: Container(
                          margin: EdgeInsets.only(right: index < 3 ? 4 : 0),
                          height: 6,
                          decoration: BoxDecoration(
                            color: barColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 10),

                  // Dynamic Password Criteria Badges
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _strengthCriterionBadge(
                        '6+ Characters',
                        _newPasswordController.text.length >= 6,
                      ),
                      _strengthCriterionBadge(
                        'Uppercase & Lowercase',
                        RegExp(r'[A-Z]').hasMatch(_newPasswordController.text) &&
                            RegExp(r'[a-z]').hasMatch(_newPasswordController.text),
                      ),
                      _strengthCriterionBadge(
                        'Number (0-9)',
                        RegExp(r'[0-9]').hasMatch(_newPasswordController.text),
                      ),
                      _strengthCriterionBadge(
                        'Special Char (!@#)',
                        RegExp(r'[!@#\$%^&*(),.?":{}|<>]').hasMatch(_newPasswordController.text),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Confirm Password Field
                  Text(
                    'Confirm Password',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _confirmPasswordController,
                    obscureText: _obscureConfirmPassword,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      color: const Color(0xFF1B1C1C),
                    ),
                    onChanged: (_) {
                      if (_errorMessage != null) {
                        setState(() => _errorMessage = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Confirm new password',
                      hintStyle: GoogleFonts.poppins(
                        fontSize: 14,
                        color: const Color(0xFF9E9E9E),
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirmPassword ? Icons.visibility_off : Icons.visibility,
                          color: const Color(0xFFC3C6D6),
                          size: 20,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscureConfirmPassword = !_obscureConfirmPassword;
                          });
                        },
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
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
                        borderSide: const BorderSide(color: Color(0xFF0052CC)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Reset Code / Link from email or WhatsApp
                  Text(
                    widget.isWhatsAppOtp
                        ? 'WhatsApp 6-Digit Verification Code'
                        : 'Reset Code or Link (from email)',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _codeController,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      color: const Color(0xFF1B1C1C),
                    ),
                    onChanged: (val) {
                      final extracted = _extractCode(val);
                      if (extracted != val) {
                        _codeController.text = extracted;
                      }
                    },
                    decoration: InputDecoration(
                      hintText: widget.isWhatsAppOtp
                          ? 'Enter 6-digit WhatsApp OTP'
                          : 'Paste code or reset link from email',
                      hintStyle: GoogleFonts.poppins(
                        fontSize: 13,
                        color: const Color(0xFF9E9E9E),
                      ),
                      prefixIcon: Icon(
                        widget.isWhatsAppOtp
                            ? Icons.chat_bubble_outline_rounded
                            : Icons.vpn_key_outlined,
                        size: 20,
                        color: widget.isWhatsAppOtp
                            ? const Color(0xFF25D366)
                            : const Color(0xFF737685),
                      ),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.content_paste, size: 18, color: Color(0xFF0052CC)),
                        tooltip: 'Paste from clipboard',
                        onPressed: () async {
                          final data = await Clipboard.getData(Clipboard.kTextPlain);
                          if (!context.mounted) return;
                          if (data?.text != null && data!.text!.trim().isNotEmpty) {
                            final extracted = _extractCode(data.text!.trim());
                            _codeController.text = extracted;
                            setState(() {});
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('✅ Reset link / code pasted!'),
                                duration: Duration(seconds: 1),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                      filled: true,
                      fillColor: const Color(0xFFF9FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFF0052CC)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.isWhatsAppOtp
                        ? 'Tip: Enter the 6-digit code received on your WhatsApp.'
                        : 'Tip: You can either paste the link from your email here, or tap the link in your email to reset directly.',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: const Color(0xFF737685),
                    ),
                  ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFDAD6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, size: 18, color: Color(0xFF93000A)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF93000A),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 28),

                  // Reset Password Button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _handleResetPassword,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: widget.isWhatsAppOtp
                            ? const Color(0xFF25D366)
                            : const Color(0xFF0052CC),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                        textStyle: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.32,
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : Text(widget.isWhatsAppOtp
                              ? 'Reset Password via WhatsApp'
                              : 'Reset Password'),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Back to Login Link
                  Center(
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                          (route) => false,
                        );
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Back to Login',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF003D9B),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _strengthCriterionBadge(String label, bool met) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: met ? const Color(0xFFE8F5E9) : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: met ? const Color(0xFF059669) : const Color(0xFFE5E7EB),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            met ? Icons.check_circle : Icons.circle_outlined,
            size: 11,
            color: met ? const Color(0xFF059669) : const Color(0xFF9CA3AF),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 10,
              fontWeight: met ? FontWeight.w600 : FontWeight.w400,
              color: met ? const Color(0xFF059669) : const Color(0xFF6B7280),
            ),
          ),
        ],
      ),
    );
  }
}
