import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import '../firebase_options.dart';
import 'crash_shield_service.dart';
import 'env_config.dart';
import 'insforge_client.dart';
import 'whatsapp_service.dart';
import 'insforge_repository.dart';
import 'local_backup_service.dart';
import 'local_storage_helper.dart';
import '../globals.dart';

/// AuthService uses Firebase Auth for authentication, and syncs
/// the JSON Web Token to InsForge for backend queries.
class AuthService {
  static bool get isFirebaseReady => Firebase.apps.isNotEmpty;
  static FirebaseAuth get _auth => FirebaseAuth.instance;
  static final InsForgeClient _client = InsForgeClient.instance;
  static bool _googleInitialized = false;
  static Future<void>? _googleInitFuture;

  /// Null-safe current Firebase user that will never throw `[core/not-initialized]`.
  static User? get currentFirebaseUser =>
      isFirebaseReady ? FirebaseAuth.instance.currentUser : null;

  /// Ensures Firebase Core is initialized before auth operations even if cold
  /// startup skipped or timed out.
  static Future<void> ensureFirebaseReady() async {
    if (isFirebaseReady) return;
    if (!EnvConfig.hasFirebaseConfig) {
      throw Exception(
        'Firebase authentication is not configured for this build.',
      );
    }
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  /// Idempotently initializes [GoogleSignIn.instance] once with the build's
  /// OAuth Web Client ID (`GOOGLE_WEB_CLIENT_ID`).
  static Future<void> ensureGoogleSignInInitialized() async {
    if (_googleInitialized) return;
    const webClientId = EnvConfig.googleWebClientId;
    if (webClientId.isEmpty) {
      throw Exception('Google Sign-In is not configured for this build.');
    }
    final inFlight = _googleInitFuture;
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final future = GoogleSignIn.instance.initialize(
      clientId: kIsWeb ? webClientId : null,
      serverClientId: kIsWeb ? null : webClientId,
    );
    _googleInitFuture = future;
    try {
      await future;
      _googleInitialized = true;
    } finally {
      _googleInitFuture = null;
    }
  }

  // Sync Firebase user state to InsForgeClient
  static Future<void> _syncToInsForge(User? fbUser) async {
    if (fbUser == null) {
      _client.setSession(null, null);
    } else {
      final token = await fbUser.getIdToken();
      final insUser = InsForgeUser(
        id: fbUser.uid,
        email: fbUser.email,
        phone: fbUser.phoneNumber,
        name: fbUser.displayName,
      );
      _client.setSession(token, insUser);
    }
  }

  /// Initialize Auth state, should be called during app startup
  static Future<void> initialize() async {
    try {
      await ensureGoogleSignInInitialized();
    } catch (e) {
      CrashShieldService.instance.recordError('auth_init', e);
    }
    if (!isFirebaseReady) {
      CrashShieldService.instance.recordError(
        'auth_init',
        'Firebase not initialized — skipping Auth token sync',
      );
      return;
    }
    // Listen to token changes to keep InsForge synced
    _auth.idTokenChanges().listen((User? user) {
      _syncToInsForge(user);
    });
    // Await initial sync
    await _syncToInsForge(_auth.currentUser);
  }

  // ─── Email / Password (Firebase) ───────────────────────────────────────────

  static String friendlyAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Incorrect email or password. Please verify your credentials or tap "Forgot Password?" to reset.';
      case 'email-already-in-use':
        return 'This email address is already registered. Please log in or tap "Forgot Password?".';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact TokenX support.';
      case 'too-many-requests':
        return 'Too many failed login attempts. Please wait a few moments and try again.';
      case 'network-request-failed':
        return 'Network connection error. Please check your internet connection.';
      case 'weak-password':
        return 'The password is too weak. Please use at least 6 characters.';
      case 'account-exists-with-different-credential':
        return 'An account with this email already exists using a different sign-in method. Please sign in with that method.';
      default:
        return e.message ?? 'Authentication failed. Please verify your details and try again.';
    }
  }

  static Future<InsForgeSession> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String phone = '',
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
      await cred.user?.updateDisplayName(fullName);
      await _syncToInsForge(cred.user);
      final token = await cred.user?.getIdToken() ?? '';
      return InsForgeSession(
        accessToken: token, 
        user: InsForgeUser(id: cred.user!.uid, email: cred.user!.email, phone: cred.user!.phoneNumber),
      );
    } on FirebaseAuthException catch (e) {
      throw Exception(friendlyAuthError(e));
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }

  static Future<InsForgeSession> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(email: email, password: password);
      await _syncToInsForge(cred.user);
      final token = await cred.user?.getIdToken() ?? '';
      try {
        await LocalStorageHelper.setString('is_logged_in', 'true');
        if (cred.user != null) {
          await LocalStorageHelper.setString('user_id', cred.user!.uid);
          if (cred.user!.email != null) await LocalStorageHelper.setString('user_email', cred.user!.email!);
        }
      } catch (_) {}
      return InsForgeSession(
        accessToken: token, 
        user: InsForgeUser(id: cred.user!.uid, email: cred.user!.email, phone: cred.user!.phoneNumber),
      );
    } on FirebaseAuthException catch (e) {
      throw Exception(friendlyAuthError(e));
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }

  // ─── Password Reset (Firebase) ─────────────────────────────────────────────

  /// Sends a password reset email to [email].
  static Future<void> sendPasswordResetEmail(String email) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty) {
      throw Exception('Please enter your email address.');
    }
    try {
      await _auth.sendPasswordResetEmail(email: cleanEmail);
    } on FirebaseAuthException catch (e) {
      throw Exception(friendlyAuthError(e));
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }

  /// Confirms password reset using action [code] (from email link) and [newPassword].
  static Future<void> confirmPasswordReset({
    required String code,
    required String newPassword,
  }) async {
    final cleanCode = code.trim();
    if (cleanCode.isEmpty) {
      throw Exception('Please enter the reset code from your email link.');
    }
    if (newPassword.length < 6) {
      throw Exception('Password must be at least 6 characters long.');
    }
    try {
      await _auth.confirmPasswordReset(
        code: cleanCode,
        newPassword: newPassword,
      );
    } on FirebaseAuthException catch (e) {
      throw Exception(friendlyAuthError(e));
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }

  /// Updates current authenticated user's password directly.
  static Future<void> updatePassword(String newPassword) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('User is not signed in.');
    }
    if (newPassword.length < 6) {
      throw Exception('Password must be at least 6 characters long.');
    }
    try {
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw Exception(friendlyAuthError(e));
    } catch (e) {
      throw Exception(e.toString().replaceAll('Exception: ', ''));
    }
  }

  // ─── Google Sign-In (Firebase) ──────────────────────────────────────────────

  /// Maps Google Sign-In and Firebase credential exceptions to concise,
  /// consumer-friendly messages (<= 160 chars) that CrashShield preserves cleanly.
  static String friendlyGoogleSignInError(Object error) {
    if (error is GoogleSignInException) {
      final desc = (error.description ?? '').toLowerCase();
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
          return 'Google Sign-In was cancelled. Please try again or use WhatsApp or Email.';
        case GoogleSignInExceptionCode.interrupted:
          return 'Google Sign-In was interrupted. Please try again.';
        case GoogleSignInExceptionCode.uiUnavailable:
          return 'Unable to open Google account selector right now. Please try again.';
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          return 'Google Sign-In is unavailable on this build. Please use WhatsApp or Email.';
        case GoogleSignInExceptionCode.userMismatch:
          return 'Selected Google account did not match. Please try again.';
        case GoogleSignInExceptionCode.unknownError:
          if (desc.contains('no credential')) {
            return 'No Google account found on this device. Add one in Settings or use WhatsApp/Email.';
          }
          return 'Google Sign-In could not complete right now. Please try again or use WhatsApp/Email.';
      }
    }
    if (error is FirebaseAuthException) {
      final code = error.code.toLowerCase();
      if (code == 'web-context-canceled' ||
          code == 'user-cancelled' ||
          code == 'cancelled-popup-request' ||
          code == 'popup-closed-by-user' ||
          code == 'canceled' ||
          code == 'error_canceled') {
        return 'Google Sign-In was cancelled. Please try again or use WhatsApp or Email.';
      }
      if (code == 'web-context-already-presented') {
        return 'Google Sign-In is already open. Please finish signing in.';
      }
      if (code == 'network-request-failed') {
        return 'Unable to connect right now. Please check your internet connection and try again.';
      }
      if (code == 'account-exists-with-different-credential') {
        return 'An account with this email already exists. Please log in with Email and Password.';
      }
      if (code == 'operation-not-allowed') {
        return 'Google Sign-In is not enabled yet. Please sign in using WhatsApp or Email.';
      }
      if (code == 'invalid-app-credential' ||
          code == 'unauthorized-domain' ||
          code == 'internal-error') {
        return 'Google Sign-In is temporarily unavailable. Please try WhatsApp or Email.';
      }
      final rawMsg = (error.message ?? '').toLowerCase();
      if (rawMsg.contains('package certificate hash') ||
          rawMsg.contains('invalid_cert_hash') ||
          rawMsg.contains('cert_hash')) {
        return 'Google Sign-In could not verify this app build. Please try again or use WhatsApp or Email.';
      }
      return friendlyAuthError(error);
    }
    return CrashShieldService.friendlyUserMessage(
      error,
      fallback: 'Google Sign-In failed. Please try again.',
    );
  }

  /// Determines whether a native Android Credential Manager failure should
  /// seamlessly fall back to Firebase browser OAuth (`signInWithProvider`).
  ///
  /// Genuine user cancellations (back press / tap outside) return `false` so
  /// we do not unexpectedly pop open a browser window; silent Play App Signing
  /// SHA-1 / reauth / configuration errors return `true`.
  @visibleForTesting
  static bool shouldFallbackToFirebaseOAuth(GoogleSignInException error) {
    if (error.code != GoogleSignInExceptionCode.canceled) {
      return true;
    }
    final desc = (error.description ?? '').trim().toLowerCase();
    if (desc.isEmpty) return true;
    const configFailureHints = [
      'reauth',
      '[16]',
      '28444',
      'developer',
      'configuration',
      'no credential',
      'cannot find a matching credential',
      'sha',
    ];
    for (final hint in configFailureHints) {
      if (desc.contains(hint)) return true;
    }
    const explicitUserCancelHints = [
      'user cancel',
      'canceled by user',
      'cancelled by user',
      'dismissed',
    ];
    for (final hint in explicitUserCancelHints) {
      if (desc.contains(hint)) return false;
    }
    return true;
  }

  static Future<InsForgeSession> _finalizeGoogleFirebaseSignIn(
    User fbUser, {
    String? fallbackEmail,
    String? fallbackName,
  }) async {
    // Keep InsForge synced with the authenticated user.
    await _syncToInsForge(fbUser);
    final token = await fbUser.getIdToken() ?? '';
    final resolvedEmail =
        (fbUser.email != null && fbUser.email!.trim().isNotEmpty)
            ? fbUser.email!.trim()
            : (fallbackEmail ?? '').trim();
    final resolvedName =
        (fbUser.displayName != null && fbUser.displayName!.trim().isNotEmpty)
            ? fbUser.displayName!.trim()
            : fallbackName?.trim();
    if (resolvedEmail.isNotEmpty) userEmail = resolvedEmail;
    if (resolvedName != null && resolvedName.isNotEmpty) {
      userFullName = resolvedName;
      userName = userFullName.split(' ').first;
    }
    if (fbUser.phoneNumber != null && fbUser.phoneNumber!.isNotEmpty) {
      userPhone = fbUser.phoneNumber!;
    }
    try {
      await LocalStorageHelper.setString('is_logged_in', 'true');
      await LocalStorageHelper.setString('user_id', fbUser.uid);
      if (resolvedEmail.isNotEmpty) {
        await LocalStorageHelper.setString('user_email', resolvedEmail);
      }
      if (userFullName.isNotEmpty) {
        await LocalStorageHelper.setString('user_full_name', userFullName);
      }
      if (userPhone.isNotEmpty) {
        await LocalStorageHelper.setString('user_phone', userPhone);
      }
    } catch (_) {}
    return InsForgeSession(
      accessToken: token,
      user: InsForgeUser(
        id: fbUser.uid,
        email: resolvedEmail,
        phone: fbUser.phoneNumber,
        name: resolvedName,
      ),
    );
  }

  static Future<InsForgeSession> _signInWithGoogleViaFirebaseOAuth() async {
    final googleProvider = GoogleAuthProvider()
      ..addScope('email')
      ..addScope('profile')
      ..setCustomParameters(const {'prompt': 'select_account'});

    final UserCredential cred = kIsWeb
        ? await _auth.signInWithPopup(googleProvider)
        : await _auth.signInWithProvider(googleProvider);

    final fbUser = cred.user;
    if (fbUser == null) {
      throw Exception('Google did not return a user session. Please try again.');
    }
    return _finalizeGoogleFirebaseSignIn(fbUser);
  }

  /// Validates decoded claims from Google's `oauth2.googleapis.com/tokeninfo`
  /// response before accepting a direct native Google Sign-In session.
  @visibleForTesting
  static Map<String, String>? parseAndValidateGoogleTokenClaims(
    Map<String, dynamic> claims, {
    required String expectedAudience,
    DateTime? now,
  }) {
    final iss = claims['iss']?.toString().trim() ?? '';
    if (iss.isNotEmpty &&
        iss != 'https://accounts.google.com' &&
        iss != 'accounts.google.com') {
      return null;
    }

    final aud = claims['aud']?.toString().trim() ?? '';
    if (expectedAudience.trim().isNotEmpty && aud != expectedAudience.trim()) {
      return null;
    }

    final emailVerified = claims['email_verified'];
    if (emailVerified != true &&
        emailVerified?.toString().toLowerCase() != 'true') {
      return null;
    }

    final expRaw = claims['exp'];
    if (expRaw != null) {
      final expSec = expRaw is num
          ? expRaw.toInt()
          : int.tryParse(expRaw.toString());
      final currentSec =
          (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
      if (expSec == null || expSec <= currentSec) {
        return null;
      }
    }

    final sub = claims['sub']?.toString().trim() ?? '';
    final email = claims['email']?.toString().trim() ?? '';
    if (sub.isEmpty || email.isEmpty) {
      return null;
    }

    final name = claims['name']?.toString().trim() ?? '';
    return {
      'sub': sub,
      'email': email,
      'name': name,
    };
  }

  /// Completes Google Sign-In directly using the verified ID token issued by
  /// Android Credential Manager (`GoogleSignIn.instance.authenticate()`),
  /// bypassing Firebase's Android certificate-hash check while still verifying
  /// the token with Google's official `tokeninfo` endpoint.
  static Future<InsForgeSession> _signInWithVerifiedGoogleIdToken({
    required GoogleSignInAccount googleUser,
    required String idToken,
  }) async {
    final uri = Uri.https('oauth2.googleapis.com', '/tokeninfo', {
      'id_token': idToken,
    });
    final res = await http.get(uri).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw Exception('Google Sign-In verification failed. Please try again.');
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Google Sign-In verification failed. Please try again.');
    }

    final verified = parseAndValidateGoogleTokenClaims(
      decoded,
      expectedAudience: EnvConfig.googleWebClientId,
    );
    if (verified == null) {
      throw Exception(
        'Google Sign-In token could not be verified. Please try again.',
      );
    }

    final sub = verified['sub']!;
    final verifiedEmail = verified['email']!;
    final verifiedName = (verified['name'] ?? '').isNotEmpty
        ? verified['name']!
        : (googleUser.displayName ?? '').trim();

    final googleUuid = firebaseUidToUuid('google:$sub');
    Map<String, dynamic>? existingProfile;
    try {
      existingProfile = await ProfileRepository().getById(
        googleUuid,
        email: verifiedEmail,
      );
    } catch (_) {}

    final resolvedId = (existingProfile?['id']?.toString().isNotEmpty == true)
        ? existingProfile!['id'].toString()
        : googleUuid;
    final resolvedName =
        (existingProfile?['full_name']?.toString().trim().isNotEmpty == true)
            ? existingProfile!['full_name'].toString().trim()
            : verifiedName;
    final resolvedPhone = existingProfile?['phone']?.toString().trim();
    final resolvedCity = existingProfile?['city']?.toString().trim();

    setCurrentSessionUser(
      id: resolvedId,
      email: verifiedEmail,
      phone: (resolvedPhone != null && resolvedPhone.isNotEmpty)
          ? resolvedPhone
          : null,
      name: resolvedName.isNotEmpty ? resolvedName : null,
      city: (resolvedCity != null && resolvedCity.isNotEmpty)
          ? resolvedCity
          : null,
    );

    final user = InsForgeUser(
      id: resolvedId,
      email: verifiedEmail,
      phone: (resolvedPhone != null && resolvedPhone.isNotEmpty)
          ? resolvedPhone
          : null,
      name: resolvedName.isNotEmpty ? resolvedName : null,
    );
    final session = InsForgeSession(
      accessToken: 'google-token-$resolvedId',
      user: user,
    );
    _client.setSession(session.accessToken, user);
    return session;
  }

  static Future<InsForgeSession> signInWithGoogle({bool isLogin = false}) async {
    GoogleSignInAccount? pickedGoogleUser;
    String? pickedIdToken;

    try {
      if (!kIsWeb && EnvConfig.googleWebClientId.isNotEmpty) {
        await ensureGoogleSignInInitialized();
        if (GoogleSignIn.instance.supportsAuthenticate()) {
          final GoogleSignInAccount googleUser =
              await GoogleSignIn.instance.authenticate();
          final GoogleSignInAuthentication googleAuth =
              googleUser.authentication;
          final idToken = googleAuth.idToken;
          if (idToken != null && idToken.trim().isNotEmpty) {
            pickedGoogleUser = googleUser;
            pickedIdToken = idToken.trim();
            try {
              await ensureFirebaseReady();
              final credential =
                  GoogleAuthProvider.credential(idToken: pickedIdToken);
              final cred = await _auth.signInWithCredential(credential);
              final fbUser = cred.user;
              if (fbUser == null) {
                throw Exception(
                  'Google did not return a user session. Please try again.',
                );
              }
              return _finalizeGoogleFirebaseSignIn(
                fbUser,
                fallbackEmail: googleUser.email,
                fallbackName: googleUser.displayName,
              );
            } on FirebaseAuthException catch (e, st) {
              CrashShieldService.instance.recordError(
                'google_signin_firebase:${e.code}',
                e,
                st,
              );
              final code = e.code.toLowerCase();
              if (code == 'user-disabled' ||
                  code == 'account-exists-with-different-credential') {
                throw Exception(friendlyGoogleSignInError(e));
              }
              // Fall back to Google-verified native ID token session so builds
              // without google-services.json / matching Firebase cert hash work.
              return await _signInWithVerifiedGoogleIdToken(
                googleUser: googleUser,
                idToken: pickedIdToken,
              );
            } catch (e, st) {
              CrashShieldService.instance.recordError(
                'google_signin_firebase_fallback',
                e,
                st,
              );
              return await _signInWithVerifiedGoogleIdToken(
                googleUser: pickedGoogleUser,
                idToken: pickedIdToken,
              );
            }
          }
        }
      }
    } on GoogleSignInException catch (e, st) {
      CrashShieldService.instance.recordError(
        'google_signin:${e.code.name}',
        '${e.code.name}: ${e.description ?? e.toString()}',
        st,
      );
      if (!shouldFallbackToFirebaseOAuth(e)) {
        throw Exception(friendlyGoogleSignInError(e));
      }
    } catch (e, st) {
      if (pickedGoogleUser != null && pickedIdToken != null) {
        CrashShieldService.instance.recordError('google_signin_verify', e, st);
        throw Exception(friendlyGoogleSignInError(e));
      }
      CrashShieldService.instance.recordError('google_signin_native', e, st);
    }

    try {
      await ensureFirebaseReady();
      return await _signInWithGoogleViaFirebaseOAuth();
    } on FirebaseAuthException catch (e, st) {
      CrashShieldService.instance.recordError(
        'google_signin_oauth:${e.code}',
        e,
        st,
      );
      throw Exception(friendlyGoogleSignInError(e));
    } catch (e, st) {
      CrashShieldService.instance.recordError('google_signin_oauth', e, st);
      throw Exception(friendlyGoogleSignInError(e));
    }
  }

  // ─── Phone OTP (Firebase) ──────────────────────────────────────────────────

  /// Sends an OTP to [phoneNumber].
  static Future<void> sendPhoneOtp({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function(String error) onError,
    bool isLogin = false,
  }) async {
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        verificationCompleted: (PhoneAuthCredential credential) async {
          // Auto-resolution (Android)
          try {
            final cred = await _auth.signInWithCredential(credential);
            final isNewUser = cred.additionalUserInfo?.isNewUser ?? false;

            if (isLogin && isNewUser) {
              await cred.user?.delete();
              await _auth.signOut();
              throw Exception('No account found. Please register first.');
            }
            if (!isLogin && !isNewUser) {
              await _auth.signOut();
              throw Exception('Account already exists. Please log in.');
            }

            await _syncToInsForge(cred.user);
          } catch (e) {
            debugPrint('verifyPhoneNumber verificationCompleted error: $e');
            onError(e.toString());
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          debugPrint('verifyPhoneNumber verificationFailed: ${e.code} | ${e.message}');
          onError(e.message ?? 'Verification failed');
        },
        codeSent: (String verificationId, int? resendToken) {
          onCodeSent(verificationId);
        },
        codeAutoRetrievalTimeout: (String verificationId) {},
      );
    } catch (e, st) {
      debugPrint('verifyPhoneNumber unexpected error: $e\n$st');
      onError(e.toString());
    }
  }

  /// Verifies the OTP entered by the user.
  static Future<InsForgeSession> verifyPhoneOtp({
    required String verificationId,
    required String otp,
    String? phoneNumber,
    bool isLogin = false,
  }) async {
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: otp,
    );
    final cred = await _auth.signInWithCredential(credential);
    final isNewUser = cred.additionalUserInfo?.isNewUser ?? false;

    if (isLogin && isNewUser) {
      await cred.user?.delete();
      await _auth.signOut();
      throw Exception('No account found. Please register first.');
    }
    if (!isLogin && !isNewUser) {
      await _auth.signOut();
      throw Exception('Account already exists. Please log in.');
    }

    await _syncToInsForge(cred.user);
    final token = await cred.user?.getIdToken() ?? '';
    try {
      await LocalStorageHelper.setString('is_logged_in', 'true');
      if (cred.user != null) {
        await LocalStorageHelper.setString('user_id', cred.user!.uid);
        if (cred.user!.phoneNumber != null) await LocalStorageHelper.setString('user_phone', cred.user!.phoneNumber!);
        if (cred.user!.email != null) await LocalStorageHelper.setString('user_email', cred.user!.email!);
      }
    } catch (_) {}
    return InsForgeSession(
      accessToken: token, 
      user: InsForgeUser(id: cred.user!.uid, email: cred.user!.email, phone: cred.user!.phoneNumber),
    );
  }

  // ─── WhatsApp OTP Auth (WasenderAPI) ───────────────────────────────────────

  /// Sends a 6-digit verification code to the user's WhatsApp number.
  static Future<String> sendWhatsAppOtp({
    required String phoneNumber,
    bool isLogin = false,
  }) async {
    return await WhatsAppService.sendOtp(
      phone: phoneNumber,
      purpose: isLogin ? 'login' : 'register',
    );
  }

  /// Verifies WhatsApp OTP and establishes the user session.
  static Future<InsForgeSession> verifyWhatsAppOtp({
    required String phoneNumber,
    required String otp,
    bool isLogin = false,
  }) async {
    final isValid = await WhatsAppService.verifyOtp(
      phone: phoneNumber,
      code: otp,
    );
    if (!isValid) {
      throw Exception('Invalid or expired OTP code.');
    }

    final cleanPhone = WhatsAppService.normalizePhoneNumber(phoneNumber);
    
    // Check if profile exists by phone number
    final profile = await ProfileRepository().getByPhone(cleanPhone);

    // If an existing account has this phone (e.g. factower@gmail.com with phone 7772084653),
    // LOG IN TO THAT EXACT EXISTING ACCOUNT! Never create a new duplicate account!
    final userId = profile != null
        ? (profile['id'] as String)
        : firebaseUidToUuid('wa:$cleanPhone');

    final user = InsForgeUser(
      id: userId,
      phone: profile != null ? (profile['phone'] ?? cleanPhone) : cleanPhone,
      name: profile?['full_name'],
      email: profile?['email'],
    );

    final session = InsForgeSession(
      accessToken: 'wa-token-$userId',
      user: user,
    );

    _client.setSession(session.accessToken, user);
    userPhone = profile != null ? (profile['phone'] ?? cleanPhone) : cleanPhone;

    if (profile != null) {
      if (profile['full_name'] != null && profile['full_name'].toString().isNotEmpty) {
        userFullName = profile['full_name'];
        userName = userFullName.split(' ').first;
      }
      if (profile['email'] != null && profile['email'].toString().isNotEmpty) {
        userEmail = profile['email'];
      }
      if (profile['city'] != null) userCity = profile['city'];
      if (profile['upi_id'] != null) userUpiId = profile['upi_id'];
    }

    // Persist WhatsApp session to storage immediately for cold start restoration
    try {
      await LocalStorageHelper.setString('is_logged_in', 'true');
      await LocalStorageHelper.setString('user_id', userId);
      await LocalStorageHelper.setString('user_phone', userPhone);
      if (userFullName.isNotEmpty) await LocalStorageHelper.setString('user_full_name', userFullName);
      if (userEmail.isNotEmpty) await LocalStorageHelper.setString('user_email', userEmail);
      if (userCity.isNotEmpty) await LocalStorageHelper.setString('user_city', userCity);
    } catch (_) {}

    return session;
  }

  /// Sets the active session user and syncs globals (used when linking accounts by phone)
  static void setCurrentSessionUser({
    required String id,
    String? email,
    String? phone,
    String? name,
    String? city,
  }) {
    final user = InsForgeUser(
      id: id,
      email: email,
      phone: phone,
      name: name,
    );
    _client.setSession('session-$id', user);
    if (name != null && name.isNotEmpty) {
      userFullName = name;
      userName = name.split(' ').first;
    }
    if (email != null && email.isNotEmpty) userEmail = email;
    if (phone != null && phone.isNotEmpty) userPhone = phone;
    if (city != null && city.isNotEmpty) userCity = city;

    try {
      LocalStorageHelper.setString('is_logged_in', 'true');
      LocalStorageHelper.setString('user_id', id);
      if (name != null && name.isNotEmpty) LocalStorageHelper.setString('user_full_name', name);
      if (email != null && email.isNotEmpty) LocalStorageHelper.setString('user_email', email);
      if (phone != null && phone.isNotEmpty) LocalStorageHelper.setString('user_phone', phone);
      if (city != null && city.isNotEmpty) LocalStorageHelper.setString('user_city', city);
    } catch (_) {}
  }

  // ─── Phone Number Linking on Profile ───────────────────────────────────────

  static Future<void> updatePhone(String phoneNumber) async {
    throw UnimplementedError('updatePhone not implemented for MVP');
  }

  static Future<void> verifyPhoneUpdateOTP(
      String phoneNumber, String token) async {
    throw UnimplementedError('verifyPhoneUpdateOTP not implemented for MVP');
  }

  // ─── Sign Out ───────────────────────────────────────────────────────────────

  static Future<void> signOut() async {
    if (isFirebaseReady) {
      await _auth.signOut();
    }
    // Also sign out from Google (google_sign_in v7)
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    await _syncToInsForge(null);
    await clearProviderMembershipState();
    await LocalBackupService.instance.clearProviderCaches();
    try {
      await LocalStorageHelper.setString('is_logged_in', 'false');
      await LocalStorageHelper.setString('user_id', '');
      await LocalStorageHelper.setString('user_email', '');
      await LocalStorageHelper.setString('user_phone', '');
      await LocalStorageHelper.setString('user_full_name', '');
      await LocalStorageHelper.setString('user_city', '');
    } catch (_) {}
  }

  // ─── Helpers ────────────────────────────────────────────────────────────────

  /// Returns the currently signed-in InsForge user.
  static InsForgeUser? get currentUser {
    return _client.currentUser;
  }
}
