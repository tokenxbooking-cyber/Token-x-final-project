import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Service that monitors actual internet connectivity.
class NetworkService {
  NetworkService._();
  static final NetworkService instance = NetworkService._();

  final ValueNotifier<bool> isOnline = ValueNotifier<bool>(true);
  Timer? _pollingTimer;
  bool _isChecking = false;

  /// Starts periodic connectivity checks safely without unhandled futures.
  void startMonitoring({Duration interval = const Duration(seconds: 5)}) {
    _pollingTimer?.cancel();
    // Safely trigger initial check without throwing unawaited future errors
    unawaited(_safeCheck());

    _pollingTimer = Timer.periodic(interval, (_) async {
      await _safeCheck();
    });
  }

  /// Stops periodic checks.
  void stopMonitoring() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  Future<void> _safeCheck() async {
    try {
      await checkConnection();
    } catch (e) {
      debugPrint('NetworkService._safeCheck non-fatal error: $e');
    }
  }

  /// Checks if the device has actual internet access.
  Future<bool> checkConnection() async {
    if (_isChecking) return isOnline.value;
    _isChecking = true;

    bool online = true;
    try {
      if (kIsWeb) {
        // In Web browsers (Chrome), network connectivity is managed by the browser.
        // Avoid making CORS-blocked external pings or invoking dart:io Sockets.
        online = true;
      } else {
        // On native mobile (Android / iOS), check raw DNS socket connection
        try {
          final socket = await Socket.connect(
            '8.8.8.8',
            53,
            timeout: const Duration(seconds: 3),
          );
          socket.destroy();
          online = true;
        } catch (_) {
          // Fallback check to Cloudflare DNS
          try {
            final fallbackSocket = await Socket.connect(
              '1.1.1.1',
              53,
              timeout: const Duration(seconds: 3),
            );
            fallbackSocket.destroy();
            online = true;
          } catch (_) {
            online = false;
          }
        }
      }
    } catch (_) {
      online = false;
    } finally {
      _isChecking = false;
      if (isOnline.value != online) {
        isOnline.value = online;
      }
    }

    return online;
  }
}
