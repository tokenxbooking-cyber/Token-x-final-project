import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/location_service.dart';

/// Prompts the user to turn on device location (GPS) and grant app location
/// permission whenever location is required. Never suppresses future prompts
/// if the user previously turned GPS off or denied permission.
class LocationGuard {
  LocationGuard._();

  static Future<LocationPermissionState>? _inFlightPrompt;
  static BuildContext? _inFlightContext;

  @visibleForTesting
  static void resetForTesting() {
    _inFlightPrompt = null;
    _inFlightContext = null;
  }

  /// Checks live OS location service & permission state. If GPS is off or
  /// permission is not granted, shows an interactive popup so the user can turn
  /// location ON or allow permission right away, and waits for app resume
  /// after opening system settings.
  static Future<LocationPermissionState> ensureLocationReady(
    BuildContext context, {
    String reason =
        'Device location must be turned on so TokenX can detect your current location and show accurate nearby providers.',
  }) {
    final active = _inFlightPrompt;
    if (active != null && (_inFlightContext?.mounted ?? false)) {
      return active;
    }

    _inFlightContext = context;
    final future = _runEnsureFlow(context, reason: reason).whenComplete(() {
      _inFlightPrompt = null;
      _inFlightContext = null;
    });
    _inFlightPrompt = future;
    return future;
  }

  static Future<LocationPermissionState> _runEnsureFlow(
    BuildContext context, {
    required String reason,
  }) async {
    final svc = GeolocatorLocationService.instance;

    // 1. Ensure device GPS / Location Service is ON (on native Android/iOS)
    if (!kIsWeb) {
      var serviceEnabled = await Geolocator.isLocationServiceEnabled();
      var retryHint = false;
      while (!serviceEnabled) {
        if (!context.mounted) return LocationPermissionState.serviceDisabled;
        final shouldOpenSettings = await _showTurnOnLocationDialog(
          context,
          reason: reason,
          stillOffHint: retryHint,
        );
        if (!shouldOpenSettings) {
          return LocationPermissionState.serviceDisabled;
        }
        await _openSettingsAndWaitResume(
          () => Geolocator.openLocationSettings(),
        );
        // Brief delay lets Android flush the LocationManager broadcast.
        await Future.delayed(const Duration(milliseconds: 350));
        serviceEnabled = await Geolocator.isLocationServiceEnabled();
        retryHint = true;
      }
    }

    // 2. Ensure app Location Permission is granted, re-asking every time
    var permState = await svc.checkPermission();
    var deniedOnceThisFlow = false;

    while (permState != LocationPermissionState.granted) {
      if (permState == LocationPermissionState.serviceDisabled) {
        if (!context.mounted) return permState;
        final openGps = await _showTurnOnLocationDialog(
          context,
          reason: reason,
          stillOffHint: false,
        );
        if (!openGps) return LocationPermissionState.serviceDisabled;
        await _openSettingsAndWaitResume(
          () => Geolocator.openLocationSettings(),
        );
        await Future.delayed(const Duration(milliseconds: 350));
        permState = await svc.checkPermission();
        continue;
      }

      if (permState == LocationPermissionState.denied && !deniedOnceThisFlow) {
        permState = await svc.requestPermission();
        deniedOnceThisFlow = true;
        continue;
      }

      if (!context.mounted) return permState;
      final isPermanent = permState == LocationPermissionState.permanentlyDenied;
      final shouldRetry = await _showPermissionDialog(
        context,
        permanentlyDenied: isPermanent,
        reason: reason,
      );
      if (!shouldRetry) {
        return permState;
      }

      if (isPermanent && !kIsWeb) {
        await _openSettingsAndWaitResume(() => Geolocator.openAppSettings());
        await Future.delayed(const Duration(milliseconds: 350));
        permState = await svc.checkPermission();
      } else {
        permState = await svc.requestPermission();
      }
    }

    if (!kIsWeb && !(await Geolocator.isLocationServiceEnabled())) {
      return LocationPermissionState.serviceDisabled;
    }
    return LocationPermissionState.granted;
  }

  static Future<bool> _showTurnOnLocationDialog(
    BuildContext context, {
    required String reason,
    required bool stillOffHint,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFFFFF3E0),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.location_off_rounded,
                color: Color(0xFFFF9800),
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                stillOffHint ? 'Location Is Still Off' : 'Turn On Location',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          stillOffHint
              ? 'Device GPS is still turned off. Please switch Location ON in Settings to continue.\n\n$reason'
              : reason,
          style: GoogleFonts.poppins(
            fontSize: 13,
            color: const Color(0xFF555555),
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(
                color: const Color(0xFF737685),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.my_location, size: 17),
            label: Text(
              'Turn On Location',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0052CC),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  static Future<bool> _showPermissionDialog(
    BuildContext context, {
    required bool permanentlyDenied,
    required String reason,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFFEFF6FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.gps_fixed_rounded,
                color: Color(0xFF0052CC),
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Location Permission Needed',
                style: GoogleFonts.poppins(
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          permanentlyDenied
              ? 'Location permission is currently disabled for TokenX. Tap Open Settings -> Permissions -> Location -> Allow while using the app.\n\n$reason'
              : 'Location permission is required to continue.\n\n$reason',
          style: GoogleFonts.poppins(
            fontSize: 13,
            color: const Color(0xFF555555),
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(
                color: const Color(0xFF737685),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0052CC),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              elevation: 0,
            ),
            child: Text(
              permanentlyDenied ? 'Open Settings' : 'Allow Location',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  /// Opens an external OS settings page and suspends cleanly until the user
  /// returns to the app (or a fallback timeout elapses).
  static Future<void> _openSettingsAndWaitResume(
    Future<bool> Function() launcher,
  ) async {
    final waiter = _ResumeObserver();
    WidgetsBinding.instance.addObserver(waiter);
    try {
      final opened = await launcher();
      if (!opened) return;
      await waiter.future.timeout(const Duration(seconds: 45));
    } catch (_) {
      // Timed out or unsupported platform; caller re-checks OS state next.
    } finally {
      WidgetsBinding.instance.removeObserver(waiter);
    }
  }
}

class _ResumeObserver with WidgetsBindingObserver {
  final Completer<void> _completer = Completer<void>();
  bool _leftApp = false;

  Future<void> get future => _completer.future;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _leftApp = true;
    } else if (state == AppLifecycleState.resumed &&
        _leftApp &&
        !_completer.isCompleted) {
      _completer.complete();
    }
  }
}
