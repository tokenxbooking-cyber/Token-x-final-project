import 'package:flutter/material.dart';
import 'package:flutter_upi_india/flutter_upi_india.dart';
import 'package:google_fonts/google_fonts.dart';

import '../globals.dart';
import 'crash_shield_service.dart';
import 'env_config.dart';
import 'razorpay_payment_service.dart';

class ProviderPaymentOutcome {
  final bool succeeded;
  final bool usedFallback;
  final String paymentMethod;
  final String transactionRef;
  final String? message;

  const ProviderPaymentOutcome({
    required this.succeeded,
    required this.paymentMethod,
    required this.transactionRef,
    this.usedFallback = false,
    this.message,
  });
}

/// Shared helper for TokenX verified merchant UPI payments across
/// customer booking tokens (Rs 20) and provider subscriptions (Rs 99/yr).
class TokenXUpiService {
  const TokenXUpiService._();

  /// Shared checkout flow for the ₹99/yr Provider Annual Membership.
  /// Launches Razorpay Checkout (under `Token-X`) when configured, otherwise
  /// falls back cleanly to installed UPI apps or dev/emulator fallback.
  static Future<ProviderPaymentOutcome> payProviderSubscription(
    BuildContext context, {
    required double amount,
    required String transactionRef,
    String? prefillName,
    String? prefillEmail,
    String? prefillContact,
  }) async {
    if (RazorpayPaymentService.isConfigured ||
        EnvConfig.razorpayFunctionsBaseUrl.trim().isNotEmpty) {
      final rzOutcome = await RazorpayPaymentService.startCheckout(
        amountInRupees: amount,
        description: 'Token-X Provider Annual Plan (₹${amount.toStringAsFixed(0)}/yr)',
        paymentType: RazorpayPaymentType.providerSubscription,
        prefillName: prefillName,
        prefillEmail: prefillEmail,
        prefillContact: prefillContact,
      );

      if (rzOutcome.status != RazorpayOutcomeStatus.unconfigured) {
        if (rzOutcome.isPaid) {
          return ProviderPaymentOutcome(
            succeeded: true,
            paymentMethod: 'Razorpay (Token-X)',
            transactionRef: rzOutcome.paymentId ?? transactionRef,
            message: rzOutcome.message,
          );
        }
        return ProviderPaymentOutcome(
          succeeded: false,
          paymentMethod: 'Razorpay (Token-X)',
          transactionRef: transactionRef,
          message: rzOutcome.message,
        );
      }
    }

    try {
      final apps = await loadInstalledUpiApps();
      if (apps.isNotEmpty) {
        if (!context.mounted) {
          return ProviderPaymentOutcome(
            succeeded: false,
            paymentMethod: 'Token-X UPI',
            transactionRef: transactionRef,
          );
        }
        final chosenApp = await pickUpiApp(
          context,
          apps: apps,
          amount: amount,
          title: 'Pay ₹${amount.toStringAsFixed(0)}/yr via UPI',
        );
        if (chosenApp == null) {
          return ProviderPaymentOutcome(
            succeeded: false,
            paymentMethod: 'Token-X UPI',
            transactionRef: transactionRef,
            message: 'Membership payment cancelled. Please try again.',
          );
        }

        final response = await initiateMerchantTransaction(
          app: chosenApp.upiApplication,
          transactionRef: transactionRef,
          amount: amount,
          transactionNote: 'Token-X Provider Annual Plan',
        );
        if (isTransactionSuccessful(response.status)) {
          return ProviderPaymentOutcome(
            succeeded: true,
            paymentMethod: 'TokenX Pay',
            transactionRef: response.txnId?.isNotEmpty == true
                ? response.txnId!
                : transactionRef,
          );
        }
        return ProviderPaymentOutcome(
          succeeded: false,
          paymentMethod: 'TokenX Pay',
          transactionRef: transactionRef,
          message: friendlyPaymentStatusMessage(
            response.status,
            label: 'Membership payment',
          ),
        );
      }

      // Fallback confirmation for devices without native UPI apps (e.g. emulator)
      return ProviderPaymentOutcome(
        succeeded: true,
        usedFallback: true,
        paymentMethod: 'TokenX Pay',
        transactionRef: transactionRef,
      );
    } catch (e) {
      return ProviderPaymentOutcome(
        succeeded: false,
        paymentMethod: 'TokenX Pay',
        transactionRef: transactionRef,
        message: friendlyPaymentError(
          e,
          fallback: 'Membership payment failed. Please try again.',
        ),
      );
    }
  }

