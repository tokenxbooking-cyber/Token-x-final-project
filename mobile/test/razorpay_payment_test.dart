import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/globals.dart';
import 'package:mobile/services/razorpay_payment_service.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

void main() {
  group('Razorpay Token-X Gateway Configuration & Options', () {
    test('defaults merchant display name to Token-X', () {
      expect(kRazorpayMerchantName, 'Token-X');
    });

    test('buildCheckoutOptions builds Rs 20 booking payload on Token-X name', () {
      final options = RazorpayPaymentService.buildCheckoutOptions(
        keyId: 'rzp_test_tokenx123',
        amountInRupees: kCustomerTokenFee,
        description: 'Token-X Booking: Doctor OPD',
        paymentType: RazorpayPaymentType.bookingToken,
        orderId: 'order_tokenx_001',
        prefillName: 'Manas Sharma',
        prefillEmail: 'tokenxbooking@gmail.com',
        prefillContact: '916261666547',
      );

      expect(options['key'], 'rzp_test_tokenx123');
      expect(options['amount'], 2000);
      expect(options['currency'], 'INR');
      expect(options['name'], 'Token-X');
      expect(options['order_id'], 'order_tokenx_001');
      expect((options['notes'] as Map)['merchant'], 'Token-X');
      expect((options['notes'] as Map)['payment_type'], 'booking_token');
      expect((options['prefill'] as Map)['name'], 'Manas Sharma');
    });

    test('buildCheckoutOptions builds Rs 99 provider subscription payload on Token-X name', () {
      final options = RazorpayPaymentService.buildCheckoutOptions(
        keyId: 'rzp_test_tokenx123',
        amountInRupees: kProviderAnnualSubscriptionFee,
        description: 'Token-X Provider Annual Plan',
        paymentType: RazorpayPaymentType.providerSubscription,
      );

      expect(options['amount'], 9900);
      expect(options['name'], 'Token-X');
      expect(options.containsKey('order_id'), isFalse);
      expect((options['notes'] as Map)['payment_type'], 'provider_subscription');
    });

    test('buildCheckoutOptions sanitizes prefill contact and omits invalid short numbers', () {
      final valid = RazorpayPaymentService.buildCheckoutOptions(
        keyId: 'rzp_live_UBsFeUb6Am4VbI',
        amountInRupees: kCustomerTokenFee,
        description: 'Token-X Booking',
        paymentType: RazorpayPaymentType.bookingToken,
        prefillContact: '+91 62616-66547',
      );
      expect((valid['prefill'] as Map)['contact'], '+916261666547');

      final invalid = RazorpayPaymentService.buildCheckoutOptions(
        keyId: 'rzp_live_UBsFeUb6Am4VbI',
        amountInRupees: kCustomerTokenFee,
        description: 'Token-X Booking',
        paymentType: RazorpayPaymentType.bookingToken,
        prefillContact: '12345',
      );
      expect(invalid.containsKey('prefill'), isFalse);
    });

    test('friendlyFailureMessage maps Razorpay error codes cleanly without raw leaks', () {
      expect(
        RazorpayPaymentService.friendlyFailureMessage(
          code: Razorpay.PAYMENT_CANCELLED,
          rawMessage: 'Payment cancelled by user',
        ),
        'Payment cancelled. Please try again.',
      );
      expect(
        RazorpayPaymentService.friendlyFailureMessage(
          code: Razorpay.NETWORK_ERROR,
          rawMessage: 'SocketException',
        ),
        'Unable to connect right now. Please check your internet connection and try again.',
      );
      expect(
        RazorpayPaymentService.friendlyFailureMessage(
          code: Razorpay.UNKNOWN_ERROR,
          rawMessage: 'BAD_REQUEST_ERROR: system.failure.payment',
        ),
        'Payment failed. Please try again.',
      );
    });
  });
}
