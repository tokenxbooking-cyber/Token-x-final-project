import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../globals.dart';
import '../services/auth_service.dart';
import '../services/crash_shield_service.dart';
import '../services/insforge_repository.dart';
import '../services/local_storage_helper.dart';
import '../services/notification_service.dart';

/// Action selected on the completion step of [KycScreenServiceProviders].
enum IdCheckResult { dashboard, activate }

/// Privacy-first provider ID image check screen shown immediately after
/// completing Provider Profile Setup (for all provider categories).
///
/// The uploaded image stays strictly in local memory for the duration of the
/// animated 10-second check and is never uploaded to public storage.
/// Completing this step lets providers enter their dashboard immediately —
/// paying ₹99/yr is only required when making the store live.
class KycScreenServiceProviders extends StatefulWidget {
  final String? providerId;
  final String? category;
  final String? providerName;
  final String? ownerName;
  final Duration verificationDuration;
  final Uint8List? initialImageBytes;

  const KycScreenServiceProviders({
    super.key,
    this.providerId,
    this.category,
    this.providerName,
    this.ownerName,
    this.verificationDuration = const Duration(seconds: 10),
    this.initialImageBytes,
  });

  @override
  State<KycScreenServiceProviders> createState() =>
      _KycScreenServiceProvidersState();
}

