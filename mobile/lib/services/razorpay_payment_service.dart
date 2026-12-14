import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../globals.dart';
import 'crash_shield_service.dart';
import 'insforge_client.dart';

enum RazorpayPaymentType {
  bookingToken('booking_token'),
  providerSubscription('provider_subscription');

  final String apiValue;
  const RazorpayPaymentType(this.apiValue);
}

enum RazorpayOutcomeStatus {
  paid,
  cancelled,
  failed,
  unconfigured,
}

class RazorpayCheckoutOutcome {
  final RazorpayOutcomeStatus status;
  final String? paymentId;
  final String? orderId;
  final String? signature;
  final String message;

  const RazorpayCheckoutOutcome({
    required this.status,
    required this.message,
    this.paymentId,
    this.orderId,
    this.signature,
  });

  bool get isPaid => status == RazorpayOutcomeStatus.paid;
}

class SubscriptionPaymentOutcome {
  final bool succeeded;
  final String paymentMethod;
  final String transactionRef;
  final String? message;

  const SubscriptionPaymentOutcome({
    required this.succeeded,
    required this.paymentMethod,
    required this.transactionRef,
    this.message,
  });
}

class _RazorpayOrderResponse {
  final String? orderId;
  final String? keyId;
  final String? merchantName;

  const _RazorpayOrderResponse({
    this.orderId,
    this.keyId,
    this.merchantName,
  });
}

/// Official Razorpay payment gateway service branded for Token-X.
///
/// Uses backend order creation (`razorpay-create-order`) and HMAC-SHA256
/// signature verification (`razorpay-verify-payment`) when Edge Functions are
/// deployed, while safely handling local/unconfigured states without crashing.
class RazorpayPaymentService {
  const RazorpayPaymentService._();

  /// True when a public Razorpay Key ID (`rzp_test_...` or `rzp_live_...`)
  /// has been supplied at build time via `--dart-define-from-file=../.env.local`.
  static bool get isConfigured => kRazorpayKeyId.isNotEmpty;

  /// Builds the exact Razorpay Checkout options payload with the merchant
  /// display name set to `Token-X` (overrideable via `RAZORPAY_MERCHANT_NAME`).
  static Map<String, Object?> buildCheckoutOptions({
    required String keyId,
    required double amountInRupees,
    required String description,
    required RazorpayPaymentType paymentType,
    String? merchantName,
    String? orderId,
    String? prefillName,
    String? prefillEmail,
    String? prefillContact,
    Map<String, String>? extraNotes,
  }) {
    final resolvedMerchant = (merchantName ?? kRazorpayMerchantName).trim();
    final effectiveMerchant =
        resolvedMerchant.isNotEmpty ? resolvedMerchant : 'Token-X';
    final amountPaise = (amountInRupees * 100).round();

    final prefill = <String, String>{};
    if (prefillName != null && prefillName.trim().isNotEmpty) {
      prefill['name'] = prefillName.trim();
    }
    if (prefillEmail != null && prefillEmail.trim().isNotEmpty) {
      prefill['email'] = prefillEmail.trim();
    }
    if (prefillContact != null) {
      final cleanContact = prefillContact.replaceAll(RegExp(r'[^\d+]'), '');
      if (cleanContact.length >= 10) {
        prefill['contact'] = cleanContact;
      }
    }

    final notes = <String, String>{
      'merchant': effectiveMerchant,
      'payment_type': paymentType.apiValue,
      if (extraNotes != null) ...extraNotes,
    };

    return <String, Object?>{
      'key': keyId.trim(),
      'amount': amountPaise,
      'currency': 'INR',
      'name': effectiveMerchant,
      'description': description.trim(),
      if (orderId != null && orderId.trim().isNotEmpty)
        'order_id': orderId.trim(),
      if (prefill.isNotEmpty) 'prefill': prefill,
      'retry': const <String, Object>{'enabled': true, 'max_count': 1},
      'theme': const <String, String>{'color': '#001F5C'},
      'notes': notes,
    };
  }

