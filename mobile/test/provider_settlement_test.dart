import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/globals.dart';

double getBookingProviderAmount(
  Map<String, dynamic> b, {
  double? providerHourlyRate,
}) {
  final explicitSettled = (b['provider_settled_amount'] as num?)?.toDouble();
  if (explicitSettled != null && explicitSettled > 0) return explicitSettled;

  final totalAmt = (b['total_amount'] as num?)?.toDouble();
  // Amounts <= 20 were customer TokenX booking fees from test runs, not provider fee!
  if (totalAmt != null && totalAmt > 20.0) return totalAmt;

  final rate = providerHourlyRate ?? 500.0;
  if (rate > 20.0) return rate;

  return 500.0;
}

void main() {
  group('Provider Settlement & Customer Payment Logic Tests', () {
    test('TokenX booking fee (₹20) is never shown as provider settlement', () {
      final bookingWithTokenFee = {
        'id': 'booking-1',
        'token_number': 1,
        'fee_paid': 20.0,
        'total_amount': 20.0,
        'status': 'upcoming',
      };

      final amt = getBookingProviderAmount(
        bookingWithTokenFee,
        providerHourlyRate: 500.0,
      );

      // Must be provider's service fee (₹500), NOT ₹20
      expect(amt, 500.0);
    });

    test('Old test booking with ₹11 is filtered out in favor of provider rate', () {
      final oldTestBooking = {
        'id': 'booking-legacy',
        'token_number': 1,
        'fee_paid': 11.0,
        'total_amount': 11.0,
        'status': 'upcoming',
      };

      final amt = getBookingProviderAmount(
        oldTestBooking,
        providerHourlyRate: 500.0,
      );

      // Must be ₹500, not ₹11
      expect(amt, 500.0);
    });

    test('Explicit customer settled amount (e.g. ₹600) is respected', () {
      final settledBooking = {
        'id': 'booking-2',
        'token_number': 2,
        'fee_paid': 20.0, // Token fee paid on app
        'total_amount': 600.0, // Settled directly with provider
        'status': 'completed',
      };

      final amt = getBookingProviderAmount(
        settledBooking,
        providerHourlyRate: 500.0,
      );

      expect(amt, 600.0);
    });

    test('Platform config constants are properly set', () {
      expect(kCustomerTokenFee, 20.0);
      expect(kProviderAnnualSubscriptionFee, 99.0);
      expect(kProviderSubscriptionDurationDays, 365);
      expect(kProviderMonthlySubscriptionFee, 99.0);
      expect(providerMembershipPlanPrice, 99.0);
      expect(kTokenxUpiId, 'q533885478@ybl');
      expect(kTokenxUpiName, 'Token x online');
    });
  });
}

