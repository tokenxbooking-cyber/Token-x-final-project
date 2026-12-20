import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'register_screen.dart';
import 'home_screen.dart';
import 'provider_dashboard_screen.dart';
import 'provider_profile_setup_screen.dart';
import '../services/insforge_repository.dart';
import 'forgot_password_screen.dart';
import '../services/auth_service.dart';
import 'phone_auth_screen.dart';
import '../services/local_storage_helper.dart';
import '../services/crash_shield_service.dart';

import '../globals.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _obscurePassword = true;
  bool _isLoading = false;
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  Future<void> _handleLogin() async {
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter email and password')),
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
            final session = await AuthService.signInWithEmail(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      try {
        await LocalStorageHelper.setString('is_logged_in', 'true');
        await LocalStorageHelper.setString('user_id', session.user.id);
        await LocalStorageHelper.setString('user_email', _emailController.text.trim());
        await LocalStorageHelper.setString('last_active_role', selectedRole);
      } catch (_) {}
      if (!mounted) return;
      await _routeUserAfterLogin(session.user.id, email: _emailController.text.trim());
    } catch (e, st) {
      if (!mounted) return;
      final msg = CrashShieldService.instance.reportAndFormat(
        'email_login',
        e,
        stack: st,
        fallback: 'Login failed. Please check your credentials.',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: GoogleFonts.poppins(fontSize: 13, color: Colors.white),
          ),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() => _isLoading = true);
    try {
      final session = await AuthService.signInWithGoogle(isLogin: true);
      try {
        await LocalStorageHelper.setString('is_logged_in', 'true');
        await LocalStorageHelper.setString('user_id', session.user.id);
        if (session.user.email != null) await LocalStorageHelper.setString('user_email', session.user.email!);
        await LocalStorageHelper.setString('last_active_role', selectedRole);
      } catch (_) {}
      if (!mounted) return;
      await _routeUserAfterLogin(session.user.id, email: session.user.email);
    } catch (e, st) {
      if (!mounted) return;
      final msg = CrashShieldService.instance.reportAndFormat(
        'google_login',
        e,
        stack: st,
        fallback: 'Google sign-in failed. Please try again.',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: GoogleFonts.poppins(fontSize: 13, color: Colors.white),
          ),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }


  Future<void> _routeUserAfterLogin(String userId, {String? email}) async {
    try {
      final cleanEmail = (email != null && email.trim().isNotEmpty)
          ? email.trim()
          : (AuthService.currentUser?.email ?? userEmail);

      // 1. Fetch user profile and populate globals (unifies by ID, by Email, and by Phone)
      final profile = await ProfileRepository().getById(
        userId,
        email: cleanEmail,
        phone: userPhone.isNotEmpty ? userPhone : null,
      );
      final authoritativeId = profile != null ? (profile['id'] as String) : userId;

      if (profile != null) {
        if (profile['full_name'] != null && profile['full_name'].toString().isNotEmpty) {
          userFullName = profile['full_name'];
          userName = userFullName.split(' ').first;
        }
        if (profile['email'] != null) userEmail = profile['email'];
        if (profile['phone'] != null) userPhone = profile['phone'];
        if (profile['city'] != null) userCity = profile['city'];
      } else if (cleanEmail.isNotEmpty) {
        userEmail = cleanEmail;
      }

      // Persist active session to local storage for instant cold-start restoration
      await LocalStorageHelper.setString('is_logged_in', 'true');
      await LocalStorageHelper.setString('user_id', authoritativeId);
      await LocalStorageHelper.setString('user_email', cleanEmail);
      await LocalStorageHelper.setString('user_full_name', userFullName);
      await LocalStorageHelper.setString('user_phone', userPhone);
      await LocalStorageHelper.setString('user_city', userCity);

      // 2. If user explicitly chose Customer on Role Selection, ALWAYS honor it!
      if (selectedRole == 'Customer') {
        await LocalStorageHelper.setString('last_active_role', 'Customer');
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
        return;
      }

      // 3. Otherwise check if this account has an active Provider record
      var provider = await ProviderRepository().getByProfileId(authoritativeId, email: cleanEmail);
      if (provider == null && authoritativeId != userId) {
        provider = await ProviderRepository().getByProfileId(userId, email: cleanEmail);
      }
      if (provider != null) {
        selectedRole = 'Individual Service Provider';
        await LocalStorageHelper.setString('last_active_role', 'Individual Service Provider');
        if (provider['business_name'] != null && provider['business_name'].toString().isNotEmpty) {
          userFullName = provider['business_name'];
          userName = userFullName.isNotEmpty ? userFullName.split(' ').first : '';
        }
        if (provider['phone'] != null && provider['phone'].toString().isNotEmpty) {
          userPhone = provider['phone'];
        }
        if (provider['city'] != null && provider['city'].toString().isNotEmpty) {
          userCity = provider['city'];
        }
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const ProviderDashboardScreen()),
          (route) => false,
        );
        return;
      }

      // 4. Provider record not yet created (or deleted): clear stale subscription and open setup
      if (selectedRole == 'Individual Service Provider' ||
          (profile != null &&
              (profile['role'] == 'provider' ||
                  profile['role'] == 'individual_provider'))) {
        await clearProviderMembershipState();
        selectedRole = 'Individual Service Provider';
        await LocalStorageHelper.setString('last_active_role', 'Individual Service Provider');
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const ProviderProfileSetupScreen()),
          (route) => false,
        );
        return;
      }

      // 5. Default fallback: Customer Home
      selectedRole = 'Customer';
      await LocalStorageHelper.setString('last_active_role', 'Customer');
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (route) => false,
      );
      return;
    } catch (e) {
      debugPrint('Note: Could not check role from DB: $e');
    }

    // Fallback: Populate globals from Firebase user if available
    final fbUser = AuthService.currentUser;
    if (fbUser != null) {
      if (userFullName.isEmpty && fbUser.name != null && fbUser.name!.isNotEmpty) {
        userFullName = fbUser.name!;
        userName = userFullName.split(' ').first;
      }
      if (userEmail.isEmpty && fbUser.email != null) userEmail = fbUser.email!;
      if (userPhone.isEmpty && fbUser.phone != null) userPhone = fbUser.phone!;
    }

    if (!mounted) return;
    _navigateToDashboard();
  }

  /// Navigates to the correct dashboard based on [selectedRole],
  /// clearing the entire navigation stack so the user cannot go back to login.
  void _navigateToDashboard() {
    final Widget destination = selectedRole == 'Individual Service Provider'
        ? const ProviderDashboardScreen()
        : const HomeScreen();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => destination),
      (route) => false, // remove ALL previous routes
    );
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Image.asset(
          'assets/images/logo.png',
          height: 28,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Form Container
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      'Welcome Back',
                      style: GoogleFonts.poppins(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF424242),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Log in to continue to TokenX',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF434654),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    
                    _buildTextField(
                      controller: _emailController,
                      hintText: 'Email Address',
                      icon: Icons.person_outline,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 16),
                    
                    _buildPasswordField(
                      controller: _passwordController,
                      hintText: 'Password',
                      obscureText: _obscurePassword,
                      onToggle: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                    
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => ForgotPasswordScreen(initialEmail: _emailController.text.trim())),
                          );
                        },
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 0),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Forgot Password?',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF0052CC),
                          ),
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: 24),
                    
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _handleLogin,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0052CC),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 2,
                          textStyle: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: _isLoading 
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Text('Log In'),
                      ),
                    ),
                    
                    const SizedBox(height: 24),
                    
                    Row(
                      children: [
                        const Expanded(child: Divider(color: Color(0xFFEAE8E7))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            'OR',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF737685),
                            ),
                          ),
                        ),
                        const Expanded(child: Divider(color: Color(0xFFEAE8E7))),
                      ],
                    ),
                    
                    const SizedBox(height: 24),
                    

                    
                    _buildSocialButton(
                      text: 'Continue with WhatsApp',
                      iconWidget: const Icon(Icons.chat_bubble_rounded, color: Color(0xFF25D366), size: 20),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const PhoneAuthScreen(isLogin: true)),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildSocialButton(
                      text: 'Continue with Google',
                      iconWidget: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          'G',
                          style: GoogleFonts.poppins(
                            color: Colors.blue,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      onPressed: _isLoading ? null : _handleGoogleSignIn,
                    ),
                  ],
                ),
              ),
              
              const SizedBox(height: 32),
              
              Center(
                child: GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const RegisterScreen()),
                    );
                  },
                  child: RichText(
                    text: TextSpan(
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: const Color(0xFF434654),
                      ),
                      children: const [
                        TextSpan(text: "Don't have an account? "),
                        TextSpan(
                          text: 'Register',
                          style: TextStyle(
                            color: Color(0xFF0052CC),
                            fontWeight: FontWeight.w600,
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
      ),
    );
  }

  Widget _buildTextField({
    TextEditingController? controller,
    required String hintText,
    required IconData icon,
    required TextInputType keyboardType,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: GoogleFonts.poppins(
        fontSize: 14,
        color: const Color(0xFF1B1C1C),
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: GoogleFonts.poppins(
          color: const Color(0xFF9E9E9E),
        ),
        prefixIcon: Icon(icon, color: const Color(0xFF737685)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFF0F0F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFF0F0F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF0052CC)),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }

  Widget _buildPasswordField({
    TextEditingController? controller,
    required String hintText,
    required bool obscureText,
    required VoidCallback onToggle,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      style: GoogleFonts.poppins(
        fontSize: 14,
        color: const Color(0xFF1B1C1C),
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: GoogleFonts.poppins(
          color: const Color(0xFF9E9E9E),
        ),
        prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF737685)),
        suffixIcon: IconButton(
          icon: Icon(
            obscureText ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            color: const Color(0xFF737685),
          ),
          onPressed: onToggle,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFF0F0F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFF0F0F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF0052CC)),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }

  Widget _buildSocialButton({
    required String text,
    required Widget iconWidget,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFF5F3F3), // surface-container-low
          foregroundColor: const Color(0xFF1B1C1C), // on-surface
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            iconWidget,
            const SizedBox(width: 8),
            Text(text),
          ],
        ),
      ),
    );
  }
}
