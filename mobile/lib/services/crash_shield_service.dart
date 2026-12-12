import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'local_storage_helper.dart';

/// Sanitized, PII-free diagnostic record stored in the local ring buffer.
class ErrorBackupEntry {
  final String timestampIso;
  final String source;
  final String message;

  const ErrorBackupEntry({
    required this.timestampIso,
    required this.source,
    required this.message,
  });

  Map<String, dynamic> toJson() => {
        'timestampIso': timestampIso,
        'source': source,
        'message': message,
      };

  factory ErrorBackupEntry.fromJson(Map<String, dynamic> json) {
    return ErrorBackupEntry(
      timestampIso: json['timestampIso']?.toString() ?? '',
      source: json['source']?.toString() ?? 'unknown',
      message: json['message']?.toString() ?? '',
    );
  }
}

/// Global fault-isolation layer so unhandled widget, async, platform, or
/// startup failures never crash the app or show raw stack traces to consumers.
class CrashShieldService {
  CrashShieldService._();
  static final CrashShieldService instance = CrashShieldService._();

  static const String _storageKey = 'crash_shield_backup_log';
  static const int maxIncidents = 50;

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final List<ErrorBackupEntry> _recentIncidents = [];
  final ValueNotifier<int> incidentCount = ValueNotifier<int>(0);
  final ValueNotifier<String?> lastIncidentSummary = ValueNotifier<String?>(null);

  bool _handlersInstalled = false;

  List<ErrorBackupEntry> get recentIncidents => List.unmodifiable(_recentIncidents);

  /// Runs [runner] inside a root guarded error zone to trap unhandled async errors.
  static void runGuardedBoot(Future<void> Function() runner) {
    runZonedGuarded(
      () async {
        await runner();
      },
      (Object error, StackTrace stack) {
        instance.recordError('zone_uncaught', error, stack);
      },
    );
  }

  /// Installs global handlers for Flutter build/layout errors, platform isolate
  /// errors, and widget-level crash fallback rendering.
  void installGlobalHandlers({
    required Widget Function(FlutterErrorDetails details) offlineBuilder,
    required Widget Function(FlutterErrorDetails details) fallbackBuilder,
  }) {
    if (!_handlersInstalled) {
      FlutterError.onError = (FlutterErrorDetails details) {
        recordError('flutter_ui', details.exception, details.stack);
        if (kDebugMode) {
          FlutterError.presentError(details);
        }
      };

      PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
        recordError('platform_async', error, stack);
        // Prevent uncaught isolate errors from terminating consumer sessions.
        return true;
      };

      _handlersInstalled = true;
    }

    ErrorWidget.builder = (FlutterErrorDetails details) {
      try {
        if (isNetworkError(details.exception)) {
          recordError('widget_network', details.exception, details.stack);
          return offlineBuilder(details);
        }
        recordError('widget_build', details.exception, details.stack);
        return fallbackBuilder(details);
      } catch (_) {
        return const Material(
          color: Color(0xFFF6F8FE),
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Something took an unexpected turn. Please restart or go back.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
      }
    };
  }

