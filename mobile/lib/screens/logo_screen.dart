import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'onboarding_screen.dart';
import 'role_selection_screen.dart';
import 'home_screen.dart';
import 'provider_dashboard_screen.dart';
import 'provider_profile_setup_screen.dart';
import '../globals.dart';
import '../services/insforge_repository.dart';
import '../services/local_storage_helper.dart';
import '../services/auth_service.dart';
import 'dev_auth_screen.dart';

class LogoScreen extends StatefulWidget {
  const LogoScreen({super.key});

  @override
  State<LogoScreen> createState() => _LogoScreenState();
}

class _LogoScreenState extends State<LogoScreen> {
  @override
  void initState() {
    super.initState();
    _startSessionCheck();
  }

  void _startSessionCheck() {
    Future.microtask(() async {
      final startTime = DateTime.now();

      if (kDebugMode && kDevelopmentAuthBypass) {
        _navigateWithFade(const DevAuthScreen());
        return;
      }

      Widget destination;
      bool hasLocalSession = false;
      String savedRole = 'Customer';

      try {
        // 1. Read persistent storage session keys first (instant disk file / memory read)
        final isLoggedIn = await LocalStorageHelper.getString('is_logged_in');
        final savedUserId = await LocalStorageHelper.getString('user_id') ?? '';
        final savedEmail = await LocalStorageHelper.getString('user_email') ?? '';
        final savedFullName = await LocalStorageHelper.getString('user_full_name') ?? '';
        final savedPhone = await LocalStorageHelper.getString('user_phone') ?? '';
        final savedCity = await LocalStorageHelper.getString('user_city') ?? '';
        savedRole = await LocalStorageHelper.getString('last_active_role') ?? 'Customer';

        // An explicit sign-out sets is_logged_in = 'false'
        final isExplicitlyLoggedOut = (isLoggedIn == 'false');

        // A user is authenticated if local persistent credentials exist and user hasn't explicitly logged out
        hasLocalSession = !isExplicitlyLoggedOut && (
          isLoggedIn == 'true' ||
          savedUserId.isNotEmpty ||
          savedEmail.isNotEmpty ||
          savedPhone.isNotEmpty ||
          savedFullName.isNotEmpty
        );

        // 2. Check Firebase Auth safely only if Firebase initialized
        User? fbUser = AuthService.currentFirebaseUser;
        if (!hasLocalSession &&
            fbUser == null &&
            !isExplicitlyLoggedOut &&
            AuthService.isFirebaseReady) {
          try {
            fbUser = await FirebaseAuth.instance
                .authStateChanges()
                .firstWhere((u) => u != null)
                .timeout(const Duration(milliseconds: 1500), onTimeout: () => null);
          } catch (_) {
            fbUser = null;
          }
        }

        final isAuthenticated = hasLocalSession || (fbUser != null);

        if (isAuthenticated) {
          // Hydrate in-memory globals immediately from cached storage
          if (savedFullName.isNotEmpty) {
            userFullName = savedFullName;
            userName = userFullName.split(' ').first;
          }
          if (savedEmail.isNotEmpty) userEmail = savedEmail;
          if (savedPhone.isNotEmpty) userPhone = savedPhone;
          if (savedCity.isNotEmpty) userCity = savedCity;
          selectedRole = savedRole;

          final effectiveUid = (fbUser != null && fbUser.uid.isNotEmpty)
              ? fbUser.uid
              : (savedUserId.isNotEmpty
                  ? savedUserId
                  : (savedPhone.isNotEmpty ? firebaseUidToUuid('wa:$savedPhone') : 'local-user'));

          final effectiveEmail = (fbUser?.email != null && fbUser!.email!.isNotEmpty)
              ? fbUser.email!.trim()
              : savedEmail;

          AuthService.setCurrentSessionUser(
            id: effectiveUid,
            email: effectiveEmail,
            phone: savedPhone,
            name: userFullName,
            city: userCity,
          );

          // Reinforce storage persistence
          await LocalStorageHelper.setString('is_logged_in', 'true');
          await LocalStorageHelper.setString('user_id', effectiveUid);
          if (effectiveEmail.isNotEmpty) await LocalStorageHelper.setString('user_email', effectiveEmail);
          if (userFullName.isNotEmpty) await LocalStorageHelper.setString('user_full_name', userFullName);
          if (userPhone.isNotEmpty) await LocalStorageHelper.setString('user_phone', userPhone);
          if (userCity.isNotEmpty) await LocalStorageHelper.setString('user_city', userCity);
          await LocalStorageHelper.setString('last_active_role', selectedRole);
          await restoreCachedSearchLocation();

          bool providerMissingConfirmed = false;
          // Graceful non-blocking network sync
          try {
            final cleanEmail = effectiveEmail.trim();
            final profile = await ProfileRepository()
                .getById(effectiveUid, email: cleanEmail.isNotEmpty ? cleanEmail : null)
                .timeout(const Duration(milliseconds: 1400));

            if (profile != null) {
              if (profile['full_name'] != null && profile['full_name'].toString().isNotEmpty) {
                userFullName = profile['full_name'];
                userName = userFullName.split(' ').first;
                await LocalStorageHelper.setString('user_full_name', userFullName);
              }
              if (profile['email'] != null && profile['email'].toString().isNotEmpty) {
                userEmail = profile['email'];
                await LocalStorageHelper.setString('user_email', userEmail);
              }
              if (profile['phone'] != null && profile['phone'].toString().isNotEmpty) {
                userPhone = profile['phone'];
                await LocalStorageHelper.setString('user_phone', userPhone);
              }
              if (profile['city'] != null && profile['city'].toString().isNotEmpty) {
                userCity = profile['city'];
                await LocalStorageHelper.setString('user_city', userCity);
              }
            }

            if (savedRole == 'Individual Service Provider') {
              final authoritativeId = profile != null ? (profile['id'] as String) : effectiveUid;
              final provider = await ProviderRepository()
                  .getByProfileId(authoritativeId, email: cleanEmail.isNotEmpty ? cleanEmail : null)
                  .timeout(const Duration(milliseconds: 1200));

              if (provider != null) {
                if (provider['business_name'] != null && provider['business_name'].toString().isNotEmpty) {
                  userFullName = provider['business_name'];
                  userName = userFullName.split(' ').first;
                  await LocalStorageHelper.setString('user_full_name', userFullName);
                }
                if (provider['phone'] != null && provider['phone'].toString().isNotEmpty) {
                  userPhone = provider['phone'];
                  await LocalStorageHelper.setString('user_phone', userPhone);
                }
                if (provider['city'] != null && provider['city'].toString().isNotEmpty) {
                  userCity = provider['city'];
                  await LocalStorageHelper.setString('user_city', userCity);
                }
              } else {
                providerMissingConfirmed = true;
                await clearProviderMembershipState();
              }
            }
          } catch (e) {
            debugPrint('Graceful background profile sync in LogoScreen: $e');
          }

          if (selectedRole == 'Individual Service Provider') {
            destination = providerMissingConfirmed
                ? const ProviderProfileSetupScreen()
                : const ProviderDashboardScreen();
          } else {
            destination = const HomeScreen();
          }
        } else {
          // Not authenticated: check onboarding status
          final hasSeen = await LocalStorageHelper.getString('has_seen_onboarding');
          if (hasSeen == 'true') {
            destination = const RoleSelectionScreen();
          } else {
            destination = const OnboardingScreen();
          }
        }
      } catch (e) {
        debugPrint('LogoScreen session restoration error: $e');
        if (hasLocalSession) {
          destination = (savedRole == 'Individual Service Provider')
              ? const ProviderDashboardScreen()
              : const HomeScreen();
        } else {
          final hasSeen =
              await LocalStorageHelper.getString('has_seen_onboarding');
          destination = (hasSeen == 'true')
              ? const RoleSelectionScreen()
              : const OnboardingScreen();
        }
      }

      // Ensure smooth splash screen display for at least 2000ms
      final elapsed = DateTime.now().difference(startTime);
      const minDuration = Duration(milliseconds: 2000);
      if (elapsed < minDuration) {
        await Future.delayed(minDuration - elapsed);
      }

      if (!mounted) return;
      _navigateWithFade(destination);
    });
  }

