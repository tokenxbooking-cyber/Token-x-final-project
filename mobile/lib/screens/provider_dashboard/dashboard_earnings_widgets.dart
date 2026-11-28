import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Mini earnings card for the home tab
class DashboardEarningsMiniCard extends StatelessWidget {
  final double todayEarnings;
  final double pendingSettlement;
  final VoidCallback onViewEarnings;

  const DashboardEarningsMiniCard({
    super.key,
    required this.todayEarnings,
    required this.pendingSettlement,
    required this.onViewEarnings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Today's Earnings",
                    style: GoogleFonts.poppins(
                        color: Colors.white70, fontSize: 12)),
                Text(
                  '\u20B9${todayEarnings.toInt()}',
                  style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text('\u20B9${pendingSettlement.toInt()} pending',
                      style: GoogleFonts.poppins(
                          color: Colors.white, fontSize: 11)),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onViewEarnings,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('View',
                      style: GoogleFonts.poppins(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_forward, color: Colors.white, size: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full Earnings tab - summary + ledger
class DashboardEarningsTab extends StatelessWidget {
  final double todayEarnings;
  final double pendingSettlement;
  final double weekEarnings;
  final int tokensServedToday;
  final double rating;
  final double fee;
  final List<(String, String, String, String, String, bool)> ledger;

  const DashboardEarningsTab({
    super.key,
    required this.todayEarnings,
    required this.pendingSettlement,
    required this.weekEarnings,
    required this.tokensServedToday,
    this.rating = 5.0,
    this.fee = 500.0,
    this.ledger = const [],
  });

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        automaticallyImplyLeading: false,
        title: Text('Earnings & Settlements',
            style: GoogleFonts.poppins(
                color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _summaryCard(),
            const SizedBox(height: 20),
            _infoBox(),
            const SizedBox(height: 20),
            _ledgerCard(ledger),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('This Week',
              style: GoogleFonts.poppins(
                  color: Colors.white70, fontSize: 12)),
          Text('\u20B9${weekEarnings.toInt()}',
              style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Divider(color: Colors.white24),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _earningsStat('Today', '\u20B9${todayEarnings.toInt()}'),
              _earningsStat('Pending', '\u20B9${pendingSettlement.toInt()}'),
              _earningsStat('Tokens', '$tokensServedToday'),
              _earningsStat('Rating', '\u2605 ${rating.toStringAsFixed(1)}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _earningsStat(String label, String value) {
    return Column(
      children: [
        Text(value,
            style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold)),
        Text(label,
            style:
                GoogleFonts.poppins(color: Colors.white60, fontSize: 10)),
      ],
    );
  }

  Widget _infoBox() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3CD),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFE082)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: Color(0xFFF57C00), size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'TokenX collects full payment from customers. Your \u20B9${fee > 0 ? fee.toInt() : 500} per booking is settled to your registered UPI within 24 hours.',
              style: GoogleFonts.poppins(
                  fontSize: 12, color: const Color(0xFF7B5800)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ledgerCard(
      List<(String, String, String, String, String, bool)> ledger) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Settlement Ledger',
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold, fontSize: 15)),
                Text('${ledger.length} bookings',
                    style: GoogleFonts.poppins(
                        color: const Color(0xFF737685), fontSize: 12)),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF0EDED)),
          if (ledger.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text('No settlements yet.',
                    style: GoogleFonts.poppins(
                        color: const Color(0xFF737685), fontSize: 13)),
              ),
            ),
          ...ledger.asMap().entries.map((e) {
            final item = e.value;
            final isSettled = item.$6;
            final settledColor =
                isSettled ? const Color(0xFF059669) : const Color(0xFFD97706);
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: settledColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          isSettled
                              ? Icons.check_circle_outline
                              : Icons.schedule,
                          color: settledColor,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${item.$1} \u00B7 ${item.$2}',
                                style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: const Color(0xFF1B1C1C))),
                            Text(item.$3,
                                style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    color: const Color(0xFF737685))),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(item.$4,
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: const Color(0xFF1B1C1C))),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: settledColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(item.$5,
                                style: GoogleFonts.poppins(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: settledColor)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (e.key < ledger.length - 1)
                  const Divider(height: 1, color: Color(0xFFF0EDED)),
              ],
            );
          }),
        ],
      ),
    );
  }
}