  /// Executes a cold-start initialization step with bounded timeout and
  /// fault isolation so one failing SDK cannot block [runApp].
  Future<bool> runSafeInit(
    String stepName,
    Future<void> Function() task, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      await task().timeout(timeout);
      return true;
    } catch (e, st) {
      recordError('startup:$stepName', e, st);
      return false;
    }
  }

  /// Returns true when [error] looks like a connectivity/timeout issue.
  static bool isNetworkError(Object error) {
    final s = error.toString().toLowerCase();
    return s.contains('socketexception') ||
        s.contains('socket') ||
        s.contains('clientexception') ||
        s.contains('failed host lookup') ||
        s.contains('connection refused') ||
        s.contains('connection closed') ||
        s.contains('connection reset') ||
        s.contains('handshakeexception') ||
        s.contains('timeoutexception') ||
        s.contains('timed out') ||
        s.contains('network');
  }

  /// Redacts JWTs, API keys, emails, and phone numbers before persisting logs.
  static String sanitizeErrorMessage(Object error) {
    var msg = error.toString().replaceAll('\r', ' ').replaceAll('\n', ' ').trim();
    if (msg.isEmpty) return 'Unknown error';

    msg = msg.replaceAll(
      RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*'),
      '[REDACTED_JWT]',
    );
    msg = msg.replaceAll(
      RegExp(r'Bearer\s+[A-Za-z0-9._\-+/=]+', caseSensitive: false),
      'Bearer [REDACTED]',
    );
    msg = msg.replaceAll(
      RegExp(r'AIza[A-Za-z0-9_-]{16,}'),
      '[REDACTED_GOOGLE_KEY]',
    );
    msg = msg.replaceAll(
      RegExp(r'pk\.[A-Za-z0-9._-]{16,}'),
      '[REDACTED_MAPBOX_TOKEN]',
    );
    msg = msg.replaceAll(
      RegExp(r'ik_[A-Za-z0-9_]{12,}'),
      '[REDACTED_KEY]',
    );
    msg = msg.replaceAll(
      RegExp(r'\b[a-fA-F0-9]{48,}\b'),
      '[REDACTED_HEX_SECRET]',
    );
    msg = msg.replaceAll(
      RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'),
      '[REDACTED_EMAIL]',
    );
    msg = msg.replaceAll(
      RegExp(r'(?:\+?\d[\d\s-]{8,}\d)'),
      '[REDACTED_PHONE]',
    );

    if (msg.length > 280) {
      msg = '${msg.substring(0, 277)}...';
    }
    return msg;
  }

  /// Converts an internal exception or system/enum error into a concise,
  /// real-time user-facing message so internal codes (e.g. `UpiTransactionStatus.failure`,
  /// `PostgrestException`, stack traces) are never exposed in popups.
  static String friendlyUserMessage(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    if (isNetworkError(error)) {
      return 'Unable to connect right now. Please check your internet connection and try again.';
    }

    var cleaned = error
        .toString()
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .replaceFirst(RegExp(r'^(Exception|Error):\s*'), '')
        .trim();
    if (cleaned.isEmpty) return fallback;

    final lower = cleaned.toLowerCase();

    // UPI payment statuses & platform channel errors
    if (lower.contains('upitransactionstatus.failure') ||
        lower.contains('payment_failed') ||
        lower.contains('payment failed') ||
        lower.contains('transaction failed')) {
      return 'Payment failed. Please try again.';
    }
    if (lower.contains('upitransactionstatus.submitted')) {
      return 'Payment submitted and awaiting confirmation from your UPI app.';
    }
    if (lower.contains('upitransactionstatus.failedtolaunch') ||
        lower.contains('activity_unavailable') ||
        lower.contains('failed_to_open_app') ||
        lower.contains('no activity found')) {
      return 'Could not open the selected UPI app. Please try another UPI app.';
    }
    if (lower.contains('upitransactionstatus.') ||
        lower.contains('cancelled by user') ||
        lower.contains('transaction cancelled')) {
      return 'Payment was cancelled. Please try again.';
    }

    // Session, permission & conflict patterns
    if (lower.contains('not logged in') ||
        lower.contains('not signed in') ||
        lower.contains('jwt expired') ||
        lower.contains('invalid jwt') ||
        lower.contains('unauthorized') ||
        lower.contains('statuscode: 401')) {
      return 'Your session has expired. Please sign in again.';
    }
    if (lower.contains('permission denied') ||
        lower.contains('row-level security') ||
        lower.contains('statuscode: 403')) {
      return 'You do not have permission to perform this action.';
    }
    if (lower.contains('23505') || lower.contains('duplicate key')) {
      return 'This entry already exists.';
    }
    if (lower.contains('camera_access_denied') ||
        lower.contains('photo_access_denied') ||
        lower.contains('location services are disabled')) {
      return 'Permission is required in device settings. Please allow access and try again.';
    }

    if (_looksTechnical(cleaned) || cleaned.length > 160) {
      return fallback;
    }

    return cleaned;
  }

  static bool _looksTechnical(String msg) {
    final lower = msg.toLowerCase();
    const technicalTokens = [
      'postgrestexception',
      'insforgeexception',
      'platformexception',
      'formatexception',
      'stateerror',
      'assertionerror',
      'nosuchmethoderror',
      'typeerror',
      'rangeerror',
      'firebaseauthexception',
      'googlesigninexception',
      'clientexception',
      'socketexception',
      'timeoutexception',
      'handshakeexception',
      'null check operator',
      'failed assertion',
      'package:',
      '.dart',
      'http/1.',
      'https://',
      'http://',
      'statuscode',
      'pgrst',
      'sqlstate',
      'stacktrace',
      '<html',
    ];
    for (final token in technicalTokens) {
      if (lower.contains(token)) return true;
    }
    // Dotted system/enum identifiers such as `system.failure.payment` or `FooBar.baz`
    if (RegExp(r'\b[a-zA-Z_][a-zA-Z0-9_]*\.[a-zA-Z_][a-zA-Z0-9_]*\.[a-zA-Z0-9_.]+\b')
        .hasMatch(msg)) {
      return true;
    }
    if (RegExp(r'\b[A-Z][A-Za-z0-9]+(Exception|Error|Status)\b').hasMatch(msg)) {
      return true;
    }
    if (msg.contains('{') || msg.contains('}') || msg.contains('[')) {
      return true;
    }
    return false;
  }

  /// Records a sanitized error into CrashShield's ring buffer and returns a
  /// clean, real-time message safe to show in consumer/provider popups.
  String reportAndFormat(
    String source,
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
    StackTrace? stack,
  }) {
    recordError(source, error, stack);
    return friendlyUserMessage(error, fallback: fallback);
  }

  /// Records a sanitized error entry in the capped in-memory and local disk log.
  void recordError(String source, Object error, [StackTrace? stack]) {
    final sanitized = sanitizeErrorMessage(error);
    final entry = ErrorBackupEntry(
      timestampIso: DateTime.now().toUtc().toIso8601String(),
      source: source,
      message: sanitized,
    );

    _recentIncidents.insert(0, entry);
    if (_recentIncidents.length > maxIncidents) {
      _recentIncidents.removeRange(maxIncidents, _recentIncidents.length);
    }

    incidentCount.value = _recentIncidents.length;
    lastIncidentSummary.value = '[$source] $sanitized';

    if (kDebugMode) {
      debugPrint('[CrashShield:$source] $sanitized');
    }

    unawaited(_persistIncidentsSafely());
  }

  Future<void> _persistIncidentsSafely() async {
    try {
      final encoded = jsonEncode(_recentIncidents.map((e) => e.toJson()).toList());
      await LocalStorageHelper.setString(_storageKey, encoded);
    } catch (_) {
      // Never allow error persistence to trigger another error.
    }
  }

  /// Restores previously persisted diagnostic entries safely on startup.
  Future<void> loadPersistedIncidents() async {
    try {
      final raw = await LocalStorageHelper.getString(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      _recentIncidents
        ..clear()
        ..addAll(
          decoded
              .whereType<Map>()
              .map((m) => ErrorBackupEntry.fromJson(Map<String, dynamic>.from(m)))
              .take(maxIncidents),
        );
      incidentCount.value = _recentIncidents.length;
      lastIncidentSummary.value = _recentIncidents.isNotEmpty
          ? '[${_recentIncidents.first.source}] ${_recentIncidents.first.message}'
          : null;
    } catch (_) {
      // Ignore corrupt diagnostic logs rather than crashing boot.
    }
  }

  /// Clears stored incidents from memory and persistent storage.
  Future<void> clearIncidents() async {
    _recentIncidents.clear();
    incidentCount.value = 0;
    lastIncidentSummary.value = null;
    try {
      await LocalStorageHelper.setString(_storageKey, '[]');
    } catch (_) {}
  }

  /// Safely navigates back when a fallback UI button is tapped.
  void tryPop() {
    try {
      final nav = navigatorKey.currentState;
      if (nav != null && nav.canPop()) {
        nav.pop();
      }
    } catch (_) {}
  }

  /// Safely resets navigation to [destination] without throwing if navigator
  /// state is unavailable.
  void resetToWidget(Widget destination) {
    try {
      final nav = navigatorKey.currentState;
      nav?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => destination),
        (_) => false,
      );
    } catch (_) {}
  }

  @visibleForTesting
  void resetForTesting() {
    _recentIncidents.clear();
    incidentCount.value = 0;
    lastIncidentSummary.value = null;
    _handlersInstalled = false;
  }
}
