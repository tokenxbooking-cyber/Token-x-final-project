import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const List<String> _kMembershipMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatMembershipDate(DateTime date) {
  final local = date.toLocal();
  return '${local.day.toString().padLeft(2, '0')} ${_kMembershipMonths[local.month - 1]} ${local.year}';
}

String formatMembershipDateTime(DateTime date) {
  final local = date.toLocal();
  final hour24 = local.hour;
  final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
  final amPm = hour24 >= 12 ? 'PM' : 'AM';
  final min = local.minute.toString().padLeft(2, '0');
  return '${formatMembershipDate(local)} · ${hour12.toString().padLeft(2, '0')}:$min $amPm';
}

/// Hero dark-navy & gold card representing the Provider Annual Membership.
/// Shared between Profile > Financials and the dedicated Membership Details screen.
class ProviderMembershipCard extends StatelessWidget {
  final bool isActive;
  final String planName;
  final double annualFee;
  final DateTime? expiryDate;
  final VoidCallback? onTapCard;
  final VoidCallback? onManageOrRenew;
  final VoidCallback? onMore;
  final bool showActions;
  final EdgeInsetsGeometry margin;

  const ProviderMembershipCard({
    super.key,
    required this.isActive,
    required this.planName,
    required this.annualFee,
    required this.expiryDate,
    this.onTapCard,
    this.onManageOrRenew,
    this.onMore,
    this.showActions = true,
    this.margin = EdgeInsets.zero,
  });

  bool get _isExpired => !isActive && expiryDate != null;

  @override
  Widget build(BuildContext context) {
    final badgeColor =
        isActive ? const Color(0xFF00E676) : const Color(0xFFFF5252);
    final statusText =
        isActive ? 'ACTIVE' : (_isExpired ? 'EXPIRED' : 'INACTIVE');
    final subtitleText = isActive
        ? 'Verified Annual Plan · ₹${annualFee.toInt()}/yr'
        : (_isExpired
            ? 'Membership Ended · Renew to Reopen Store'
            : 'Annual Plan · ₹${annualFee.toInt()}/yr');
    final validUntilText =
        expiryDate != null ? formatMembershipDate(expiryDate!) : 'Not Activated';

    return GestureDetector(
      onTap: onTapCard,
      child: Container(
        margin: margin,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: (isActive
                    ? const Color(0xFFFFD700)
                    : const Color(0xFFFF5252))
                .withValues(alpha: 0.45),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: (isActive
                      ? const Color(0xFFFFD700)
                      : const Color(0xFFFF5252))
                  .withValues(alpha: 0.14),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFD700).withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.workspace_premium,
                          color: Color(0xFFFFD700),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              planName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              subtitleText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: isActive
                                    ? const Color(0xFF00E676)
                                    : const Color(0xFFFCA5A5),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: badgeColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isActive ? Icons.check_circle : Icons.error_outline,
                        color: badgeColor,
                        size: 11,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        statusText,
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: badgeColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: Colors.white.withValues(alpha: 0.12), height: 1),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Valid Until',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: Colors.white60,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      validUntilText,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isActive
                            ? Colors.white
                            : const Color(0xFFFCA5A5),
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Subscription',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: Colors.white60,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '1 Year (₹${annualFee.toInt()}/yr)',
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFFFFD700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (showActions) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onManageOrRenew,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFFFD700)),
                        foregroundColor: const Color(0xFFFFD700),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        isActive
                            ? 'Manage / Renew (₹${annualFee.toInt()}/yr)'
                            : (_isExpired
                                ? 'Renew Now (₹${annualFee.toInt()}/yr)'
                                : 'Activate (₹${annualFee.toInt()}/yr)'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: onMore,
                    icon: const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 12,
                      color: Colors.white70,
                    ),
                    label: Text(
                      'More',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.white30),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