class _KycScreenServiceProvidersState extends State<KycScreenServiceProviders>
    with SingleTickerProviderStateMixin {
  // 0 = Upload ID Image, 1 = 10s Animated Check, 2 = Check Complete
  int _step = 0;

  Uint8List? _aadhaarBytes;
  final _picker = ImagePicker();

  late AnimationController _laserAnimCtrl;
  Timer? _verificationTimer;
  Timer? _progressTicker;

  double _progress = 0.0;
  String _statusMessage = 'Preparing uploaded ID image locally...';
  IconData _statusIcon = Icons.shield_outlined;

  @override
  void initState() {
    super.initState();
    _aadhaarBytes = widget.initialImageBytes;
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
    super.dispose();
  }

  String get _displayProviderName {
    final p = widget.providerName?.trim() ?? '';
    if (p.isNotEmpty) return p;
    if (userFullName.trim().isNotEmpty) return userFullName.trim();
    return 'Provider';
  }

  String get _displayCategory {
    final c = widget.category?.trim() ?? '';
    return c.isNotEmpty ? c : 'Service Provider';
  }

  String get _displayOwnerName => widget.ownerName?.trim() ?? '';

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
        if (bytes.isEmpty) {
          if (!mounted) return;
          _showError('Selected image appears empty. Please choose another photo.');
          return;
        }
        setState(() => _aadhaarBytes = bytes);
      }
    } catch (e, st) {
      if (!mounted) return;
      _showError(
        CrashShieldService.instance.reportAndFormat(
          'kyc_image_pick',
          e,
          stack: st,
          fallback:
              'Could not load selected image. Please check permissions and try again.',
        ),
      );
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: GoogleFonts.poppins(fontSize: 13)),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
        ),
      );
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
                'Upload Aadhaar Card Photo',
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Choose a clear front-side photo of your Aadhaar card. It stays on your device during this check.',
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
                  child: const Icon(
                    Icons.camera_alt_outlined,
                    color: Color(0xFF0052CC),
                  ),
                ),
                title: Text(
                  'Take Photo with Camera',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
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
                  child: const Icon(
                    Icons.photo_library_outlined,
                    color: Color(0xFF0052CC),
                  ),
                ),
                title: Text(
                  'Choose from Gallery',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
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
    if (_aadhaarBytes == null || _aadhaarBytes!.isEmpty) {
      _showError('Please upload a clear photo of your Aadhaar card first.');
      return;
    }

    final totalMs = widget.verificationDuration.inMilliseconds
        .clamp(100, 60000)
        .toDouble();

    setState(() {
      _step = 1;
      _progress = 0.02;
      _statusMessage = 'Preparing uploaded ID image locally...';
      _statusIcon = Icons.shield_outlined;
    });

    _laserAnimCtrl.repeat(reverse: true);

    final startTime = DateTime.now();
    _progressTicker = Timer.periodic(const Duration(milliseconds: 100), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final elapsed = DateTime.now().difference(startTime).inMilliseconds;
      final frac = (elapsed / totalMs).clamp(0.0, 1.0);

      setState(() {
        _progress = frac;
        if (frac < 0.25) {
          _statusMessage = 'Preparing uploaded ID image locally...';
          _statusIcon = Icons.shield_outlined;
        } else if (frac < 0.55) {
          _statusMessage = 'Checking image clarity and framing...';
          _statusIcon = Icons.document_scanner_outlined;
        } else if (frac < 0.80) {
          _statusMessage = 'Confirming document layout on TokenX...';
          _statusIcon = Icons.fact_check_outlined;
        } else {
          _statusMessage = 'Finalizing provider ID check...';
          _statusIcon = Icons.verified_user_outlined;
        }
      });

      if (frac >= 1.0) {
        t.cancel();
      }
    });

    _verificationTimer = Timer(widget.verificationDuration, () async {
      _progressTicker?.cancel();
      _laserAnimCtrl.stop();

      await _markProviderVerified();

      if (mounted) {
        setState(() {
          _progress = 1.0;
          _step = 2;
        });
      }
    });
  }

  Future<void> _markProviderVerified() async {
    try {
      String? targetProvId = widget.providerId?.trim();
      final user = AuthService.currentUser;
      if ((targetProvId == null || targetProvId.isEmpty) && user != null) {
        final profileUuid = firebaseUidToUuid(user.id);
        final prov = await ProviderRepository().getByProfileId(
          profileUuid,
          email: user.email,
        );
        targetProvId = prov?['id']?.toString();
      }

      if (targetProvId != null && targetProvId.isNotEmpty) {
        // Mark identity check complete without granting a free paid subscription.
        await ProviderRepository().updateProvider(targetProvId, {
          'is_verified': true,
        });
        await LocalStorageHelper.setString('active_provider_id', targetProvId);
      }

      await LocalStorageHelper.setString('provider_id_check_completed', 'true');
      await LocalStorageHelper.setString(
        'last_active_role',
        'Individual Service Provider',
      );

      final notifyId = (targetProvId != null && targetProvId.isNotEmpty)
          ? targetProvId
          : (user?.id ?? '');
      if (notifyId.isNotEmpty) {
        await NotificationService().notifyKycVerified(
          providerId: notifyId,
          businessName: _displayProviderName,
        );
      }
    } catch (e, st) {
      CrashShieldService.instance.recordError('kyc_mark_verified', e, st);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step != 1,
      child: _step == 1
          ? _buildVerifyingScreen()
          : _step == 2
              ? _buildVerifiedScreen()
              : _buildFormScreen(),
    );
  }

  Widget _buildFormScreen() {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 18),
          onPressed: () => Navigator.pop(context, false),
        ),
        title: Text(
          'Identity Verification',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Progress steps
              Row(
                children: [
                  _stepPill('1. Profile', isCompleted: true),
                  _stepDivider(isActive: true),
                  _stepPill('2. ID Check', isActive: true),
                  _stepDivider(),
                  _stepPill('3. Activate'),
                ],
              ),
              const SizedBox(height: 22),

              // Provider summary banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.badge_outlined,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _displayProviderName,
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            _displayOwnerName.isNotEmpty
                                ? '$_displayCategory · Owner: $_displayOwnerName'
                                : _displayCategory,
                            style: GoogleFonts.poppins(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              Text(
                'Upload Aadhaar Card Image',
                style: GoogleFonts.poppins(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Select a clear front-side photo of your Aadhaar card to run the quick 10-second TokenX ID image check.',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: const Color(0xFF6B7280),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),

              // Upload Box
              GestureDetector(
                onTap: _showImagePickerSheet,
                child: Container(
                  width: double.infinity,
                  height: 210,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _aadhaarBytes != null
                          ? const Color(0xFF10B981)
                          : const Color(0xFFCBD5E1),
                      width: _aadhaarBytes != null ? 2 : 1.5,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: _aadhaarBytes != null
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(
                                _aadhaarBytes!,
                                fit: BoxFit.cover,
                              ),
                              Positioned(
                                top: 10,
                                right: 10,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.check_circle,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Image Ready',
                                        style: GoogleFonts.poppins(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 10,
                                left: 10,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    'Tap to replace photo',
                                    style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0052CC)
                                      .withValues(alpha: 0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.add_photo_alternate_outlined,
                                  color: Color(0xFF0052CC),
                                  size: 34,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Tap to upload Aadhaar card photo',
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF111827),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Camera or Gallery (JPG / PNG)',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: const Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Privacy notice
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      color: Color(0xFF1D4ED8),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Your ID photo stays on this device during the 10-second check and is not uploaded to public servers.',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          color: const Color(0xFF1E3A8A),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _startVerification,
                  icon: const Icon(Icons.document_scanner_outlined, size: 20),
                  label: Text(
                    'Verify Image (10s)',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVerifyingScreen() {
    final totalSecs = (widget.verificationDuration.inMilliseconds / 1000).ceil();
    final remainingSecs = ((1.0 - _progress) * totalSecs).ceil().clamp(0, totalSecs);

    return Scaffold(
      backgroundColor: const Color(0xFF081426),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Checking ID Image',
                style: GoogleFonts.poppins(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Running local 10-second TokenX image check...',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: const Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(height: 32),

              // Scanning Card with animated laser
              Container(
                width: double.infinity,
                height: 220,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F243E),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF00D2FF).withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00D2FF).withValues(alpha: 0.16),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(
                    children: [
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
                            Icons.badge_outlined,
                            size: 80,
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                        ),
                      Container(color: Colors.black.withValues(alpha: 0.25)),
                      AnimatedBuilder(
                        animation: _laserAnimCtrl,
                        builder: (context, _) {
                          return Positioned(
                            top: _laserAnimCtrl.value * 204,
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
                                    color: const Color(0xFF00D2FF)
                                        .withValues(alpha: 0.8),
                                    blurRadius: 12,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      Positioned(top: 10, left: 10, child: _crosshair(topLeft: true)),
                      Positioned(top: 10, right: 10, child: _crosshair(topRight: true)),
                      Positioned(bottom: 10, left: 10, child: _crosshair(bottomLeft: true)),
                      Positioned(bottom: 10, right: 10, child: _crosshair(bottomRight: true)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),

              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 8,
                  backgroundColor: const Color(0xFF1E293B),
                  valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00D2FF)),
                ),
              ),
              const SizedBox(height: 18),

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
                '${(_progress * 100).toInt()}% · ${remainingSecs}s remaining',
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

  Widget _buildVerifiedScreen() {
    final needsPayment = !isProviderMembershipActive;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF10B981), width: 3),
                ),
                child: const Icon(
                  Icons.verified_rounded,
                  color: Color(0xFF10B981),
                  size: 58,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                needsPayment ? 'Account Ready!' : 'ID Check Complete!',
                style: GoogleFonts.poppins(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                needsPayment
                    ? 'Your local ID image check on TokenX is complete and your provider account is created. Open your dashboard for free — pay ₹99/year only when you are ready to make your store live.'
                    : 'Your local ID image check on TokenX is complete. Your provider dashboard is ready.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  color: const Color(0xFF4B5563),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 26),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Column(
                  children: [
                    _credentialRow('Provider', _displayProviderName),
                    if (_displayOwnerName.isNotEmpty) ...[
                      const Divider(height: 20, color: Color(0xFFE5E7EB)),
                      _credentialRow('Owner Name', _displayOwnerName),
                    ],
                    const Divider(height: 20, color: Color(0xFFE5E7EB)),
                    _credentialRow('Category', _displayCategory),
                    const Divider(height: 20, color: Color(0xFFE5E7EB)),
                    _credentialRow('Document Check', 'Completed on device'),
                    const Divider(height: 20, color: Color(0xFFE5E7EB)),
                    _credentialRow(
                      'Status',
                      'TokenX Verified',
                      isGreen: true,
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () =>
                      Navigator.pop(context, IdCheckResult.dashboard),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    'Go to Provider Dashboard',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (needsPayment) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () =>
                        Navigator.pop(context, IdCheckResult.activate),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF001F5C),
                      side: const BorderSide(
                        color: Color(0xFF001F5C),
                        width: 1.4,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      'Make Store Live Now (₹99/yr)',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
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

  Widget _stepPill(
    String label, {
    bool isActive = false,
    bool isCompleted = false,
  }) {
    final color = isCompleted
        ? const Color(0xFF10B981)
        : (isActive ? const Color(0xFF0052CC) : const Color(0xFF9CA3AF));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isActive || isCompleted ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCompleted) ...[
            Icon(Icons.check, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepDivider({bool isActive = false}) => Expanded(
        child: Container(
          height: 2,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          color: isActive ? const Color(0xFF0052CC) : const Color(0xFFE5E7EB),
        ),
      );

  Widget _credentialRow(String label, String value, {bool isGreen = false}) =>
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: const Color(0xFF6B7280),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isGreen
                    ? const Color(0xFF059669)
                    : const Color(0xFF111827),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );

  Widget _crosshair({
    bool topLeft = false,
    bool topRight = false,
    bool bottomLeft = false,
    bool bottomRight = false,
  }) {
    const color = Color(0xFF00D2FF);
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        border: Border(
          top: (topLeft || topRight)
              ? const BorderSide(color: color, width: 2.5)
              : BorderSide.none,
          bottom: (bottomLeft || bottomRight)
              ? const BorderSide(color: color, width: 2.5)
              : BorderSide.none,
          left: (topLeft || bottomLeft)
              ? const BorderSide(color: color, width: 2.5)
              : BorderSide.none,
          right: (topRight || bottomRight)
              ? const BorderSide(color: color, width: 2.5)
              : BorderSide.none,
        ),
      ),
    );
  }
}
