import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:in_app_update/in_app_update.dart';
import 'crash_shield_service.dart';

/// Fault-isolated Google Play Store in-app auto-update handler.
///
/// Automatically checks Play Core when running an Android Play Store build.
/// Fails silently on sideloaded APKs, emulators, debug builds, Web, or iOS so
/// consumers never see spurious update errors.
class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  bool _hasCheckedThisSession = false;

  Future<void> checkForUpdatesSafely(BuildContext context) async {
    if (_hasCheckedThisSession) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _hasCheckedThisSession = true;

    try {
      final info = await InAppUpdate.checkForUpdate()
          .timeout(const Duration(seconds: 8));

      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return;
      }

      if (info.immediateUpdateAllowed && info.updatePriority >= 4) {
        await InAppUpdate.performImmediateUpdate();
        return;
      }

      if (info.flexibleUpdateAllowed) {
        final result = await InAppUpdate.startFlexibleUpdate();
        if (result == AppUpdateResult.success && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 8),
              backgroundColor: const Color(0xFF001F5C),
              content: Text(
                'A new TokenX update is ready!',
                style: GoogleFonts.poppins(fontSize: 13, color: Colors.white),
              ),
              action: SnackBarAction(
                label: 'RESTART',
                textColor: const Color(0xFF93C5FD),
                onPressed: () {
                  InAppUpdate.completeFlexibleUpdate().catchError((Object e, StackTrace st) {
                    CrashShieldService.instance.recordError('in_app_update_complete', e, st);
                  });
                },
              ),
            ),
          );
        }
      }
    } catch (e, st) {
      // Expected on non-Play-Store installs (sideloaded APK, debug builds, offline).
      CrashShieldService.instance.recordError('in_app_update', e, st);
    }
  }
}
