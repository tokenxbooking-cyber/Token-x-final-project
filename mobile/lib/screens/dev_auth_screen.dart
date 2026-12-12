import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/auth_service.dart';
import '../services/env_config.dart';
import '../services/insforge_repository.dart';
import '../services/crash_shield_service.dart';
import '../globals.dart';
import 'home_screen.dart';
import 'provider_dashboard_screen.dart';
import 'role_selection_screen.dart';

class DevAuthScreen extends StatefulWidget {
  const DevAuthScreen({super.key});

  @override
  State<DevAuthScreen> createState() => _DevAuthScreenState();
}

class _DevAuthScreenState extends State<DevAuthScreen> {
  bool _isLoading = false;
  String _statusText = '';

  Future<void> _devLogin(bool isCustomer) async {
    const password = EnvConfig.devTestPassword;
    if (password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Set DEV_TEST_PASSWORD in .env.local to use Dev Auth.'),
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _statusText = 'Authenticating as ${isCustomer ? 'Customer' : 'Provider'}...';
    });

    final email = isCustomer ? 'dev-customer@test.local' : 'dev-provider@test.local';
    final fullName = isCustomer ? 'Dev Customer' : 'Dev Provider';
    final phone = isCustomer ? '5550000001' : '5550000002';

    try {
      // 1. Try to sign in
      try {
        await AuthService.signInWithEmail(email: email, password: password);
      } catch (e) {
        if (e.toString().toLowerCase().contains('invalid') || e.toString().toLowerCase().contains('not found')) {
          // 2. If it fails due to not existing, sign them up
          setState(() => _statusText = 'Creating dev account...');
          await AuthService.signUpWithEmail(
            email: email,
            password: password,
            fullName: fullName,
            phone: phone,
          );
          
          // They should be logged in automatically,
          // but just to be sure we can sign in again if the session is somehow missing.
          if (AuthService.currentUser == null) {
            await AuthService.signInWithEmail(email: email, password: password);
          }
        } else {
          rethrow;
        }
      }

      // 3. Update global role state
      selectedRole = isCustomer ? 'Customer' : 'Individual Service Provider';

      if (!mounted) return;

      // 4. Navigate
      if (isCustomer) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const HomeScreen()),
        );
      } else {
        // Check if this provider has already completed profile setup
        final user = AuthService.currentUser;
        if (user != null) {
          final existing = await ProviderRepository().getByProfileId(user.id);
          if (existing != null) {
            // Returning provider — go straight to dashboard
            if (!mounted) return;
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const ProviderDashboardScreen()),
            );
          } else {
            // New provider — must complete profile setup to create real data
            if (!mounted) return;
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const RoleSelectionScreen()),
            );
          }
        }
      }

    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'dev_auth',
              e,
              stack: st,
              fallback: 'Sign in failed. Please try again.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        title: Text('DEVELOPMENT MODE', style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.engineering, size: 64, color: Color(0xFF003D9B)),
              const SizedBox(height: 16),
              Text(
                'Auth Bypass Active',
                style: GoogleFonts.poppins(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Select a role to automatically sign in or register a development account.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 14, color: Colors.grey[700]),
              ),
              const SizedBox(height: 48),
              if (_isLoading) ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(_statusText, style: GoogleFonts.poppins()),
              ] else ...[
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.person),
                    label: const Text('Login as Dev Customer'),
                    onPressed: () => _devLogin(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0052CC),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.store),
                    label: const Text('Login as Dev Provider'),
                    onPressed: () => _devLogin(false),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