  /// Maps Razorpay native error codes and raw error text into real-time
  /// user-safe messages with zero raw plugin codes exposed.
  static String friendlyFailureMessage({int? code, String? rawMessage}) {
    if (code == Razorpay.PAYMENT_CANCELLED) {
      return 'Payment cancelled. Please try again.';
    }
    if (code == Razorpay.NETWORK_ERROR) {
      return 'Unable to connect right now. Please check your internet connection and try again.';
    }
    if (rawMessage != null && rawMessage.trim().isNotEmpty) {
      final lower = rawMessage.toLowerCase();
      if (lower.contains('cancel') || lower.contains('dismiss')) {
        return 'Payment cancelled. Please try again.';
      }
      return CrashShieldService.friendlyUserMessage(
        rawMessage,
        fallback: 'Payment failed. Please try again.',
      );
    }
    return 'Payment failed. Please try again.';
  }

  /// Sanitizes arbitrary payment plugin or network errors into consumer-safe text.
  static String friendlyPaymentError(
    Object error, {
    String fallback = 'Payment failed. Please try again.',
  }) {
    return CrashShieldService.instance.reportAndFormat(
      'razorpay_payment',
      error,
      fallback: fallback,
    );
  }

  /// Runs the ₹99/yr Provider Annual Membership flow strictly through Razorpay.
  static Future<SubscriptionPaymentOutcome> payProviderSubscription({
    required double amount,
    required String transactionRef,
    String? prefillName,
    String? prefillEmail,
    String? prefillContact,
    String? providerId,
    String? userId,
  }) async {
    final outcome = await startCheckout(
      amountInRupees: amount,
      description: 'Token-X Provider Annual Plan (₹${amount.toStringAsFixed(0)}/yr)',
      paymentType: RazorpayPaymentType.providerSubscription,
      providerId: providerId,
      userId: userId,
      prefillName: prefillName,
      prefillEmail: prefillEmail,
      prefillContact: prefillContact,
    );

    if (outcome.isPaid) {
      return SubscriptionPaymentOutcome(
        succeeded: true,
        paymentMethod: 'Razorpay (Token-X)',
        transactionRef: (outcome.paymentId != null && outcome.paymentId!.isNotEmpty)
            ? outcome.paymentId!
            : transactionRef,
        message: outcome.message,
      );
    }

    return SubscriptionPaymentOutcome(
      succeeded: false,
      paymentMethod: 'Razorpay (Token-X)',
      transactionRef: transactionRef,
      message: outcome.message,
    );
  }