  /// Returns true when the UPI app confirmed success or submitted status.
  static bool isTransactionSuccessful(UpiTransactionStatus? status) {
    return status == UpiTransactionStatus.success ||
        status == UpiTransactionStatus.submitted;
  }

  /// Maps native [UpiTransactionStatus] enum values into clean, real-time
  /// user-facing text so enum identifiers never leak into UI messages.
  static String friendlyPaymentStatusMessage(
    UpiTransactionStatus? status, {
    String label = 'Payment',
  }) {
    switch (status) {
      case UpiTransactionStatus.success:
        return '$label successful.';
      case UpiTransactionStatus.submitted:
        return '$label submitted for processing.';
      case UpiTransactionStatus.failure:
        return '$label failed. Please try again.';
      case UpiTransactionStatus.failedToLaunch:
        return 'Could not open the selected UPI app. Please try another UPI app.';
      case UpiTransactionStatus.launched:
        return '$label opened in your UPI app.';
      case null:
        return '$label cancelled. Please try again.';
    }
  }

  /// Formats any UPI plugin or network exception into a real-time message
  /// while logging sanitized details to CrashShield.
  static String friendlyPaymentError(
    Object error, {
    String fallback = 'Payment failed. Please try again.',
  }) {
    return CrashShieldService.instance.reportAndFormat(
      'upi_payment',
      error,
      fallback: fallback,
    );
  }

  /// Discovers all installed UPI payment apps on the device.
  static Future<List<ApplicationMeta>> loadInstalledUpiApps() {
    return UpiPay.getInstalledUpiApplications(
      statusType: UpiApplicationDiscoveryAppStatusType.all,
    );
  }

  /// Launches a UPI intent directed to TokenX's verified merchant VPA
  /// (`kTokenxUpiId` / `kTokenxUpiName`).
  static Future<UpiTransactionResponse> initiateMerchantTransaction({
    required UpiApplication app,
    required String transactionRef,
    required double amount,
    required String transactionNote,
  }) {
    final merchantCode = kTokenxUpiMerchantCode.trim();
    return UpiPay.initiateTransaction(
      app: app,
      receiverUpiAddress: kTokenxUpiId,
      receiverName: kTokenxUpiName,
      transactionRef: transactionRef,
      amount: amount.toStringAsFixed(2),
      merchantCode: merchantCode.isNotEmpty ? merchantCode : null,
      transactionNote: transactionNote,
    );
  }

  /// Resolves the UPI app to pay with. If multiple UPI apps are installed,
  /// prompts the user to select their preferred app in a bottom sheet.
  static Future<ApplicationMeta?> pickUpiApp(
    BuildContext context, {
    required List<ApplicationMeta> apps,
    required double amount,
    String title = 'Select UPI App to Pay',
  }) async {
    if (apps.isEmpty) return null;
    if (apps.length == 1) return apps.first;

    return showModalBottomSheet<ApplicationMeta>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1B1C1C),
                          ),
                        ),
                        Text(
                          'Paying ₹${amount.toStringAsFixed(0)} to $kTokenxUpiName ($kTokenxUpiId)',
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: const Color(0xFF737685),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Color(0xFF737685)),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: apps.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: Color(0xFFF0EDED)),
                  itemBuilder: (_, index) {
                    final appMeta = apps[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: appMeta.iconImage(40),
                        ),
                      ),
                      title: Text(
                        appMeta.upiApplication.getAppName(),
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1B1C1C),
                        ),
                      ),
                      trailing: const Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 14,
                        color: Color(0xFF0052CC),
                      ),
                      onTap: () => Navigator.pop(ctx, appMeta),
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
}