  void _navigateWithFade(Widget destination) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => destination,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF001848),
      body: Stack(
        children: [
          // Centered Logo and Text
          Center(
            child: Image.asset(
              'assets/images/logo.png',
              width: 290,
            ).animate().fadeIn(duration: 800.ms, curve: Curves.easeOut).slideY(
                  begin: 0.2,
                  end: 0,
                  duration: 800.ms,
                  curve: Curves.easeOut,
                ),
          ),
          
          // Bottom Loading Dots
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: SizedBox(
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(3, (index) {
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      color: Color(0xFF0052CC),
                      shape: BoxShape.circle,
                    ),
                  )
                  .animate(
                    onPlay: (controller) => controller.repeat(),
                  )
                  .fade(
                    begin: 0.3, 
                    end: 1.0, 
                    duration: 400.ms, 
                    delay: (index * 200).ms,
                  )
                  .moveY(
                    begin: 0,
                    end: -15,
                    duration: 400.ms,
                    curve: Curves.easeInOutSine,
                  )
                  .then()
                  .fade(
                    begin: 1.0, 
                    end: 0.3, 
                    duration: 400.ms, 
                  )
                  .moveY(
                    begin: -15,
                    end: 0,
                    duration: 400.ms,
                    curve: Curves.easeInOutSine,
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
