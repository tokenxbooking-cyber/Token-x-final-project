import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../data/individual_provider_data.dart';
import '../models/enums.dart';

class IndividualProviderAnalyticsScreen extends StatefulWidget {
  final ProviderWorkType initialWorkType;

  const IndividualProviderAnalyticsScreen({
    super.key,
    this.initialWorkType = ProviderWorkType.queue,
  });

  @override
  State<IndividualProviderAnalyticsScreen> createState() =>
      _IndividualProviderAnalyticsScreenState();
}

class _IndividualProviderAnalyticsScreenState
    extends State<IndividualProviderAnalyticsScreen> {
  late ProviderWorkType _workType;

  @override
  void initState() {
    super.initState();
    _workType = widget.initialWorkType;
  }

  @override
  Widget build(BuildContext context) {
    final isQueue = _workType == ProviderWorkType.queue;
    final analytics = isQueue
        ? MockIndividualProviderData.queueAnalytics
        : MockIndividualProviderData.taskAnalytics;

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Analytics & Reports',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Work Type Selector ──
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFE4E2E1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _workType = ProviderWorkType.queue),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: isQueue ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: isQueue
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 4,
                                  ),
                                ]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Queue Analytics',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight:
                                isQueue ? FontWeight.bold : FontWeight.w500,
                            color: isQueue
                                ? const Color(0xFF0052CC)
                                : const Color(0xFF737685),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _workType = ProviderWorkType.task),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: !isQueue ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: !isQueue
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 4,
                                  ),
                                ]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Task Analytics',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight:
                                !isQueue ? FontWeight.bold : FontWeight.w500,
                            color: !isQueue
                                ? const Color(0xFF0052CC)
                                : const Color(0xFF737685),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ── Top Summary Grid ──
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    title: 'Total Revenue',
                    value: '₹${analytics.totalRevenue.toInt()}',
                    subtitle: 'This Month',
                    icon: Icons.account_balance_wallet_outlined,
                    color: const Color(0xFF0052CC),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricCard(
                    title: isQueue ? 'Total Tokens' : 'Completed Jobs',
                    value: '${analytics.totalCompleted}',
                    subtitle: 'Lifetime',
                    icon: isQueue
                        ? Icons.confirmation_number_outlined
                        : Icons.task_alt_outlined,
                    color: const Color(0xFF059669),
                  ),
                ),
              ],
            ).animate().fadeIn(duration: 350.ms),

            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    title: 'Average Rating',
                    value: '⭐ ${analytics.avgRating}',
                    subtitle: 'From reviews',
                    icon: Icons.star_outline,
                    color: const Color(0xFFFFB300),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricCard(
                    title: 'Repeat Clients',
                    value: '${analytics.repeatCustomers}%',
                    subtitle: 'Retention rate',
                    icon: Icons.replay_outlined,
                    color: const Color(0xFF7C3AED),
                  ),
                ),
              ],
            ).animate().fadeIn(duration: 350.ms, delay: 100.ms),

            const SizedBox(height: 24),

            // ── Specific Analytics View ──
            if (isQueue) ...[
              // Queue Specific Metrics
              Text(
                'Today Queue Performance',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildSecondaryStat(
                      label: 'Avg Wait Time',
                      value: '${analytics.avgWaitMinutes} mins',
                      icon: Icons.timer_outlined,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildSecondaryStat(
                      label: 'Repeat Customers',
                      value: '${analytics.repeatCustomers}',
                      icon: Icons.people_outline,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildSecondaryStat(
                      label: 'Today Tokens',
                      value: '${analytics.totalTokensToday}',
                      icon: Icons.groups_outlined,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Peak Hours Chart
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE4E2E1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Peak Queue Hours Today',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1B1C1C),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Shows customer volume distribution by hour',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: const Color(0xFF737685),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 140,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: analytics.peakHours.entries.map((entry) {
                          final maxCount = 15;
                          final double heightFactor = (entry.value / maxCount).clamp(0.1, 1.0).toDouble();
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                '${entry.value}',
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF0052CC),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 24,
                                height: 90 * heightFactor,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0052CC),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                entry.key,
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  color: const Color(0xFF737685),
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: 400.ms),
            ] else ...[
              // Task Specific Metrics
              Text(
                'Task Performance Metrics',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildSecondaryStat(
                      label: 'Avg Job Duration',
                      value: '${analytics.avgJobDurationMinutes} mins',
                      icon: Icons.hourglass_top_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildSecondaryStat(
                      label: 'Travel Distance',
                      value: '${analytics.travelDistanceKm} km/day',
                      icon: Icons.near_me_outlined,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Earnings Breakdown Chart
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE4E2E1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Weekly Job Completion Trend',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1B1C1C),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 120,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildBar('Mon', 0.5),
                          _buildBar('Tue', 0.7),
                          _buildBar('Wed', 0.4),
                          _buildBar('Thu', 0.9),
                          _buildBar('Fri', 0.8),
                          _buildBar('Sat', 0.6),
                          _buildBar('Sun', 0.3),
                        ],
                      ),
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: 400.ms),
            ],

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E2E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: const Color(0xFF737685),
                ),
              ),
              Icon(icon, color: color, size: 18),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1B1C1C),
            ),
          ),
          Text(
            subtitle,
            style: GoogleFonts.poppins(
              fontSize: 10,
              color: const Color(0xFF737685),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecondaryStat({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE4E2E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: const Color(0xFF0052CC)),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1B1C1C),
            ),
          ),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 10,
              color: const Color(0xFF737685),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBar(String day, double heightFactor) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          width: 20,
          height: 80 * heightFactor,
          decoration: BoxDecoration(
            color: const Color(0xFF0052CC),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          day,
          style: GoogleFonts.poppins(
            fontSize: 10,
            color: const Color(0xFF737685),
          ),
        ),
      ],
    );
  }
}
