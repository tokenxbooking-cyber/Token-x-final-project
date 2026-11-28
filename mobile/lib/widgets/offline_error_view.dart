import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Full-screen or inline error view displayed when a screen fails to open
/// or load due to a missing internet connection.
/// Replicates the light-themed "Oops! No internet connection!" UI.
class OfflineErrorView extends StatelessWidget {
  final VoidCallback? onRetry;
  final String? title;
  final String? message;
  final bool showAppBar;
  final VoidCallback? onBack;

  const OfflineErrorView({
    super.key,
    this.onRetry,
    this.title,
    this.message,
    this.showAppBar = false,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFFFFF),
            Color(0xFFF6F8FE),
            Color(0xFFEEF3FF),
          ],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            if (showAppBar)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF0F172A), size: 20),
                    onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                  ),
                ),
              )
            else
              const SizedBox(height: 32),

            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 32.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // ── Replicated Custom Art: Wi-Fi Arcs + Cross + "Oops!" ──
                      const SizedBox(
                        width: 240,
                        height: 200,
                        child: _OopsWifiIllustration(),
                      ),

                      const SizedBox(height: 24),

                      // ── Title ──
                      Text(
                        title ?? 'No internet connection!',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                          letterSpacing: -0.2,
                        ),
                      ),

                      const SizedBox(height: 12),

                      // ── Message ──
                      Text(
                        message ??
                            'Something went wrong. Try refreshing the page or checking your internet connection. We\'ll see you in a moment!',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 13.5,
                          color: const Color(0xFF64748B),
                          height: 1.55,
                          fontWeight: FontWeight.w400,
                        ),
                      ),

                      const SizedBox(height: 36),

                      // ── Try Again / Refresh Button ──
                      if (onRetry != null)
                        Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 280),
                          height: 50,
                          child: ElevatedButton(
                            onPressed: onRetry,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0052CC),
                              foregroundColor: Colors.white,
                              elevation: 2,
                              shadowColor: const Color(0xFF0052CC).withValues(alpha: 0.35),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.refresh_rounded, size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'Try Again',
                                  style: GoogleFonts.poppins(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Standalone Full-Screen Scaffold Variant
class OfflineErrorScreen extends StatelessWidget {
  final VoidCallback? onRetry;
  final String? title;
  final String? message;

  const OfflineErrorScreen({
    super.key,
    this.onRetry,
    this.title,
    this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: OfflineErrorView(
        onRetry: onRetry,
        title: title,
        message: message,
        showAppBar: Navigator.of(context).canPop(),
      ),
    );
  }
}

/// Custom illustration reproducing the exact image:
/// - Blue Wi-Fi arcs radiating in top left
/// - Blue "X" cross over the top wave
/// - Big outlined, stylized "Oops!" text with the bullseye dot in the first 'O'
class _OopsWifiIllustration extends StatelessWidget {
  const _OopsWifiIllustration();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Background Wi-Fi arcs and cross
        Positioned.fill(
          child: CustomPaint(
            painter: _WifiWavesPainter(),
          ),
        ),

        // Stylized "Oops!" Wordmark
        Positioned(
          bottom: 12,
          left: 10,
          right: 10,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              // First 'O' with inner blue target/dot
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF1E60FF),
                    width: 4.5,
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF1E60FF),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),

              // Second 'o'
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF1E60FF),
                    width: 4.5,
                  ),
                ),
              ),
              const SizedBox(width: 4),

              // 'p' with outlined effect
              _OutlinedLetter(
                letter: 'p',
                fontSize: 54,
                strokeColor: const Color(0xFF1E60FF),
                strokeWidth: 4.5,
              ),

              // 's' with outlined effect
              _OutlinedLetter(
                letter: 's',
                fontSize: 54,
                strokeColor: const Color(0xFF1E60FF),
                strokeWidth: 4.5,
              ),

              // '!' with outlined effect
              _OutlinedLetter(
                letter: '!',
                fontSize: 56,
                strokeColor: const Color(0xFF1E60FF),
                strokeWidth: 4.5,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Outlined text letter helper
class _OutlinedLetter extends StatelessWidget {
  final String letter;
  final double fontSize;
  final Color strokeColor;
  final double strokeWidth;

  const _OutlinedLetter({
    required this.letter,
    required this.fontSize,
    required this.strokeColor,
    required this.strokeWidth,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Outlined stroke
        Text(
          letter,
          style: TextStyle(
            fontSize: fontSize,
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w800,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = strokeColor,
          ),
        ),
        // Hollow interior (transparent fill)
        Text(
          letter,
          style: TextStyle(
            fontSize: fontSize,
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

/// Paints the 3 curved blue Wi-Fi waves and the blue 'X' mark over the outer wave
class _WifiWavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wavePaint = Paint()
      ..color = const Color(0xFF1E60FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..strokeCap = StrokeCap.round;

    // Center point for the concentric waves (positioned towards the bottom-left bullseye 'O')
    final center = Offset(size.width * 0.18, size.height * 0.78);

    // Inner wave
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 46),
      -math.pi * 0.65,
      math.pi * 0.52,
      false,
      wavePaint,
    );

    // Middle wave
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 76),
      -math.pi * 0.68,
      math.pi * 0.50,
      false,
      wavePaint,
    );

    // Outer wave
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 106),
      -math.pi * 0.70,
      math.pi * 0.44,
      false,
      wavePaint,
    );

    // Blue 'X' cross painted over the top-right of the waves
    final xPaint = Paint()
      ..color = const Color(0xFF1E60FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    final xCenter = Offset(size.width * 0.46, size.height * 0.22);
    const arm = 13.0;

    canvas.drawLine(
      Offset(xCenter.dx - arm, xCenter.dy - arm),
      Offset(xCenter.dx + arm, xCenter.dy + arm),
      xPaint,
    );
    canvas.drawLine(
      Offset(xCenter.dx + arm, xCenter.dy - arm),
      Offset(xCenter.dx - arm, xCenter.dy + arm),
      xPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
