import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mobile/services/auth_service.dart';
import 'package:mobile/services/crash_shield_service.dart';

void main() {
  group('AuthService Google Sign-In diagnostics & user messages', () {
    test('maps every GoogleSignInExceptionCode to a concise CrashShield-safe message', () {
      final cases = <GoogleSignInException, String>{
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: 'User canceled credential request',
        ): 'cancelled',
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.interrupted,
        ): 'interrupted',
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.uiUnavailable,
        ): 'account selector',
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.clientConfigurationError,
        ): 'unavailable on this build',
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.providerConfigurationError,
        ): 'unavailable on this build',
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.userMismatch,
        ): 'did not match',
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: 'No credential available: [28436] Cannot find a matching credential.',
        ): 'No Google account found',
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: 'Developer error code 10',
        ): 'could not complete',
      };

      for (final entry in cases.entries) {
        final msg = AuthService.friendlyGoogleSignInError(entry.key);
        expect(msg.toLowerCase(), contains(entry.value.toLowerCase()));
        expect(msg.length, lessThanOrEqualTo(160));
        // CrashShieldService must preserve this message instead of replacing it with fallback.
        expect(
          CrashShieldService.friendlyUserMessage(
            Exception(msg),
            fallback: 'FALLBACK',
          ),
          msg,
        );
      }
    });

    test('maps FirebaseAuthException during Google credential exchange safely', () {
      final opNotAllowed = FirebaseAuthException(
        code: 'operation-not-allowed',
        message: 'Google sign-in provider disabled',
      );
      final conflict = FirebaseAuthException(
        code: 'account-exists-with-different-credential',
        message: 'Email exists',
      );
      final oauthCanceled = FirebaseAuthException(
        code: 'web-context-canceled',
        message: 'Canceled by user',
      );
      final oauthNetwork = FirebaseAuthException(
        code: 'network-request-failed',
        message: 'Network unavailable',
      );

      final msg1 = AuthService.friendlyGoogleSignInError(opNotAllowed);
      final msg2 = AuthService.friendlyGoogleSignInError(conflict);
      final msg3 = AuthService.friendlyGoogleSignInError(oauthCanceled);
      final msg4 = AuthService.friendlyGoogleSignInError(oauthNetwork);

      expect(msg1, contains('not enabled'));
      expect(msg2, contains('Email and Password'));
      expect(msg3, contains('cancelled'));
      expect(msg4, contains('internet connection'));
      for (final msg in [msg1, msg2, msg3, msg4]) {
        expect(
          CrashShieldService.friendlyUserMessage(Exception(msg), fallback: 'FALLBACK'),
          msg,
        );
      }
    });
  });
}
