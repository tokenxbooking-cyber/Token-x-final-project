import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../models/enums.dart';

class IndividualAvailabilityScreen extends StatefulWidget {
  final ProviderWorkType initialWorkType;

  const IndividualAvailabilityScreen({
    super.key,
    this.initialWorkType = ProviderWorkType.task,
  });

  @override
  State<IndividualAvailabilityScreen> createState() =>
      _IndividualAvailabilityScreenState();
}

class _IndividualAvailabilityScreenState
    extends State<IndividualAvailabilityScreen> {
  late ProviderWorkType _workType;

  // Task Provider State
  AvailabilityStatus _taskStatus = AvailabilityStatus.available;

  // Queue Provider State
  bool _isQueueOpen = true;
  bool _isQueuePaused = false;
  int _maxDailyTokens = 30;

  @override
  void initState() {
    super.initState();
    _workType = widget.initialWorkType;
  }

  @override
  Widget build(BuildContext context) {
    final isQueue = _workType == ProviderWorkType.queue;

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
          'Availability Management',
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
                          setState(() => _workType = ProviderWorkType.task),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: !isQueue ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Task Provider Mode',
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
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _workType = ProviderWorkType.queue),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: isQueue ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Queue Provider Mode',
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
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── TASK PROVIDER AVAILABILITY ──
            if (!isQueue) ...[
              Text(
                'Current Status Selector',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Task providers can only take 1 job at a time. Selecting Busy or starting a job hides you from new bookings.',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: const Color(0xFF737685),
                ),
              ),
              const SizedBox(height: 16),

              // Status Options
              _buildStatusTile(
                status: AvailabilityStatus.available,
                title: 'Available',
                subtitle: 'Open for new job bookings. Visible to customers.',
                icon: Icons.check_circle_outline,
                color: const Color(0xFF059669),
              ),
              const SizedBox(height: 12),
              _buildStatusTile(
                status: AvailabilityStatus.busy,
                title: 'Busy (In Service)',
                subtitle:
                    'Currently completing another service. Bookings disabled.',
                icon: Icons.construction_outlined,
                color: const Color(0xFFD97706),
              ),
              const SizedBox(height: 12),
              _buildStatusTile(
                status: AvailabilityStatus.offline,
                title: 'Offline',
                subtitle: 'Not taking bookings today or after working hours.',
                icon: Icons.do_not_disturb_on_outlined,
                color: const Color(0xFF737685),
              ),

              const SizedBox(height: 24),

              // Auto Switch Rule Info Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFD3E4FF).withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF0052CC).withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      color: Color(0xFF0052CC),
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Automatic Status Workflow',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF001F5C),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Available  ➔  Busy (when job starts/accepted)\nBusy  ➔  Available (when job completed)',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              height: 1.5,
                              color: const Color(0xFF003D9B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: 350.ms),
            ] else ...[
              // ── QUEUE PROVIDER AVAILABILITY ──
              Text(
                'Queue State Controls',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
              const SizedBox(height: 16),

              // Open / Pause / Close Queue Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE4E2E1)),
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text(
                        'Queue Operating Status',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        _isQueueOpen ? 'Queue is ACTIVE' : 'Queue is CLOSED',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: _isQueueOpen
                              ? const Color(0xFF059669)
                              : const Color(0xFFBA1A1A),
                        ),
                      ),
                      value: _isQueueOpen,
                      activeColor: const Color(0xFF0052CC),
                      onChanged: (val) => setState(() => _isQueueOpen = val),
                    ),
                    const Divider(color: Color(0xFFE4E2E1)),
                    SwitchListTile(
                      title: Text(
                        'Pause New Tokens',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        'Temporarily pause new walk-in tokens',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF737685),
                        ),
                      ),
                      value: _isQueuePaused,
                      activeColor: const Color(0xFFD97706),
                      onChanged: (val) => setState(() => _isQueuePaused = val),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Max Daily Tokens Setting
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Maximum Daily Tokens',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1B1C1C),
                          ),
                        ),
                        Text(
                          '$_maxDailyTokens Tokens',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF0052CC),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Slider(
                      value: _maxDailyTokens.toDouble(),
                      min: 10,
                      max: 100,
                      divisions: 18,
                      activeColor: const Color(0xFF0052CC),
                      label: '$_maxDailyTokens',
                      onChanged: (val) =>
                          setState(() => _maxDailyTokens = val.round()),
                    ),
                    Text(
                      'Automatically closes queue when token count reaches limit.',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: const Color(0xFF737685),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 32),

            // Save Button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Availability settings updated!'),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0052CC),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'Save Settings',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusTile({
    required AvailabilityStatus status,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    final isSelected = _taskStatus == status;

    return GestureDetector(
      onTap: () => setState(() => _taskStatus = status),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.08) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? color : const Color(0xFFE4E2E1),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: const Color(0xFF737685),
                    ),
                  ),
                ],
              ),
            ),
            Radio<AvailabilityStatus>(
              value: status,
              groupValue: _taskStatus,
              activeColor: color,
              onChanged: (val) {
                if (val != null) setState(() => _taskStatus = val);
              },
            ),
          ],
        ),
      ),
    );
  }
}
