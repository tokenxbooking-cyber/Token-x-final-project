import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dashboard_models.dart';

// -----------------------------------------------------------------------------
//  Now Serving / Next Patient card
// -----------------------------------------------------------------------------
class DashboardNextPatientCard extends StatelessWidget {
  final DashboardMockToken? servingToken;
  final List<DashboardMockToken> waitingTokens;
  final bool isQueueOpen;
  final VoidCallback onCallNext;

  const DashboardNextPatientCard({
    super.key,
    required this.servingToken,
    required this.waitingTokens,
    required this.isQueueOpen,
    required this.onCallNext,
  });

  @override
  Widget build(BuildContext context) {
    final serving = servingToken;
    final next = waitingTokens.isNotEmpty ? waitingTokens.first : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF001F5C), Color(0xFF003D9B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('NOW SERVING',
                  style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white60,
                      letterSpacing: 1.2)),
              if (serving != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E676).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border:
                        Border.all(color: const Color(0xFF00E676), width: 1),
                  ),
                  child: Text(serving.token,
                      style: GoogleFonts.poppins(
                          color: const Color(0xFF00E676),
                          fontWeight: FontWeight.bold,
                          fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (serving != null) ...[
            Text(serving.name,
                style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold)),
            Text(serving.service,
                style: GoogleFonts.poppins(
                    color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 12),
            Row(
              children: [
                _infoChip(Icons.access_time_outlined, serving.time),
                const SizedBox(width: 8),
                _infoChip(Icons.phone_outlined, serving.phone),
              ],
            ),
          ] else
            Text(
              isQueueOpen ? 'No patient currently serving' : 'Queue is closed',
              style:
                  GoogleFonts.poppins(color: Colors.white70, fontSize: 16),
            ),
          if (next != null) ...[
            const Divider(color: Colors.white24, height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('UP NEXT',
                        style: GoogleFonts.poppins(
                            color: Colors.white54,
                            fontSize: 10,
                            letterSpacing: 1.2)),
                    Text('${next.token} � ${next.name}',
                        style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
                ElevatedButton(
                  onPressed: isQueueOpen ? onCallNext : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00E676),
                    foregroundColor: const Color(0xFF001F5C),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    elevation: 0,
                  ),
                  child: Text('Call Next',
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoChip(IconData icon, String label, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: (color ?? Colors.white).withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color ?? Colors.white70, size: 12),
          const SizedBox(width: 4),
          Text(label,
              style: GoogleFonts.poppins(
                  color: color ?? Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
//  Mini Queue Preview Card (Home Tab)
// -----------------------------------------------------------------------------
class DashboardMiniQueueCard extends StatelessWidget {
  final List<DashboardMockToken> tokens;
  final VoidCallback onSeeAll;

  const DashboardMiniQueueCard({
    super.key,
    required this.tokens,
    required this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    final preview = tokens
        .where((t) =>
            t.status == DashboardTokenStatus.serving ||
            t.status == DashboardTokenStatus.waiting)
        .take(4)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Live Queue',
                    style: GoogleFonts.poppins(
                        fontSize: 15, fontWeight: FontWeight.bold)),
                GestureDetector(
                  onTap: onSeeAll,
                  child: Text('See All →',
                      style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF0052CC),
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF0EDED)),
          if (preview.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text('Queue is empty',
                  style: GoogleFonts.poppins(
                      color: const Color(0xFF737685))),
            )
          else
            ...preview.asMap().entries.map((e) {
              final t = e.value;
              final isServing = t.status == DashboardTokenStatus.serving;
              final statusColor = isServing
                  ? const Color(0xFF0052CC)
                  : const Color(0xFF059669);
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(t.token,
                              style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: statusColor)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(t.name,
                                      style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF1B1C1C))),
                                ],
                              ),
                              Text(t.service,
                                  style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      color: const Color(0xFF737685))),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(isServing ? 'Serving' : 'Waiting',
                                style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: statusColor)),
                            Text(t.time,
                                style: GoogleFonts.poppins(
                                    fontSize: 10,
                                    color: const Color(0xFF737685))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (e.key < preview.length - 1)
                    const Divider(height: 1, color: Color(0xFFF0EDED)),
                ],
              );
            }),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
//  Full Queue Tab Token Card
// -----------------------------------------------------------------------------
class DashboardTokenListCard extends StatelessWidget {
  final DashboardMockToken token;
  final VoidCallback onCallNext;

  const DashboardTokenListCard({
    super.key,
    required this.token,
    required this.onCallNext,
  });

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    String statusLabel;
    switch (token.status) {
      case DashboardTokenStatus.serving:
        statusColor = const Color(0xFF0052CC);
        statusLabel = 'Serving';
        break;
      case DashboardTokenStatus.waiting:
        statusColor = const Color(0xFF059669);
        statusLabel = 'Waiting';
        break;
      case DashboardTokenStatus.completed:
        statusColor = const Color(0xFF737685);
        statusLabel = 'Done';
        break;
      case DashboardTokenStatus.held:
        statusColor = const Color(0xFFD97706);
        statusLabel = 'On Hold';
        break;
    }

    final isServing = token.status == DashboardTokenStatus.serving;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isServing ? const Color(0xFFE8F0FE) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isServing
              ? const Color(0xFF0052CC).withValues(alpha: 0.4)
              : const Color(0xFFE4E2E1),
          width: isServing ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2))
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(token.token,
                style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: statusColor)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(token.name,
                        style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1B1C1C))),
                    if (token.isPaid) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.verified,
                          color: Color(0xFF059669), size: 13),
                    ],
                  ],
                ),
                Text(token.service,
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: const Color(0xFF737685))),
                Text(token.time,
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: const Color(0xFF737685))),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(statusLabel,
                    style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: statusColor)),
              ),
              if (isServing) ...[
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: onCallNext,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF059669).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Complete',
                        style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF059669))),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

