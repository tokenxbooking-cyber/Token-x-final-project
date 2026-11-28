import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Reusable action button for queue controls
class DashboardActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const DashboardActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isEnabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: 150.ms,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isEnabled
              ? color.withValues(alpha: 0.12)
              : Colors.grey.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isEnabled
                ? color.withValues(alpha: 0.25)
                : Colors.transparent,
          ),
        ),
        child: Column(
          children: [
            Icon(icon,
                color: isEnabled ? color : const Color(0xFFC3C6D6), size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: isEnabled ? color : const Color(0xFFC3C6D6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quick Actions card with Call Next / Hold / Skip / Open-Close controls
class DashboardQuickActionsCard extends StatelessWidget {
  final bool isQueueOpen;
  final bool hasWaiting;
  final bool hasServing;
  final VoidCallback onCallNext;
  final VoidCallback onHold;
  final VoidCallback onSkip;
  final VoidCallback onToggleQueue;
  final VoidCallback onOpenFullQueue;

  const DashboardQuickActionsCard({
    super.key,
    required this.isQueueOpen,
    required this.hasWaiting,
    required this.hasServing,
    required this.onCallNext,
    required this.onHold,
    required this.onSkip,
    required this.onToggleQueue,
    required this.onOpenFullQueue,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Queue Controls',
              style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C))),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: DashboardActionButton(
                  label: 'Call Next',
                  icon: Icons.skip_next_rounded,
                  color: const Color(0xFF0052CC),
                  onTap: isQueueOpen && (hasServing || hasWaiting) ? onCallNext : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DashboardActionButton(
                  label: 'Hold',
                  icon: Icons.pause_circle_outline,
                  color: const Color(0xFFD97706),
                  onTap: hasServing ? onHold : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DashboardActionButton(
                  label: 'Skip',
                  icon: Icons.fast_forward_rounded,
                  color: const Color(0xFF7C3AED),
                  onTap: hasServing ? onSkip : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DashboardActionButton(
                  label: isQueueOpen ? 'Close' : 'Open',
                  icon: isQueueOpen
                      ? Icons.lock_outline
                      : Icons.lock_open_outlined,
                  color: isQueueOpen
                      ? const Color(0xFFBA1A1A)
                      : const Color(0xFF059669),
                  onTap: onToggleQueue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: onOpenFullQueue,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF001F5C).withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.list_alt,
                      color: Color(0xFF001F5C), size: 16),
                  const SizedBox(width: 6),
                  Text('Open Full Queue Management →',
                      style: GoogleFonts.poppins(
                          color: const Color(0xFF001F5C),
                          fontWeight: FontWeight.w600,
                          fontSize: 13)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
