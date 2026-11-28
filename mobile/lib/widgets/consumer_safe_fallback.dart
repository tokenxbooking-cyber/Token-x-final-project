import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/local_backup_service.dart';

/// Consumer-safe recovery UI shown whenever an unexpected widget or state error
/// occurs. Replaces Flutter's red/grey error box with a calm retry/home card.
class ConsumerSafeErrorView extends StatelessWidget {
  final VoidCallback? onRetry;
  final VoidCallback? onBack;
  final VoidCallback? onHome;
  final String title;
  final String message;
  final bool compact;

  const ConsumerSafeErrorView({
    super.key,
    this.onRetry,
    this.onBack,
    this.onHome,
    this.title = 'Something took an unexpected turn',
    this.message =
        'Don\'t worry — your account and bookings are safe. Please try again or return home.',
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF6F8FE),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFD6E2FA)),
        ),
        child: Row(
          children: [
            const Icon(Icons.shield_outlined, color: Color(0xFF0052CC), size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message,
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: onRetry,
                child: Text(
                  'Retry',
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0052CC),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final nav = Navigator.maybeOf(context);
    final canPop = nav?.canPop() ?? false;

    return Material(
      color: const Color(0xFFF6F8FE),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0052CC).withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.health_and_safety_rounded,
                    size: 38,
                    color: Color(0xFF0052CC),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 13.5,
                    height: 1.5,
                    color: const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 28),
                if (onRetry != null)
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 19),
                      label: Text(
                        'Try Again',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0052CC),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                if (onRetry != null && (canPop || onBack != null || onHome != null))
                  const SizedBox(height: 10),
                if (onHome != null)
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: onHome,
                      icon: const Icon(Icons.home_outlined, size: 19),
                      label: Text(
                        'Go to Home',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF001F5C),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                if (canPop || onBack != null) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                    child: Text(
                      'Go Back',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Synchronous error boundary wrapping high-risk subtrees so a rendering or
/// parsing bug inside one section degrades cleanly without crashing the screen.
class SafeScreenBoundary extends StatefulWidget {
  final Widget Function() builder;
  final String fallbackTitle;
  final String fallbackMessage;
  final bool compact;

  const SafeScreenBoundary({
    super.key,
    required this.builder,
    this.fallbackTitle = 'Section temporarily unavailable',
    this.fallbackMessage =
        'Tap Retry to reload this view. The rest of your app stays usable.',
    this.compact = true,
  });

  @override
  State<SafeScreenBoundary> createState() => _SafeScreenBoundaryState();
}

class _SafeScreenBoundaryState extends State<SafeScreenBoundary> {
  int _retryGeneration = 0;

  @override
  Widget build(BuildContext context) {
    try {
      return KeyedSubtree(
        key: ValueKey(_retryGeneration),
        child: widget.builder(),
      );
    } catch (_) {
      return ConsumerSafeErrorView(
        compact: widget.compact,
        title: widget.fallbackTitle,
        message: widget.fallbackMessage,
        onRetry: () {
          if (mounted) {
            setState(() => _retryGeneration++);
          }
        },
      );
    }
  }
}

/// Subtle banner displayed only while [LocalBackupService.isUsingBackupData]
/// is active so consumers know they are viewing saved offline backup data.
class BackupStatusBanner extends StatelessWidget {
  final VoidCallback? onRefresh;

  const BackupStatusBanner({super.key, this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: LocalBackupService.instance.isUsingBackupData,
      builder: (context, isBackup, _) {
        if (!isBackup) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Row(
            children: [
              const Icon(Icons.cloud_off_rounded,
                  size: 16, color: Color(0xFFB45309)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Reconnecting — showing saved backup data',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF92400E),
                  ),
                ),
              ),
              if (onRefresh != null)
                GestureDetector(
                  onTap: onRefresh,
                  child: Text(
                    'Retry',
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0052CC),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
