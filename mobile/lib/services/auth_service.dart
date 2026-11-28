import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'crash_shield_service.dart';
import 'env_config.dart';
import 'insforge_client.dart';
import 'whatsapp_service.dart';
import 'insforge_repository.dart';
import 'local_storage_helper.dart';
import '../globals.dart';

/// AuthService uses Firebase Auth for authentication, and syncs
/// the JSON Web Token to InsForge for backend queries.
class AuthService {
  static bool get isFirebaseReady => Firebase.apps.isNotEmpty;
  static FirebaseAuth get _auth => FirebaseAuth.instance;
  static final InsForgeClient _client = InsForgeClient.instance;

  /// Null-safe current Firebase user that will never throw `[core/not-initialized]`.
  static User? get currentFirebaseUser =>
      isFirebaseReady ? FirebaseAuth.instance.currentUser : null;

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
    const webClientId = EnvConfig.googleWebClientId;
    if (webClientId.isNotEmpty) {
      await GoogleSignIn.instance.initialize(
        clientId: kIsWeb ? webClientId : null,
        serverClientId: kIsWeb ? null : webClientId,
      );
    } else {
      CrashShieldService.instance.recordError(
        'auth_init',
        'GOOGLE_WEB_CLIENT_ID is not configured',
      );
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

  static Future<InsForgeSession> signInWithGoogle({bool isLogin = false}) async {
    try {
      // google_sign_in v7: use authenticate() — throws GoogleSignInException on cancel
      final GoogleSignInAccount googleUser = await GoogleSignIn.instance.authenticate();

      // Obtain the auth details (only idToken available in v7)
      final GoogleSignInAuthentication googleAuth = googleUser.authentication;

      // Create a Firebase credential using the Google ID token
      final credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      // Sign in to Firebase
      final cred = await _auth.signInWithCredential(credential);
      final fbUser = cred.user!;

      // Keep InsForge synced with the authenticated user
      await _syncToInsForge(fbUser);
      final token = await fbUser.getIdToken() ?? '';
      try {
        await LocalStorageHelper.setString('is_logged_in', 'true');
        await LocalStorageHelper.setString('user_id', fbUser.uid);
        if (fbUser.email != null) await LocalStorageHelper.setString('user_email', fbUser.email!);
        if (fbUser.displayName != null) await LocalStorageHelper.setString('user_full_name', fbUser.displayName!);
        if (fbUser.phoneNumber != null) await LocalStorageHelper.setString('user_phone', fbUser.phoneNumber!);
      } catch (_) {}
      return InsForgeSession(
        accessToken: token,
        user: InsForgeUser(
          id: fbUser.uid,
          email: fbUser.email ?? googleUser.email,
          phone: fbUser.phoneNumber,
          name: fbUser.displayName ?? googleUser.displayName,
        ),
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw Exception(
          'Google Sign-In was cancelled. If this closed automatically after selecting an account, please ensure the SHA-1 fingerprint (9C:68:EC:37:85:6C:78:67:CD:BB:8C:53:07:C4:CF:33:C0:DB:2A:C9) is added to your Firebase Console under Project Settings -> Android App.',
        );
      }
      rethrow;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'account-exists-with-different-credential') {
        throw Exception(
          'An account with this email already exists using Email/Password. Please log in with your email and password.',
        );
      }
      rethrow;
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
