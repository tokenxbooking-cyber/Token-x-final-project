import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../globals.dart';

/// Stateful modal bottom sheet for Provider Membership activation / renewal.
///
/// Keeping [_promoCtrl] and promo validation state inside a real [State]
/// prevents `showModalBottomSheet` rebuilds (such as soft-keyboard dismissal
/// changing `MediaQuery.viewInsets.bottom`) from wiping an applied promo code.
class ProviderMembershipSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData headerIcon;
  final Color headerIconColor;
  final String? warningMessage;
  final String? activeStatusMessage;
  final List<String> features;
  final String? paymentInfoText;
  final String payButtonLabel;
  final String Function(int appliedDays) promoButtonLabelBuilder;
  final bool showDraftLaterButton;
  final bool showCancelButton;
  final void Function(String code, int durationDays) onActivatePromo;
  final VoidCallback onPayRazorpay;
  final VoidCallback? onDraftLater;

  const ProviderMembershipSheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.headerIcon,
    required this.headerIconColor,
    this.warningMessage,
    this.activeStatusMessage,
    this.features = const [],
    this.paymentInfoText,
    required this.payButtonLabel,
    required this.promoButtonLabelBuilder,
    this.showDraftLaterButton = false,
    this.showCancelButton = false,
    required this.onActivatePromo,
    required this.onPayRazorpay,
    this.onDraftLater,
  });

  @override
  State<ProviderMembershipSheet> createState() =>
      _ProviderMembershipSheetState();
}

class _ProviderMembershipSheetState extends State<ProviderMembershipSheet> {
  final TextEditingController _promoCtrl = TextEditingController();
  bool _isPromoApplied = false;
  String? _appliedPromoCode;
  int _appliedPromoDays = 0;
  String? _promoError;

  @override
  void dispose() {
    _promoCtrl.dispose();
    super.dispose();
  }

  void _applyPromo() {
    final raw = _promoCtrl.text;
    final days = resolveProviderPromoDurationDays(raw);
    if (days != null) {
      setState(() {
        _isPromoApplied = true;
        _appliedPromoCode = raw;
        _appliedPromoDays = days;
        _promoError = null;
      });
      FocusScope.of(context).unfocus();
    } else {
      setState(() {
        _isPromoApplied = false;
        _appliedPromoCode = null;
        _appliedPromoDays = 0;
        _promoError = promoValidationErrorMessage(raw);
      });
    }
  }

  void _removePromo() {
    setState(() {
      _isPromoApplied = false;
      _appliedPromoCode = null;
      _appliedPromoDays = 0;
      _promoCtrl.clear();
      _promoError = null;
    });
  }

  void _handlePrimaryAction() {
    if (_isPromoApplied && _appliedPromoCode != null) {
      final code = _appliedPromoCode!;
      final days = _appliedPromoDays > 0
          ? _appliedPromoDays
          : kProviderSubscriptionDurationDays;
      Navigator.pop(context);
      widget.onActivatePromo(code, days);
      return;
    }

    final raw = _promoCtrl.text;
    if (raw.isNotEmpty) {
      final days = resolveProviderPromoDurationDays(raw);
      if (days != null) {
        Navigator.pop(context);
        widget.onActivatePromo(raw, days);
        return;
      }
      setState(() {
        _promoError = promoValidationErrorMessage(raw);
      });
      return;
    }

    Navigator.pop(context);
    widget.onPayRazorpay();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: widget.headerIconColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      widget.headerIcon,
                      color: widget.headerIconColor,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _isPromoApplied && _appliedPromoCode != null
                              ? 'Promo $_appliedPromoCode applied · ${promoDurationLabel(_appliedPromoDays)}'
                              : widget.subtitle,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: _isPromoApplied
                                ? const Color(0xFF059669)
                                : const Color(0xFF737685),
                            fontWeight: _isPromoApplied
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isPromoApplied)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '₹${kProviderAnnualSubscriptionFee.toInt()}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.grey,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        Text(
                          _appliedPromoDays >= 365
                              ? 'FREE / 1 Yr'
                              : 'FREE / 1 Mo',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF059669),
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      '₹${kProviderAnnualSubscriptionFee.toInt()}/yr',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF001F5C),
                      ),
                    ),
                ],
              ),
              if (widget.activeStatusMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle,
                        color: Color(0xFF059669),
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.activeStatusMessage!,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: const Color(0xFF065F46),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (widget.warningMessage != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Text(
                    widget.warningMessage!,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: const Color(0xFF991B1B),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              // Promo Code Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isPromoApplied
                        ? const Color(0xFF10B981)
                        : const Color(0xFFE5E7EB),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.discount_outlined,
                          size: 16,
                          color: Color(0xFF001F5C),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Have a Promo Code?',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1F2937),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_isPromoApplied && _appliedPromoCode != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF6EE7B7)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle,
                              color: Color(0xFF059669),
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Promo $_appliedPromoCode applied! ${promoDurationLabel(_appliedPromoDays)}.',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF065F46),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove promo code',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: _removePromo,
                              icon: const Icon(
                                Icons.close,
                                size: 16,
                                color: Color(0xFF065F46),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 40,
                              child: TextField(
                                controller: _promoCtrl,
                                keyboardType: TextInputType.text,
                                autocorrect: false,
                                textCapitalization:
                                    TextCapitalization.characters,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _applyPromo(),
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.0,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Enter promo code (CAPS, no spaces)',
                                  hintStyle: GoogleFonts.poppins(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.normal,
                                    color: Colors.grey[400],
                                    letterSpacing: 0,
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFD1D5DB),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(
                                      color: Color(0xFF001F5C),
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 40,
                            child: ElevatedButton(
                              onPressed: _applyPromo,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF001F5C),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                elevation: 0,
                              ),
                              child: Text(
                                'Apply',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_promoError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _promoError!,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: const Color(0xFFDC2626),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              if (widget.features.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F6FA),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < widget.features.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 5),
                              child: Icon(
                                Icons.circle,
                                size: 8,
                                color: Color(0xFF059669),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.features[i],
                                style: GoogleFonts.poppins(
                                  fontSize: 12.5,
                                  color: const Color(0xFF1B1C1C),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (!_isPromoApplied && widget.paymentInfoText != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: Color(0xFF1D4ED8),
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.paymentInfoText!,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: const Color(0xFF1E40AF),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _handlePrimaryAction,
                  icon: Icon(
                    _isPromoApplied ? Icons.card_membership : Icons.payment,
                    color: Colors.white,
                  ),
                  label: Text(
                    _isPromoApplied
                        ? widget.promoButtonLabelBuilder(_appliedPromoDays)
                        : widget.payButtonLabel,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isPromoApplied
                        ? const Color(0xFF059669)
                        : const Color(0xFF001F5C),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              if (widget.showDraftLaterButton && widget.onDraftLater != null) ...[
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onDraftLater!();
                    },
                    child: Text(
                      'Save as Draft & Pay Later',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFF737685),
                      ),
                    ),
                  ),
                ),
              ] else if (widget.showCancelButton) ...[
                const SizedBox(height: 6),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Cancel',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFF737685),
                      ),
                    ),
                  ),
                ),
              ] else
                const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}
