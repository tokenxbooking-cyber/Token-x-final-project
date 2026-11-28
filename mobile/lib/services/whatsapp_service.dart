import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'crash_shield_service.dart';
import 'env_config.dart';

/// WhatsAppService integrates with WasenderAPI to send OTP codes,
/// welcome greetings, and forgot-password reset codes directly to
/// user WhatsApp numbers.
class WhatsAppService {
  static const String apiKey = EnvConfig.wasenderApiKey;
  static const String apiUrl = 'https://wasenderapi.com/api/send-message';

  // Standard User-Agent to prevent Cloudflare edge blocking (HTTP 1010)
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

  // In-memory cache for recent OTPs
  static final Map<String, _PendingOtp> _otpCache = {};

  /// Normalizes any input phone number to the WasenderAPI format: "+91 7772084653"
  static String normalizePhoneNumber(String raw) {
    String clean = raw.trim().replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (clean.isEmpty) return '';

    // If starts with +, strip + temporarily to inspect digits
    if (clean.startsWith('+')) {
      clean = clean.substring(1);
    }

    // If starts with 0 (e.g. 09876543210), strip 0
    if (clean.startsWith('0') && clean.length == 11) {
      clean = clean.substring(1);
    }

    // If 10 digits, it's an Indian mobile number
    if (clean.length == 10) {
      return '+91 $clean';
    }

    // If 12 digits starting with 91
    if (clean.length == 12 && clean.startsWith('91')) {
      final local = clean.substring(2);
      return '+91 $local';
    }

    // If international number with other country code, format as +CC XXXXXXXX
    if (clean.length > 10) {
      final cc = clean.substring(0, clean.length - 10);
      final rest = clean.substring(clean.length - 10);
      return '+$cc $rest';
    }

    return '+$clean';
  }

