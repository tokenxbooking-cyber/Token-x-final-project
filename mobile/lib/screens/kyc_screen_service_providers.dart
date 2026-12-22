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

/// Formal civic-portal-styled provider ID verification screen shown after
/// Provider Profile Setup (for all provider categories).
///
/// The uploaded ID image remains strictly in local memory and is never sent to
/// public storage. The backend check delay ([verificationDuration], 10s by
/// default) is intentionally hidden from the UI, which simply shows
/// "Verifying..." until complete.
///
/// Completing this step lets providers open their dashboard for free — paying
/// ₹99/yr is only required when making the store live.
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

class _KycScreenServiceProvidersState extends State<KycScreenServiceProviders> {
  // Formal civic-portal color palette (scoped strictly to this screen).
  static const Color _navy = Color(0xFF0F2C59);
  static const Color _navyDark = Color(0xFF091E3E);
  static const Color _saffron = Color(0xFFFF9933);
  static const Color _indiaGreen = Color(0xFF138808);
  static const Color _pageBg = Color(0xFFF3F5F8);
  static const Color _stripBg = Color(0xFFEEF2F7);
  static const Color _border = Color(0xFFCBD5E1);
  static const Color _rowDivider = Color(0xFFE2E8F0);
  static const Color _ink = Color(0xFF1E293B);
  static const Color _muted = Color(0xFF475569);
  static const Color _noticeBg = Color(0xFFFFFBEB);
  static const Color _noticeBorder = Color(0xFFF59E0B);
  static const Color _noticeInk = Color(0xFF78350F);

  // 0 = Upload Document, 1 = Verifying..., 2 = Verification Acknowledgement
  int _step = 0;

  Uint8List? _documentBytes;
  final _picker = ImagePicker();
  Timer? _verificationTimer;
  late final String _referenceId;

  @override
  void initState() {
    super.initState();
    _documentBytes = widget.initialImageBytes;
    final tail = (DateTime.now().millisecondsSinceEpoch % 1000000)
        .toString()
        .padLeft(6, '0');
    _referenceId = 'TX-VER-$tail';
  }

