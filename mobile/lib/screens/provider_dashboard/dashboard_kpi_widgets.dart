import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dashboard_models.dart';

/// KPI row showing Served Today / In Queue / Today's Revenue
class DashboardKpiRow extends StatelessWidget {
  final int tokensServedToday;
  final List<DashboardMockToken> waitingTokens;
  final double todayEarnings;
  final Animation<double> pulseAnim;

  const DashboardKpiRow({
    super.key,
    required this.tokensServedToday,
    required this.waitingTokens,
    required this.todayEarnings,
    required this.pulseAnim,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _kpiCard('Served Today', '$tokensServedToday',
            Icons.check_circle_outline, const Color(0xFF059669))),
        const SizedBox(width: 10),
        Expanded(
          child: _kpiCard('In Queue', '${waitingTokens.length}',
              Icons.groups_outlined, const Color(0xFF0052CC),
              badge: waitingTokens.isNotEmpty),
        ),
        const SizedBox(width: 10),
        Expanded(child: _kpiCard("Today's Rev", '₹${todayEarnings.toInt()}',
            Icons.account_balance_wallet_outlined, const Color(0xFFD97706))),
      ],
    );
  }

  Widget _kpiCard(String label, String value, IconData icon, Color color,
      {bool badge = false}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: color.withValues(alpha: 0.12),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 16),
              ),
              if (badge)
                ScaleTransition(
                  scale: pulseAnim,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                        color: Color(0xFFBA1A1A), shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1B1C1C),
              ),
            ),
          ),
          Text(label,
              style: GoogleFonts.poppins(
                  fontSize: 10, color: const Color(0xFF737685))),
        ],
      ),
    );
  }
}