  /// Sends a raw WhatsApp message via WasenderAPI
  static Future<bool> sendMessage({
    required String phone,
    required String message,
  }) async {
    if (apiKey.isEmpty) {
      CrashShieldService.instance.recordError(
        'whatsapp_config',
        'WASENDER_API_KEY is not configured',
      );
      return false;
    }

    final formattedPhone = normalizePhoneNumber(phone);
    if (formattedPhone.isEmpty) {
      debugPrint('[WhatsAppService] Error: phone number is empty.');
      return false;
    }

    final headers = <String, String>{
      'Authorization': 'Bearer $apiKey',
      'Content-Type': 'application/json',
      'User-Agent': _userAgent,
    };

    final body = jsonEncode({
      'to': formattedPhone,
      'text': message,
    });

    try {
      if (kDebugMode) {
        debugPrint('[WhatsAppService] Sending WhatsApp message');
      }
      final response = await http
          .post(
            Uri.parse(apiUrl),
            headers: headers,
            body: body,
          )
          .timeout(const Duration(seconds: 12));

      if (kDebugMode) {
        debugPrint('[WhatsAppService] Response code: ${response.statusCode}');
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['success'] == true) {
          return true;
        }
        // Some responses return success inside data
        return true;
      } else {
        CrashShieldService.instance.recordError(
          'whatsapp_http',
          'HTTP ${response.statusCode}',
        );
        return false;
      }
    } catch (e, st) {
      CrashShieldService.instance.recordError('whatsapp_send', e, st);
      return false;
    }
  }

  /// Generates and sends a 6-digit OTP code to the given WhatsApp number.
  /// Purpose can be: 'login', 'register', or 'forgot_password'.
  static Future<String> sendOtp({
    required String phone,
    String purpose = 'login',
  }) async {
    final formattedPhone = normalizePhoneNumber(phone);
    if (formattedPhone.isEmpty) {
      throw Exception('Please enter a valid phone number.');
    }

    // Generate cryptographically secure 6-digit OTP
    final random = Random.secure();
    final otp = (100000 + random.nextInt(900000)).toString();

    // 5 minutes expiry
    final expiresAt = DateTime.now().add(const Duration(minutes: 5));

    // Store in memory cache
    _otpCache[formattedPhone] = _PendingOtp(
      code: otp,
      expiresAt: expiresAt,
      purpose: purpose,
    );

    // Persist to SharedPreferences for resilience across app pause/resume
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('wa_otp_code_$formattedPhone', otp);
      await prefs.setInt('wa_otp_exp_$formattedPhone', expiresAt.millisecondsSinceEpoch);
      await prefs.setString('wa_otp_purpose_$formattedPhone', purpose);
    } catch (_) {}

    // Prepare message template
    String text;
    switch (purpose) {
      case 'register':
        text = '🚀 *Welcome to Token-X!*\n\n'
            'Your registration OTP is: *$otp*\n\n'
            'Valid for 5 minutes. Enter this code to verify your WhatsApp account.\n\n'
            '— Team Token-X';
        break;
      case 'forgot_password':
        text = '🔑 *Token-X Password Reset*\n\n'
            'Your password reset verification code is: *$otp*\n\n'
            'Valid for 5 minutes. If you did not request a password reset, please ignore this message.\n\n'
            '— Team Token-X';
        break;
      case 'login':
      default:
        text = '🔐 *Token-X Verification Code*\n\n'
            'Your login code is: *$otp*\n\n'
            'Valid for 5 minutes. Please do not share this OTP with anyone.\n\n'
            '— Team Token-X';
        break;
    }

    final sent = await sendMessage(phone: formattedPhone, message: text);
    if (!sent) {
      throw Exception('Failed to send WhatsApp verification code. Please verify your phone number and try again.');
    }

    return otp;
  }

  /// Verifies the entered OTP for the given phone number.
  static Future<bool> verifyOtp({
    required String phone,
    required String code,
  }) async {
    final formattedPhone = normalizePhoneNumber(phone);
    final cleanCode = code.trim();

    if (cleanCode.length != 6) {
      throw Exception('Please enter a valid 6-digit code.');
    }

    // Check in-memory cache first
    _PendingOtp? pending = _otpCache[formattedPhone];

    // If not in memory, restore from SharedPreferences
    if (pending == null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final storedCode = prefs.getString('wa_otp_code_$formattedPhone');
        final storedExp = prefs.getInt('wa_otp_exp_$formattedPhone');
        final storedPurpose = prefs.getString('wa_otp_purpose_$formattedPhone') ?? 'login';

        if (storedCode != null && storedExp != null) {
          pending = _PendingOtp(
            code: storedCode,
            expiresAt: DateTime.fromMillisecondsSinceEpoch(storedExp),
            purpose: storedPurpose,
          );
        }
      } catch (_) {}
    }

    if (pending == null) {
      throw Exception('No verification code found for $formattedPhone. Please request a new code.');
    }

    if (DateTime.now().isAfter(pending.expiresAt)) {
      _otpCache.remove(formattedPhone);
      throw Exception('Verification code has expired. Please request a new code.');
    }

    if (pending.code != cleanCode) {
      throw Exception('Incorrect verification code. Please check and try again.');
    }

    // OTP is valid! Clear stored code to prevent reuse
    _otpCache.remove(formattedPhone);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('wa_otp_code_$formattedPhone');
      await prefs.remove('wa_otp_exp_$formattedPhone');
      await prefs.remove('wa_otp_purpose_$formattedPhone');
    } catch (_) {}

    return true;
  }

  /// Sends a welcome message to a newly registered user (Customer or Service Provider)
  static Future<bool> sendWelcomeMessage({
    required String phone,
    required String name,
    required String role,
  }) async {
    final formattedPhone = normalizePhoneNumber(phone);
    if (formattedPhone.isEmpty) return false;

    final displayName = name.trim().isNotEmpty ? name.trim() : 'there';
    String message;

    if (role == 'Individual Service Provider' || role.toLowerCase().contains('provider')) {
      message = '🌟 *Welcome to Token-X Partner, $displayName!* 💼\n\n'
          'Your service provider profile has been successfully set up.\n\n'
          'Here is what you can do right now:\n'
          '• Manage real-time queue tokens for your customers\n'
          '• Set your working hours & weekly days off\n'
          '• Track your daily earnings and settlements\n\n'
          'We\'re excited to help your business grow!\n'
          '— Team Token-X 🚀';
    } else {
      message = '🎉 *Welcome to Token-X, $displayName!* 🚀\n\n'
          'Your customer account is now ready.\n\n'
          'You can now:\n'
          '• Discover top-rated doctors, clinics, and salons\n'
          '• Book instant appointments without physical lines\n'
          '• Track live queue tokens in real-time\n\n'
          'Thank you for joining Token-X!\n'
          '— Team Token-X';
    }

    return await sendMessage(phone: formattedPhone, message: message);
  }
}

class _PendingOtp {
  final String code;
  final DateTime expiresAt;
  final String purpose;

  _PendingOtp({
    required this.code,
    required this.expiresAt,
    required this.purpose,
  });
}