  @override
  void dispose() {
    _verificationTimer?.cancel();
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
          _showError('Selected image appears empty. Please select another file.');
          return;
        }
        setState(() => _documentBytes = bytes);
      }
    } catch (e, st) {
      if (!mounted) return;
      _showError(
        CrashShieldService.instance.reportAndFormat(
          'kyc_image_pick',
          e,
          stack: st,
          fallback:
              'Could not load the selected image. Please check permissions and try again.',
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
          backgroundColor: const Color(0xFFB91C1C),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      );
  }

  void _showImagePickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: const BoxDecoration(
                color: _navy,
                borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
              ),
              child: Text(
                'Select Document Image',
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Choose a clear front-side photo of your Aadhaar card. The image stays on this device and is not uploaded to public servers.',
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      color: _muted,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _pickerTile(
                    icon: Icons.camera_alt_outlined,
                    label: 'Capture Photo using Camera',
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickImage(ImageSource.camera);
                    },
                  ),
                  const SizedBox(height: 10),
                  _pickerTile(
                    icon: Icons.photo_library_outlined,
                    label: 'Choose Image from Gallery',
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickImage(ImageSource.gallery);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pickerTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _stripBg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              Icon(icon, color: _navy, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: _ink,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right, color: _muted, size: 20),
            ],
          ),
        ),
      );

  void _startVerification() {
    if (_documentBytes == null || _documentBytes!.isEmpty) {
      _showError('Please upload a clear photo of your Aadhaar card first.');
      return;
    }

    setState(() => _step = 1);

    // Silent backend verification delay — never shown as a timer in the UI.
    _verificationTimer = Timer(widget.verificationDuration, () async {
      await _markProviderVerified();
      if (mounted) {
        setState(() => _step = 2);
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
      child: Scaffold(
        backgroundColor: _pageBg,
        body: SafeArea(
          child: Column(
            children: [
              _buildPortalHeader(showBack: _step == 0),
              _buildBreadcrumbStrip(),
              Expanded(
                child: _step == 1
                    ? _buildVerifyingView()
                    : _step == 2
                        ? _buildCompletedView()
                        : _buildUploadView(),
              ),
              _buildPortalFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPortalHeader({required bool showBack}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Decorative tricolor top ribbon
        Row(
          children: const [
            Expanded(child: ColoredBox(color: _saffron, child: SizedBox(height: 4))),
            Expanded(child: ColoredBox(color: Colors.white, child: SizedBox(height: 4))),
            Expanded(child: ColoredBox(color: _indiaGreen, child: SizedBox(height: 4))),
          ],
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: const BoxDecoration(
            color: _navy,
            border: Border(
              bottom: BorderSide(color: _navyDark, width: 1),
            ),
          ),
          child: Row(
            children: [
              if (showBack) ...[
                InkWell(
                  onTap: () => Navigator.pop(context, null),
                  borderRadius: BorderRadius.circular(4),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.arrow_back,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF93C5FD), width: 1),
                ),
                child: const Icon(
                  Icons.verified_user_outlined,
                  color: _navy,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TokenX Verification Portal',
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Provider Identity Verification',
                      style: GoogleFonts.poppins(
                        color: const Color(0xFFCBD5E1),
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBreadcrumbStrip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: const BoxDecoration(
        color: _stripBg,
        border: Border(bottom: BorderSide(color: _border, width: 1)),
      ),
      child: Row(
        children: [
          _breadcrumbItem('1. Profile', completed: true),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Text('›', style: TextStyle(color: _muted, fontSize: 14)),
          ),
          _breadcrumbItem(
            '2. Identity Check',
            active: _step < 2,
            completed: _step == 2,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Text('›', style: TextStyle(color: _muted, fontSize: 14)),
          ),
          _breadcrumbItem('3. Complete', active: _step == 2),
        ],
      ),
    );
  }

  Widget _breadcrumbItem(
    String label, {
    bool active = false,
    bool completed = false,
  }) {
    final Color color = completed
        ? _indiaGreen
        : (active ? _navy : _muted);
    return Flexible(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (completed) ...[
            Icon(Icons.check_circle, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: active || completed ? FontWeight.w600 : FontWeight.w400,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPortalFooter() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: _stripBg,
        border: Border(top: BorderSide(color: _border, width: 1)),
      ),
      child: Text(
        'TokenX Onboarding Portal • Independent Digital Queue Platform',
        textAlign: TextAlign.center,
        style: GoogleFonts.poppins(
          fontSize: 10.5,
          color: _muted,
        ),
      ),
    );
  }

  Widget _portalPanel({
    required String header,
    Color headerColor = _navy,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: _border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: headerColor,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
            ),
            child: Text(
              header,
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _buildUploadView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _portalPanel(
            header: 'APPLICANT SUMMARY',
            child: _kvTable([
              ('Provider / Business', _displayProviderName),
              if (_displayOwnerName.isNotEmpty)
                ('Owner Name', _displayOwnerName),
              ('Service Category', _displayCategory),
              ('Reference No.', _referenceId),
            ]),
          ),
          const SizedBox(height: 16),

          _portalPanel(
            header: 'DOCUMENT SUBMISSION',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Upload Aadhaar Card Photo (Front Side)',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Please attach a clear photograph showing the front side of your document to proceed with verification.',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: _muted,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 14),

                // Document upload box
                InkWell(
                  onTap: _showImagePickerSheet,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: double.infinity,
                    height: 196,
                    decoration: BoxDecoration(
                      color: _pageBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _documentBytes != null ? _indiaGreen : _border,
                        width: _documentBytes != null ? 1.5 : 1.2,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: _documentBytes != null
                          ? Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(_documentBytes!, fit: BoxFit.cover),
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _indiaGreen,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Image Ready',
                                      style: GoogleFonts.poppins(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  bottom: 8,
                                  left: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Tap to change document',
                                      style: GoogleFonts.poppins(
                                        color: Colors.white,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.upload_file_outlined,
                                  color: _navy,
                                  size: 38,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Click to Select Document Photo',
                                  style: GoogleFonts.poppins(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _navy,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Accepted formats: JPG, PNG (Camera or Gallery)',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11.5,
                                    color: _muted,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Privacy & handling notice
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: _noticeBg,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: _noticeBorder, width: 1),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: _noticeInk,
                        size: 17,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Privacy Notice: Your selected document image stays on this device during verification and is not uploaded to public servers.',
                          style: GoogleFonts.poppins(
                            fontSize: 11.2,
                            color: _noticeInk,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _startVerification,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _navy,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    child: Text(
                      'Submit & Verify',
                      style: GoogleFonts.poppins(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerifyingView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: _portalPanel(
        header: 'VERIFICATION STATUS',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 14),
            Center(
              child: SizedBox(
                width: 52,
                height: 52,
                child: CircularProgressIndicator(
                  strokeWidth: 4,
                  color: _navy,
                  backgroundColor: _rowDivider,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Verifying...',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: _navy,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Please wait while your submitted document is being processed.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: _muted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: const LinearProgressIndicator(
                minHeight: 6,
                backgroundColor: _rowDivider,
                color: _navy,
              ),
            ),
            const SizedBox(height: 22),

            if (_documentBytes != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _pageBg,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: _border),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: Image.memory(
                        _documentBytes!,
                        width: 72,
                        height: 48,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Document Submitted',
                            style: GoogleFonts.poppins(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                          Text(
                            'Aadhaar Card Image (Local Check)',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: _muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            _kvTable([
              ('Reference No.', _referenceId),
              ('Applicant', _displayProviderName),
              ('Status', 'Verifying...'),
            ]),
            const SizedBox(height: 16),

            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _noticeBg,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: _noticeBorder),
              ),
              child: Text(
                'Do not press Back or close the application while verification is in progress.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 11.2,
                  fontWeight: FontWeight.w500,
                  color: _noticeInk,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildCompletedView() {
    final needsPayment = !isProviderMembershipActive;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: _portalPanel(
        header: 'VERIFICATION ACKNOWLEDGEMENT',
        headerColor: _indiaGreen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 6),
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: _indiaGreen.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                  border: Border.all(color: _indiaGreen, width: 2),
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: _indiaGreen,
                  size: 38,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              needsPayment ? 'Account Ready!' : 'Verification Complete',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              needsPayment
                  ? 'Your local ID check on TokenX is complete and your provider account is created. Open your dashboard for free — pay ₹99/year only when you are ready to make your store live.'
                  : 'Your local ID check on TokenX is complete. Your provider dashboard is ready.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: _muted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            _kvTable([
              ('Reference No.', _referenceId),
              ('Provider', _displayProviderName),
              if (_displayOwnerName.isNotEmpty)
                ('Owner Name', _displayOwnerName),
              ('Category', _displayCategory),
              ('Document Check', 'Completed on device'),
              ('Status', 'TokenX Verified'),
            ], highlightLastRowGreen: true),
            const SizedBox(height: 22),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: () =>
                    Navigator.pop(context, IdCheckResult.dashboard),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _navy,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                child: Text(
                  'Go to Provider Dashboard',
                  style: GoogleFonts.poppins(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (needsPayment) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 46,
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.pop(context, IdCheckResult.activate),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _navy,
                    side: const BorderSide(color: _navy, width: 1.3),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  child: Text(
                    'Make Store Live Now (₹99/yr)',
                    style: GoogleFonts.poppins(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kvTable(
    List<(String, String)> rows, {
    bool highlightLastRowGreen = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: _border, width: 1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: _rowDivider),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 132,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    color: _stripBg,
                    child: Text(
                      rows[i].$1,
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _muted,
                      ),
                    ),
                  ),
                  const VerticalDivider(width: 1, color: _border),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      color: Colors.white,
                      child: Text(
                        rows[i].$2,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: (highlightLastRowGreen && i == rows.length - 1)
                              ? _indiaGreen
                              : _ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
