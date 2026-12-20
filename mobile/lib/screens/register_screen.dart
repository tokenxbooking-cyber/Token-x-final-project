import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'login_screen.dart';
import 'home_screen.dart';
import 'provider_dashboard_screen.dart';
import '../services/auth_service.dart';
import '../services/insforge_repository.dart';
import 'phone_auth_screen.dart';
import 'profile_setup_screen.dart';
import 'provider_profile_setup_screen.dart';
import 'role_selection_screen.dart';
import '../services/local_storage_helper.dart';
import '../services/crash_shield_service.dart';
import '../globals.dart';
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _agreedToTerms = true;
  bool _isLoading = false;
  double _passwordStrength = 0.0; // 0.0 to 1.0

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  void _checkPasswordStrength(String password) {
    double strength = 0.0;
    if (password.length >= 8) strength += 0.25;
    if (password.contains(RegExp(r'[A-Z]'))) strength += 0.25;
    if (password.contains(RegExp(r'[a-z]'))) strength += 0.25;
    if (password.contains(RegExp(r'[0-9!@#\$%\^&\*]'))) strength += 0.25;
    
    setState(() {
      _passwordStrength = strength;
    });
  }



  Future<void> _handleRegister() async {
    if (!_agreedToTerms) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please agree to the Terms of Service')));
      return;
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Passwords do not match')));
      return;
    }
    
    setState(() => _isLoading = true);
    try {
            final session = await AuthService.signUpWithEmail(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        fullName: _nameController.text.trim(),
        phone: '', // Phone number will be requested during profile setup
      );
      
      // Save profile in database immediately with chosen role and name
      try {
        final roleDb = selectedRole == 'Individual Service Provider' ? 'individual_provider' : 'customer';
        await ProfileRepository().upsert(
          id: session.user.id,
          role: roleDb,
          fullName: _nameController.text.trim(),
          email: _emailController.text.trim(),
        );
      } catch (_) {}
      
      if (!mounted) return;
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registration successful! Please login.')),
      );
      
      await AuthService.signOut();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
      );
    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'email_register',
              e,
              stack: st,
              fallback: 'Registration failed. Please check your details and try again.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() => _isLoading = true);
    try {
      final session = await AuthService.signInWithGoogle();
      if (!mounted) return;

      final email = session.user.email ?? '';
      final profile = await ProfileRepository().getById(session.user.id, email: email);
      if (profile != null) {
        if (profile['full_name'] != null && profile['full_name'].toString().isNotEmpty) {
          userFullName = profile['full_name'];
          userName = userFullName.split(' ').first;
        }
        if (profile['email'] != null) userEmail = profile['email'];
        if (profile['phone'] != null) userPhone = profile['phone'];
        if (profile['city'] != null) userCity = profile['city'];
        if (profile['upi_id'] != null) userUpiId = profile['upi_id'];

        try {
          await LocalStorageHelper.setString('is_logged_in', 'true');
          await LocalStorageHelper.setString('last_active_role', selectedRole);
          if (profile['id'] != null) await LocalStorageHelper.setString('user_id', profile['id']);
          if (userFullName.isNotEmpty) await LocalStorageHelper.setString('user_full_name', userFullName);
          if (userEmail.isNotEmpty) await LocalStorageHelper.setString('user_email', userEmail);
          if (userPhone.isNotEmpty) await LocalStorageHelper.setString('user_phone', userPhone);
          if (userCity.isNotEmpty) await LocalStorageHelper.setString('user_city', userCity);
        } catch (_) {}

        final provider = await ProviderRepository().getByProfileId(profile['id'] as String, email: email);
        if (provider != null) {
          selectedRole = 'Individual Service Provider';
          if (!mounted) return;
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const ProviderDashboardScreen()),
            (route) => false,
          );
          return;
        }

        if (profile['role'] == 'customer' || selectedRole == 'Customer') {
          if (!mounted) return;
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const HomeScreen()),
            (route) => false,
          );
          return;
        }
      }

      if ((session.user.name ?? '').trim().isNotEmpty && userFullName.isEmpty) {
        userFullName = session.user.name!.trim();
        userName = userFullName.split(' ').first;
      }
      if ((session.user.email ?? '').trim().isNotEmpty && userEmail.isEmpty) {
        userEmail = session.user.email!.trim();
      }
      try {
        await LocalStorageHelper.setString('is_logged_in', 'true');
        await LocalStorageHelper.setString('user_id', session.user.id);
        await LocalStorageHelper.setString('last_active_role', selectedRole);
        if (userFullName.isNotEmpty) {
          await LocalStorageHelper.setString('user_full_name', userFullName);
        }
        if (userEmail.isNotEmpty) {
          await LocalStorageHelper.setString('user_email', userEmail);
        }
      } catch (_) {}

      if (!mounted) return;
      if (selectedRole == 'Customer') {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const ProfileSetupScreen()),
        );
      } else if (selectedRole == 'Individual Service Provider') {
        await clearProviderMembershipState();
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => const ProviderProfileSetupScreen(),
          ),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const RoleSelectionScreen()),
        );
      }
    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'google_register',
              e,
              stack: st,
              fallback: 'Google sign-up failed. Please try again.',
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
      backgroundColor: const Color(0xFFFBF9F8), // background
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Image.asset(
          'assets/images/logo.png',
          height: 28,
        ),
        actions: const [
          SizedBox(width: 48), // To balance the back button
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Header
              Text(
                'Create Account',
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF424242), // as per HTML
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Join us and start booking seamlessly.',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: const Color(0xFF434654), // on-surface-variant
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              
              // Form Container
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTextField(
                      controller: _nameController,
                      label: 'Full Name',
                      hintText: 'John Doe',
                      icon: Icons.person_outline,
                      keyboardType: TextInputType.name,
                    ),
                    const SizedBox(height: 16),
                    _buildTextField(
                      controller: _emailController,
                      label: 'Email Address',
                      hintText: 'john@example.com',
                      icon: Icons.mail_outline,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 16),
                    _buildPasswordField(
                      controller: _passwordController,
                      label: 'Password',
                      hintText: '••••••••',
                      obscureText: _obscurePassword,
                      onToggle: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                      onChanged: _checkPasswordStrength,
                      showStrength: true,
                      strength: _passwordStrength,
                    ),
                    const SizedBox(height: 16),
                    _buildPasswordField(
                      controller: _confirmPasswordController,
                      label: 'Confirm Password',
                      hintText: '••••••••',
                      obscureText: _obscureConfirmPassword,
                      onToggle: () {
                        setState(() {
                          _obscureConfirmPassword = !_obscureConfirmPassword;
                        });
                      },
                      showStrength: false,
                    ),
                    const SizedBox(height: 16),
                    
                    // Terms Checkbox
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 24,
                          width: 24,
                          child: Checkbox(
                            value: _agreedToTerms,
                            onChanged: (value) {
                              setState(() {
                                _agreedToTerms = value ?? false;
                              });
                            },
                            activeColor: const Color(0xFF0052CC),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: const Color(0xFF434654),
                              ),
                              children: const [
                                TextSpan(text: 'I agree to the '),
                                TextSpan(
                                  text: 'Terms of Service',
                                  style: TextStyle(color: Color(0xFF0052CC)),
                                ),
                                TextSpan(text: ' and '),
                                TextSpan(
                                  text: 'Privacy Policy',
                                  style: TextStyle(color: Color(0xFF0052CC)),
                                ),
                                TextSpan(text: '.'),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    
                    const SizedBox(height: 24),
                    
                    // Register Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _handleRegister,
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
                            : const Text('Register'),
                      ),
                    ),
                    
                    const SizedBox(height: 16),
                    
                    // OR Divider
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
                    
                    const SizedBox(height: 16),
                    

                    
                    // Phone Register Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const PhoneAuthScreen()),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF1B1C1C),
                          side: const BorderSide(color: Color(0xFFC3C6D6)),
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
                          children: const [
                            Icon(Icons.chat_bubble_rounded, color: Color(0xFF25D366), size: 22),
                            SizedBox(width: 8),
                            Text('Register with WhatsApp'),
                          ],
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: 16),
                    
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton(
                        onPressed: _isLoading ? null : _handleGoogleSignIn,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF1B1C1C),
                          side: const BorderSide(color: Color(0xFFC3C6D6)),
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
                            Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                'G',
                                style: GoogleFonts.poppins(
                                  color: Colors.blue,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text('Register with Google'),
                          ],
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: 12),
                    

                    
                    // Login Link
                    Center(
                      child: GestureDetector(
                        onTap: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(builder: (context) => const LoginScreen()),
                          );
                        },
                        child: RichText(
                          text: TextSpan(
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: const Color(0xFF434654),
                            ),
                            children: const [
                              TextSpan(text: 'Already have an account? '),
                              TextSpan(
                                text: 'Login',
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    TextEditingController? controller,
    required String label,
    required String hintText,
    required IconData icon,
    required TextInputType keyboardType,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            color: const Color(0xFF1B1C1C),
          ),
        ),
        const SizedBox(height: 4),
        TextField(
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
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField({
    TextEditingController? controller,
    required String label,
    required String hintText,
    required bool obscureText,
    required VoidCallback onToggle,
    required bool showStrength,
    Function(String)? onChanged,
    double strength = 0.0,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            color: const Color(0xFF1B1C1C),
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          obscureText: obscureText,
          onChanged: onChanged,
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
          ),
        ),
        if (showStrength) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: strength > 0.0 
                        ? (strength < 0.5 ? const Color(0xFFBA1A1A) : (strength < 0.8 ? const Color(0xFFF59E0B) : const Color(0xFF059669))) 
                        : const Color(0xFFEAE8E7),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: strength >= 0.5 
                        ? (strength < 0.8 ? const Color(0xFFF59E0B) : const Color(0xFF059669)) 
                        : const Color(0xFFEAE8E7),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: strength >= 0.75 ? const Color(0xFF059669) : const Color(0xFFEAE8E7),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              strength == 0.0 ? 'Too weak' : (strength < 0.5 ? 'Weak' : (strength < 0.8 ? 'Fair' : 'Strong')),
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: strength == 0.0 ? const Color(0xFF737685) : (strength < 0.5 ? const Color(0xFFBA1A1A) : (strength < 0.8 ? const Color(0xFFF59E0B) : const Color(0xFF059669))),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