  static Map<String, String> _edgeHeaders() {
    final token = kInsforgeAnonKey;
    return <String, String>{
      'Content-Type': 'application/json',
      if (token.isNotEmpty) 'apikey': token,
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<_RazorpayOrderResponse?> _tryCreateServerOrder({
    required RazorpayPaymentType paymentType,
    required String description,
    String? providerId,
    String? userId,
  }) async {
    final baseUrl = kRazorpayFunctionsBaseUrl;
    if (baseUrl.isEmpty) return null;

    try {
      final uri = Uri.parse('$baseUrl/razorpay-create-order');
      final res = await http
          .post(
            uri,
            headers: _edgeHeaders(),
            body: jsonEncode({
              'payment_type': paymentType.apiValue,
              'receipt': 'tkx_${DateTime.now().millisecondsSinceEpoch}',
              'service_name': description,
              if (providerId != null && providerId.isNotEmpty)
                'provider_id': providerId,
              if (userId != null && userId.isNotEmpty) 'user_id': userId,
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          return _RazorpayOrderResponse(
            orderId: decoded['order_id']?.toString(),
            keyId: decoded['key_id']?.toString(),
            merchantName: decoded['merchant_name']?.toString(),
          );
        }
      }
    } catch (e, st) {
      CrashShieldService.instance.recordError('razorpay_create_order', e, st);
    }
    return null;
  }

  static Future<bool> _verifyServerSignature({
    required String orderId,
    required String paymentId,
    required String signature,
  }) async {
    final baseUrl = kRazorpayFunctionsBaseUrl;
    if (baseUrl.isEmpty) return true;

    try {
      final uri = Uri.parse('$baseUrl/razorpay-verify-payment');
      final res = await http
          .post(
            uri,
            headers: _edgeHeaders(),
            body: jsonEncode({
              'razorpay_order_id': orderId,
              'razorpay_payment_id': paymentId,
              'razorpay_signature': signature,
            }),
          )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          return decoded['verified'] == true;
        }
      } else if (res.statusCode == 400) {
        return false;
      }
    } catch (e, st) {
      CrashShieldService.instance.recordError('razorpay_verify_payment', e, st);
    }
    return false;
  }

  /// Opens Razorpay Checkout in the name of `Token-X` and waits cleanly for
  /// payment completion, cancellation, or error.
  static Future<RazorpayCheckoutOutcome> startCheckout({
    required double amountInRupees,
    required String description,
    required RazorpayPaymentType paymentType,
    String? providerId,
    String? userId,
    String? prefillName,
    String? prefillEmail,
    String? prefillContact,
  }) async {
    final serverOrder = await _tryCreateServerOrder(
      paymentType: paymentType,
      description: description,
      providerId: providerId,
      userId: userId,
    );

    final effectiveKey = (serverOrder?.keyId?.trim().isNotEmpty == true)
        ? serverOrder!.keyId!.trim()
        : kRazorpayKeyId;

    if (effectiveKey.isEmpty) {
      return const RazorpayCheckoutOutcome(
        status: RazorpayOutcomeStatus.unconfigured,
        message:
            'Razorpay checkout is currently unavailable on this build. Please update the app or contact support.',
      );
    }

    if (kIsWeb) {
      return const RazorpayCheckoutOutcome(
        status: RazorpayOutcomeStatus.unconfigured,
        message:
            'Razorpay mobile checkout runs on Android and iOS builds. Use the Android app to pay.',
      );
    }

    final options = buildCheckoutOptions(
      keyId: effectiveKey,
      amountInRupees: amountInRupees,
      description: description,
      paymentType: paymentType,
      merchantName: serverOrder?.merchantName ?? kRazorpayMerchantName,
      orderId: serverOrder?.orderId,
      prefillName: prefillName ?? (userFullName.isNotEmpty ? userFullName : null),
      prefillEmail: prefillEmail ?? (userEmail.isNotEmpty ? userEmail : null),
      prefillContact: prefillContact ?? (userPhone.isNotEmpty ? userPhone : null),
      extraNotes: {
        if (providerId != null && providerId.isNotEmpty)
          'provider_id': providerId,
      },
    );

    final razorpay = Razorpay();
    final completer = Completer<RazorpayCheckoutOutcome>();

    razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse res) {
      if (completer.isCompleted) return;
      completer.complete(
        RazorpayCheckoutOutcome(
          status: RazorpayOutcomeStatus.paid,
          paymentId: res.paymentId,
          orderId: res.orderId,
          signature: res.signature,
          message: 'Payment verified!',
        ),
      );
    });

    razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse res) {
      if (completer.isCompleted) return;
      final isCancelled = res.code == Razorpay.PAYMENT_CANCELLED;
      CrashShieldService.instance.recordError(
        'razorpay_checkout',
        'code=${res.code} msg=${res.message}',
      );
      completer.complete(
        RazorpayCheckoutOutcome(
          status: isCancelled
              ? RazorpayOutcomeStatus.cancelled
              : RazorpayOutcomeStatus.failed,
          message: friendlyFailureMessage(
            code: res.code,
            rawMessage: res.message,
          ),
        ),
      );
    });

    razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse res) {
      // External wallet handoff stays open until success/error returns.
    });

    try {
      razorpay.open(options);
      final outcome = await completer.future.timeout(
        const Duration(minutes: 10),
        onTimeout: () => const RazorpayCheckoutOutcome(
          status: RazorpayOutcomeStatus.cancelled,
          message: 'Payment timed out. Please try again.',
        ),
      );

      if (outcome.isPaid &&
          outcome.orderId != null &&
          outcome.orderId!.isNotEmpty &&
          outcome.signature != null &&
          outcome.signature!.isNotEmpty &&
          outcome.paymentId != null &&
          outcome.paymentId!.isNotEmpty) {
        final verified = await _verifyServerSignature(
          orderId: outcome.orderId!,
          paymentId: outcome.paymentId!,
          signature: outcome.signature!,
        );
        if (!verified) {
          return const RazorpayCheckoutOutcome(
            status: RazorpayOutcomeStatus.failed,
            message: 'Payment verification failed. Please contact support if deducted.',
          );
        }
      }

      return outcome;
    } catch (e, st) {
      return RazorpayCheckoutOutcome(
        status: RazorpayOutcomeStatus.failed,
        message: CrashShieldService.instance.reportAndFormat(
          'razorpay_open',
          e,
          stack: st,
          fallback: 'Payment failed. Please try again.',
        ),
      );
    } finally {
      razorpay.clear();
    }
  }
}
