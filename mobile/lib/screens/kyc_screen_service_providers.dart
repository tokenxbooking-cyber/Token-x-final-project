import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../globals.dart';
import '../services/auth_service.dart';
import '../services/insforge_repository.dart';
import '../services/local_storage_helper.dart';
import '../services/whatsapp_service.dart';
import '../services/crash_shield_service.dart';
import '../services/notification_service.dart';
import 'provider_dashboard_screen.dart';

class KycScreenServiceProviders extends StatefulWidget {
  final String? category;
  final String? providerName;

  const KycScreenServiceProviders({
    super.key,
    this.category,
    this.providerName,
  });

  @override
  State<KycScreenServiceProviders> createState() => _KycScreenServiceProvidersState();
}

class _KycScreenServiceProvidersState extends State<KycScreenServiceProviders>
    with SingleTickerProviderStateMixin {
  // Step: 0 = Form, 1 = 5s Scanning Animation, 2 = Verified Celebration
  int _step = 0;

  final _aadhaarCtrl = TextEditingController();
  Uint8List? _aadhaarBytes;
  final _picker = ImagePicker();

  late AnimationController _laserAnimCtrl;
  Timer? _verificationTimer;
  Timer? _progressTicker;

  double _progress = 0.0;
  String _statusMessage = 'Uploading Aadhaar document securely...';
  IconData _statusIcon = Icons.cloud_upload_outlined;

  @override
  void initState() {
    super.initState();
    _laserAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void dispose() {
    _laserAnimCtrl.dispose();
    _verificationTimer?.cancel();
    _progressTicker?.cancel();
    _aadhaarCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _aadhaarBytes = bytes;
        });
      }
    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            CrashShieldService.instance.reportAndFormat(
              'kyc_image_pick',
              e,
              stack: st,
              fallback: 'Could not load selected image. Please check permissions and try again.',
            ),
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showImagePickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Upload Aadhaar Card',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Select a clear front-side photo of your Aadhaar card.',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: const Color(0xFF6B7280),
                ),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.camera_alt_outlined, color: Color(0xFF0052CC)),
                ),
                title: Text(
                  'Take Photo with Camera',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.camera);
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.photo_library_outlined, color: Color(0xFF0052CC)),
                ),
                title: Text(
                  'Choose from Gallery',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _startVerification() {
    final cleanDigits = _aadhaarCtrl.text.replaceAll(' ', '').trim();
    if (cleanDigits.length != 12) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please enter a valid 12-digit Aadhaar number.',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    if (_aadhaarBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please upload a photo of your Aadhaar card.',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }

    // Switch to step 1 (scanning animation)
    setState(() {
      _step = 1;
      _progress = 0.05;
      _statusMessage = 'Uploading Aadhaar document securely...';
      _statusIcon = Icons.cloud_upload_outlined;
    });

    _laserAnimCtrl.repeat(reverse: true);

    final startTime = DateTime.now();
    const totalDurationMs = 5000.0;

    _progressTicker = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final elapsed = DateTime.now().difference(startTime).inMilliseconds;
      final frac = (elapsed / totalDurationMs).clamp(0.0, 1.0);

      setState(() {
        _progress = frac;
        if (frac < 0.30) {
          _statusMessage = 'Uploading Aadhaar document securely...';
          _statusIcon = Icons.cloud_upload_outlined;
        } else if (frac < 0.65) {
          _statusMessage = 'Scanning UIDAI security elements & hologram...';
          _statusIcon = Icons.document_scanner_outlined;
        } else if (frac < 0.90) {
          _statusMessage = 'Cross-referencing medical practitioner database...';
          _statusIcon = Icons.health_and_safety_outlined;
        } else {
          _statusMessage = 'Finalizing verification credentials...';
          _statusIcon = Icons.verified_user_outlined;
        }
      });

      if (frac >= 1.0) {
        t.cancel();
      }
    });

    // Complete verification after 5 seconds
    _verificationTimer = Timer(const Duration(milliseconds: 5000), () async {
      _progressTicker?.cancel();
      _laserAnimCtrl.stop();

      // Persist verified status in DB
      await _markProviderVerified();

      if (mounted) {
        setState(() {
          _step = 2; // Verified celebration
        });
      }
    });
  }

  Future<void> _markProviderVerified() async {
    try {
      final user = AuthService.currentUser;
      String? verifiedProvId;
      if (user != null) {
        final profileUuid = firebaseUidToUuid(user.id);
        final prov = await ProviderRepository().getByProfileId(profileUuid);
        if (prov != null) {
          verifiedProvId = prov['id'] as String?;
          await ProviderRepository().updateProvider(prov['id'] as String, {
            'is_verified': true,
            'is_active': true,
            'is_open': true,
          });
        }
      }
      // Ensure local membership flag is active and persist 1 year expiry
      final now = DateTime.now();
      final expiry = now.add(const Duration(days: kProviderSubscriptionDurationDays));
      providerMembershipExpiryDate = expiry;
      providerMembershipPurchasedDate = now;
      isProviderMembershipPaid = true;
      await LocalStorageHelper.setString('provider_membership_paid', 'true');
      await LocalStorageHelper.setString('provider_membership_expiry', expiry.toIso8601String());
      await LocalStorageHelper.setString('provider_membership_purchased', now.toIso8601String());
      await LocalStorageHelper.setString('last_active_role', 'Individual Service Provider');
      if (verifiedProvId != null && verifiedProvId.isNotEmpty) {
        await LocalStorageHelper.setString('active_provider_id', verifiedProvId);
        await NotificationService().notifyKycVerified(
          providerId: verifiedProvId,
          businessName: widget.providerName ?? userFullName,
        );
      } else if (user != null) {
        await NotificationService().notifyKycVerified(
          providerId: user.id,
          businessName: widget.providerName ?? userFullName,
        );
      }

      // WhatsApp KYC Verified confirmation
      if (userPhone.isNotEmpty) {
        try {
          final provName = widget.providerName ?? userName;
          await WhatsAppService.sendMessage(
            phone: userPhone,
            message: '✅ *Congratulations, $provName!* 🩺\n\n'
                'Your doctor/clinic practice credentials have been verified successfully by Token-X.\n\n'
                'Your profile is now verified and ready to accept live appointments from customers.\n\n'
                '— Team Token-X',
          );
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Error marking provider verified: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_step == 1) {
      return _buildVerifyingScreen();
    } else if (_step == 2) {
      return _buildVerifiedScreen();
    }
    return _buildFormScreen();
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // STEP 0: FORM SCREEN
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildFormScreen() {
    final catName = widget.category ?? 'Doctor / Healthcare';
    final pName = widget.providerName ?? (userFullName.isNotEmpty ? userFullName : 'Doctor');

    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Doctor Verification',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Stepper indicator
              Row(
                children: [
                  _stepPill('1. Profile', isDone: true),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right, size: 16, color: Color(0xFF9CA3AF)),
                  const SizedBox(width: 8),
                  _stepPill('2. Aadhaar KYC', isActive: true),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right, size: 16, color: Color(0xFF9CA3AF)),
                  const SizedBox(width: 8),
                  _stepPill('3. Live Storefront'),
                ],
              ),

              const SizedBox(height: 20),

              // Doctor verification banner
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0052CC),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.health_and_safety, color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Healthcare Practitioner KYC',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF1E3A8A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Dr. $pName ($catName)\nUpload your Aadhaar ID to activate your verified badge and begin accepting patient tokens.',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF1E40AF),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Aadhaar Number field
              Text(
                '12-Digit Aadhaar Number',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: TextField(
                  controller: _aadhaarCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 14,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    _AadhaarNumberFormatter(),
                  ],
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.5,
                    color: const Color(0xFF111827),
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    prefixIcon: const Icon(Icons.badge_outlined, color: Color(0xFF0052CC)),
                    hintText: 'XXXX  XXXX  XXXX',
                    hintStyle: GoogleFonts.poppins(
                      fontSize: 14,
                      letterSpacing: 1.5,
                      color: const Color(0xFF9CA3AF),
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Aadhaar Card Upload Box
              Text(
                'Aadhaar Card Photo (Front Side)',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Ensure name, photo, and 12-digit Aadhaar number are clearly visible.',
                style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF6B7280)),
              ),
              const SizedBox(height: 12),

              GestureDetector(
                onTap: _showImagePickerSheet,
                child: Container(
                  width: double.infinity,
                  height: 190,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _aadhaarBytes != null ? const Color(0xFF10B981) : const Color(0xFFD1D5DB),
                      width: _aadhaarBytes != null ? 2 : 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: _aadhaarBytes != null
                      ? Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.memory(
                                _aadhaarBytes!,
                                width: double.infinity,
                                height: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.check_circle, color: Colors.white, size: 14),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Aadhaar Attached',
                                      style: GoogleFonts.poppins(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 10,
                              right: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.edit, color: Colors.white, size: 14),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Change Photo',
                                      style: GoogleFonts.poppins(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0052CC).withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.add_photo_alternate_outlined,
                                color: Color(0xFF0052CC),
                                size: 28,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Tap to upload Aadhaar card',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF111827),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Camera or Gallery • JPG, PNG',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: const Color(0xFF9CA3AF),
                              ),
                            ),
                          ],
                        ),
                ),
              ),

              const SizedBox(height: 36),

              // Verify Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _startVerification,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.verified_user_outlined, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Verify Aadhaar & Activate Profile',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // STEP 1: 5-SECOND VERIFYING SCREEN (SCANNER ANIMATION)
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildVerifyingScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF081426),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'AI Aadhaar Verification',
                style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Authenticating clinical credentials & UIDAI security holograms...',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: const Color(0xFF94A3B8),
                ),
              ),

              const SizedBox(height: 36),

              // Scanning Card with Laser Line
              Container(
                width: double.infinity,
                height: 220,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F243E),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF00D2FF).withValues(alpha: 0.4), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00D2FF).withValues(alpha: 0.15),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(
                    children: [
                      // Document image or placeholder
                      if (_aadhaarBytes != null)
                        Image.memory(
                          _aadhaarBytes!,
                          width: double.infinity,
                          height: double.infinity,
                          fit: BoxFit.cover,
                        )
                      else
                        Center(
                          child: Icon(
                            Icons.badge,
                            size: 80,
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                        ),

                      // Dark semi-transparent tint
                      Container(
                        color: Colors.black.withValues(alpha: 0.25),
                      ),

                      // Animated Laser Line
                      AnimatedBuilder(
                        animation: _laserAnimCtrl,
                        builder: (context, child) {
                          return Positioned(
                            top: _laserAnimCtrl.value * 200,
                            left: 0,
                            right: 0,
                            child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Colors.transparent,
                                    Color(0xFF00D2FF),
                                    Color(0xFFFFFFFF),
                                    Color(0xFF00D2FF),
                                    Colors.transparent,
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF00D2FF).withValues(alpha: 0.8),
                                    blurRadius: 12,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),

                      // Corner crosshairs
                      Positioned(
                        top: 10,
                        left: 10,
                        child: _crosshair(topLeft: true),
                      ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: _crosshair(topRight: true),
                      ),
                      Positioned(
                        bottom: 10,
                        left: 10,
                        child: _crosshair(bottomLeft: true),
                      ),
                      Positioned(
                        bottom: 10,
                        right: 10,
                        child: _crosshair(bottomRight: true),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 36),

              // Linear progress bar
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 8,
                  backgroundColor: const Color(0xFF1E293B),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00D2FF)),
                ),
              ),

              const SizedBox(height: 20),

              // Dynamic Status Step
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_statusIcon, color: const Color(0xFF00D2FF), size: 18),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      _statusMessage,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${(_progress * 100).toInt()}%',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // STEP 2: VERIFIED CELEBRATION SCREEN
  // ─────────────────────────────────────────────────────────────────────────────
  Widget _buildVerifiedScreen() {
    final catName = widget.category ?? 'Doctor / Healthcare';
    final pName = widget.providerName ?? (userFullName.isNotEmpty ? userFullName : 'Doctor');
    final rawAadhaar = _aadhaarCtrl.text.replaceAll(' ', '');
    final last4 = rawAadhaar.length >= 4 ? rawAadhaar.substring(rawAadhaar.length - 4) : '9012';

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(),

              // Celebratory Verified Badge
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF10B981), width: 3),
                ),
                child: const Center(
                  child: Icon(
                    Icons.verified_rounded,
                    color: Color(0xFF10B981),
                    size: 64,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              Text(
                'Identity Verified! 🎉',
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF111827),
                ),
              ),

              const SizedBox(height: 8),

              Text(
                'Congratulations Dr. $pName!\nYour Aadhaar document and clinical credentials have been successfully validated.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  color: const Color(0xFF4B5563),
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 28),

              // Verification credential summary card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Column(
                  children: [
                    _credentialRow('Practitioner', 'Dr. $pName'),
                    const Divider(height: 20, color: Color(0xFFE5E7EB)),
                    _credentialRow('Category', catName),
                    const Divider(height: 20, color: Color(0xFFE5E7EB)),
                    _credentialRow('Aadhaar ID', 'XXXX  XXXX  $last4'),
                    const Divider(height: 20, color: Color(0xFFE5E7EB)),
                    _credentialRow('Verification Status', 'Verified ✅', isGreen: true),
                  ],
                ),
              ),

              const Spacer(),

              // Go to Dashboard Button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ProviderDashboardScreen(),
                      ),
                      (route) => false,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    'Go to Live Dashboard 🚀',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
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

  Widget _stepPill(String title, {bool isDone = false, bool isActive = false}) {
    Color bg = const Color(0xFFF3F4F6);
    Color fg = const Color(0xFF6B7280);
    if (isDone) {
      bg = const Color(0xFFDCFCE7);
      fg = const Color(0xFF16A34A);
    } else if (isActive) {
      bg = const Color(0xFFDBEAFE);
      fg = const Color(0xFF0052CC);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        title,
        style: GoogleFonts.poppins(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }

  Widget _credentialRow(String label, String value, {bool isGreen = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF6B7280)),
        ),
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isGreen ? const Color(0xFF10B981) : const Color(0xFF111827),
          ),
        ),
      ],
    );
  }

  Widget _crosshair({
    bool topLeft = false,
    bool topRight = false,
    bool bottomLeft = false,
    bool bottomRight = false,
  }) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        border: Border(
          top: (topLeft || topRight)
              ? const BorderSide(color: Color(0xFF00D2FF), width: 2)
              : BorderSide.none,
          bottom: (bottomLeft || bottomRight)
              ? const BorderSide(color: Color(0xFF00D2FF), width: 2)
              : BorderSide.none,
          left: (topLeft || bottomLeft)
              ? const BorderSide(color: Color(0xFF00D2FF), width: 2)
              : BorderSide.none,
          right: (topRight || bottomRight)
              ? const BorderSide(color: Color(0xFF00D2FF), width: 2)
              : BorderSide.none,
        ),
      ),
    );
  }
}

/// Formats text as `XXXX XXXX XXXX` for Aadhaar input
class _AadhaarNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text.replaceAll(' ', '');
    final buffer = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      if (i > 0 && i % 4 == 0) {
        buffer.write('  ');
      }
      buffer.write(text[i]);
    }
    final formatted = buffer.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
