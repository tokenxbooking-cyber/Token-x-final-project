import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';

import 'kyc_screen_service_providers.dart';
import 'provider_dashboard_screen.dart';
import '../globals.dart';
import '../widgets/address_picker_sheet.dart';
import '../services/insforge_repository.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/whatsapp_service.dart';
import '../services/map_config.dart';
import '../services/geocoding_service.dart';
import '../services/image_upload_service.dart';
import '../services/local_storage_helper.dart';
import '../services/location_service.dart';
import '../services/crash_shield_service.dart';
import '../services/razorpay_payment_service.dart';
import '../services/working_hours_helper.dart';
import '../widgets/location_guard_dialog.dart';
import '../widgets/add_service_sheet.dart';
import '../widgets/working_shift_editor.dart';
import '../widgets/storefront_image_editor_sheet.dart';
import '../data/individual_provider_data.dart';

class ProviderProfileSetupScreen extends StatefulWidget {
  const ProviderProfileSetupScreen({super.key});

  @override
  State<ProviderProfileSetupScreen> createState() =>
      _ProviderProfileSetupScreenState();
}

class _ProviderProfileSetupScreenState
    extends State<ProviderProfileSetupScreen> {
  final PageController _pageCtrl = PageController();
  int _currentStep = 0;
  bool _isSaving = false;

  // Step 1
  final _nameCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _logoUrlCtrl = TextEditingController();
  String _selectedCategory = '';
  bool _isBusiness = false;
  String? _savedProviderId;

  static const Map<String, List<Map<String, String>>> _categoryPhotoPresets = {
    'Electrician': [
      {
        'label': 'Electrical Workshop & Toolkit',
        'url': 'https://images.unsplash.com/photo-1621905251189-08b45d6a269e?auto=format&fit=crop&w=1200&q=80',
      },
      {
        'label': 'Commercial Service Desk',
        'url': 'https://images.unsplash.com/photo-1581092160607-ee22621dd758?auto=format&fit=crop&w=1200&q=80',
      },
    ],
    'Plumber': [
      {
        'label': 'Plumbing Services & Fitting',
        'url': 'https://images.unsplash.com/photo-1581578731548-c64695cc6952?auto=format&fit=crop&w=1200&q=80',
      },
      {
        'label': 'Tools & Equipment Hub',
        'url': 'https://images.unsplash.com/photo-1504307651254-35680f356dfd?auto=format&fit=crop&w=1200&q=80',
      },
    ],
    'Clinic / Doctor': [
      {
        'label': 'Medical Consultation Room',
        'url': 'https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d?auto=format&fit=crop&w=1200&q=80',
      },
      {
        'label': 'Modern Clinic Entrance',
        'url': 'https://images.unsplash.com/photo-1629909613654-28e377c37b09?auto=format&fit=crop&w=1200&q=80',
      },
    ],
    'Hospital': [
      {
        'label': 'Hospital Front & Reception',
        'url': 'https://images.unsplash.com/photo-1586773860418-d37222d8fce3?auto=format&fit=crop&w=1200&q=80',
      },
    ],
    'Salon / Spa': [
      {
        'label': 'Salon Styling Station',
        'url': 'https://images.unsplash.com/photo-1503951914875-452162b0f3f1?auto=format&fit=crop&w=1200&q=80',
      },
      {
        'label': 'Spa & Grooming Studio',
        'url': 'https://images.unsplash.com/photo-1560066984-138dadb4c035?auto=format&fit=crop&w=1200&q=80',
      },
    ],
    'Diagnostic Lab': [
      {
        'label': 'Pathology & Testing Center',
        'url': 'https://images.unsplash.com/photo-1579154204601-01588f351e67?auto=format&fit=crop&w=1200&q=80',
      },
    ],
    'Lawyer': [
      {
        'label': 'Legal Chambers & Office',
        'url': 'https://images.unsplash.com/photo-1589829545856-d10d557cf95f?auto=format&fit=crop&w=1200&q=80',
      },
    ],
    'Accountant / CA': [
      {
        'label': 'Accounting & Tax Advisory Office',
        'url': 'https://images.unsplash.com/photo-1454165804606-c3d57bc86b40?auto=format&fit=crop&w=1200&q=80',
      },
    ],
    'Mechanic': [
      {
        'label': 'Auto Repair & Service Station',
        'url': 'https://images.unsplash.com/photo-1486006920555-c77dce18193b?auto=format&fit=crop&w=1200&q=80',
      },
    ],
    'Other': [
      {
        'label': 'Commercial Business Storefront',
        'url': 'https://images.unsplash.com/photo-1497366216548-37526070297c?auto=format&fit=crop&w=1200&q=80',
      },
    ],
  };

  // Step 2
  final List<IndividualProviderServiceModel> _addedServices = [];
  bool _isUploadingPhoto = false;

  // Step 3
  final _addressCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  double? _selectedLat;
  double? _selectedLng;
  bool _isDetectingLocation = false;
  List<WorkingShift> _workingShifts = List<WorkingShift>.from(
    WorkingHoursHelper.defaultSingleShift(),
  );
  String? _shiftValidationError;

  Future<void> _ensureCoordinates() async {
    if (_selectedLat != null && _selectedLng != null) return;
    try {
      final addr = _addressCtrl.text.trim();
      final city = _cityCtrl.text.trim();
      final fullQuery = [addr, city].where((s) => s.isNotEmpty).join(', ');
      if (fullQuery.isNotEmpty) {
        final results = await NominatimGeocodingService.instance.search(fullQuery);
        if (results.isNotEmpty) {
          _selectedLat = results.first.latitude;
          _selectedLng = results.first.longitude;
          return;
        }
      }
      if (city.isNotEmpty) {
        final cityResults = await NominatimGeocodingService.instance.search(city);
        if (cityResults.isNotEmpty) {
          _selectedLat = cityResults.first.latitude;
          _selectedLng = cityResults.first.longitude;
          return;
        }
      }
      _selectedLat = activeSearchLat;
      _selectedLng = activeSearchLng;
    } catch (_) {
      _selectedLat = activeSearchLat;
      _selectedLng = activeSearchLng;
    }
  }

  Future<void> _detectCurrentGpsLocation() async {
    setState(() => _isDetectingLocation = true);
    try {
      final permState = await LocationGuard.ensureLocationReady(
        context,
        reason:
            'Turn on device location and allow permission so TokenX can detect your business coordinates automatically.',
      );
      if (!mounted || permState != LocationPermissionState.granted) {
        return;
      }

      Position? pos;
      try {
        pos = await Geolocator.getLastKnownPosition();
      } catch (_) {}
      try {
        pos ??= await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
      } catch (_) {
        pos ??= await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 5),
          ),
        );
      }

      final reverse = await NominatimGeocodingService.instance.reverseGeocode(
        pos.latitude,
        pos.longitude,
      );
      if (!mounted) return;

      setState(() {
        _selectedLat = pos!.latitude;
        _selectedLng = pos.longitude;
        if (reverse != null) {
          _addressCtrl.text = reverse.displayName;
          if (reverse.city != null && reverse.city!.trim().isNotEmpty) {
            _cityCtrl.text = formatCityName(reverse.city!.trim());
          }
        }
      });
      _snack('✓ Location coordinates successfully captured!');
    } catch (e) {
      if (mounted) _err('Could not fetch GPS location right now. Please try again.');
    } finally {
      if (mounted) setState(() => _isDetectingLocation = false);
    }
  }

  static const _categories = [
    _Cat('Clinic / Doctor', Icons.local_hospital_outlined, Color(0xFF0D6EFD)),
    _Cat('Hospital', Icons.business_outlined, Color(0xFF0B7A6A)),
    _Cat('Diagnostic Lab', Icons.science_outlined, Color(0xFF7C3AED)),
    _Cat('Electrician', Icons.electric_bolt_outlined, Color(0xFFF59E0B)),
    _Cat('Plumber', Icons.plumbing_outlined, Color(0xFF0891B2)),
    _Cat('Salon / Spa', Icons.content_cut_outlined, Color(0xFFEC4899)),
    _Cat('Lawyer', Icons.gavel_outlined, Color(0xFF374151)),
    _Cat('Accountant / CA', Icons.calculate_outlined, Color(0xFF16A34A)),
    _Cat('Mechanic', Icons.car_repair_outlined, Color(0xFFEA580C)),
    _Cat('Other', Icons.work_outline, Color(0xFF6B7280)),
  ];

  static const _activeCategories = {
    'Clinic / Doctor',
    'Hospital',
    'Diagnostic Lab',
    'Salon / Spa',
  };

  void _showComingSoonDialog(String categoryName) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        elevation: 8,
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.rocket_launch_rounded,
                  color: Color(0xFF0052CC),
                  size: 30,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Coming Soon!',
                style: GoogleFonts.poppins(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'We are currently onboarding Doctor, Clinic, Lab, and Salon & Spa partners across Chhattisgarh.\n\nOnboarding for "$categoryName" will open very soon! Stay tuned.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  color: const Color(0xFF6B7280),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0052CC),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    elevation: 0,
                  ),
                  child: Text(
                    'Got It',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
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

    @override
  void initState() {
    super.initState();
    // Pre-fill from globals to streamline role switching
    if (!_isBusiness && userFullName.isNotEmpty) {
      _nameCtrl.text = userFullName;
    }
    if (userPhone.isNotEmpty) {
      _phoneCtrl.text = userPhone.startsWith('+91') 
          ? userPhone.substring(3).trim() 
          : userPhone;
    }
    if (userCity.isNotEmpty) {
      _cityCtrl.text = userCity;
    }

    // Also pre-fill from Firebase Auth if globals were not yet populated
    final fbUser = AuthService.currentUser;
    if (_nameCtrl.text.isEmpty && fbUser?.name != null && fbUser!.name!.isNotEmpty) {
      _nameCtrl.text = fbUser.name!;
    }
    if (_phoneCtrl.text.isEmpty && fbUser?.phone != null && fbUser!.phone!.isNotEmpty) {
      _phoneCtrl.text = fbUser.phone!.startsWith('+91')
          ? fbUser.phone!.substring(3).trim()
          : fbUser.phone!;
    }

    // Asynchronously load existing provider/profile data from DB if available
    _loadExistingProfileData();
  }

  Future<void> _loadExistingProfileData() async {
    final user = AuthService.currentUser;
    if (user == null) return;
    try {
      final provider = await ProviderRepository().getByProfileId(
        user.id,
        email: user.email,
      );
      if (provider != null && mounted) {
        setState(() {
          _savedProviderId = provider['id']?.toString();
          if (provider['is_business'] == true) {
            _isBusiness = true;
          }
          if (_nameCtrl.text.isEmpty && provider['business_name'] != null) {
            _nameCtrl.text = provider['business_name'];
          }
          if (_ownerNameCtrl.text.isEmpty &&
              provider['owner_name'] != null &&
              provider['owner_name'].toString().trim().isNotEmpty) {
            _ownerNameCtrl.text = provider['owner_name'].toString().trim();
          } else if (_ownerNameCtrl.text.isEmpty && userFullName.isNotEmpty) {
            _ownerNameCtrl.text = userFullName;
          }
          if (_phoneCtrl.text.isEmpty && provider['phone'] != null) {
            final p = provider['phone'].toString();
            _phoneCtrl.text = p.startsWith('+91') ? p.substring(3).trim() : p;
          }
          if (_cityCtrl.text.isEmpty && provider['city'] != null) {
            _cityCtrl.text = provider['city'];
          }
          if (_addressCtrl.text.isEmpty && provider['address'] != null) {
            _addressCtrl.text = provider['address'];
          }
          if (_selectedCategory.isEmpty && provider['category'] != null) {
            _selectedCategory = provider['category'];
          }
          if (_logoUrlCtrl.text.isEmpty && provider['logo_url'] != null) {
            _logoUrlCtrl.text = provider['logo_url'].toString();
          }
          if (_addedServices.isEmpty && provider['services'] is List) {
            final fallbackFee =
                double.tryParse(provider['fee']?.toString() ?? '') ?? 0.0;
            for (final item in (provider['services'] as List)) {
              if (item is Map &&
                  item['name'] != null &&
                  item['name'].toString().trim().isNotEmpty) {
                final m = Map<String, dynamic>.from(item);
                final name = m['name'].toString().trim();
                final rawPrice = m['fee'] ?? m['price'];
                final price = rawPrice is num
                    ? rawPrice.toDouble()
                    : (double.tryParse(rawPrice?.toString() ?? '') ??
                        fallbackFee);
                final rawDur = m['duration'] ?? m['duration_minutes'];
                final duration = rawDur is int
                    ? rawDur
                    : (int.tryParse(rawDur?.toString() ?? '') ?? 30);
                _addedServices.add(
                  IndividualProviderServiceModel(
                    id: m['id']?.toString() ?? 'ips_${name.hashCode}',
                    name: name,
                    description: m['description']?.toString() ?? '',
                    price: price,
                    durationMinutes: duration > 0 ? duration : 30,
                    isAvailable: (m['is_available'] ?? m['isAvailable']) != false,
                    imageUrl: m['image_url']?.toString() ?? '',
                    icon: Icons.design_services_outlined,
                    color: const Color(0xFF0052CC),
                  ),
                );
              } else if (item is String && item.trim().isNotEmpty) {
                final name = item.trim();
                _addedServices.add(
                  IndividualProviderServiceModel(
                    id: 'ips_${name.hashCode}',
                    name: name,
                    price: fallbackFee,
                    durationMinutes: 30,
                    icon: Icons.design_services_outlined,
                    color: const Color(0xFF0052CC),
                  ),
                );
              }
            }
          }
          if (provider['bio'] != null && _bioCtrl.text.isEmpty) {
            _bioCtrl.text = provider['bio'];
          }
        });
        return;
      }

      final profile = await ProfileRepository().getById(user.id);
      if (profile != null && mounted) {
        setState(() {
          if (_nameCtrl.text.isEmpty && profile['full_name'] != null) {
            _nameCtrl.text = profile['full_name'];
          }
          if (_phoneCtrl.text.isEmpty && profile['phone'] != null) {
            final p = profile['phone'].toString();
            _phoneCtrl.text = p.startsWith('+91') ? p.substring(3).trim() : p;
          }
          if (_cityCtrl.text.isEmpty && profile['city'] != null) {
            _cityCtrl.text = formatCityName(profile['city']);
          }
        });
      }
    } catch (_) {}
  }

  String _serviceHintForCategory() {
    switch (_selectedCategory) {
      case 'Salon / Spa':
        return 'e.g., Haircut, Facial, Spa, Makeup';
      case 'Clinic / Doctor':
        return 'e.g., General Consultation, ECG, Checkup';
      case 'Hospital':
        return 'e.g., OPD Consultation, Health Checkup';
      case 'Diagnostic Lab':
        return 'e.g., Blood Test, Thyroid Profile, X-Ray';
      default:
        return 'Type a service you offer';
    }
  }

  /// Opens the Profile-style popup dialog to add or edit a service with its own price & details.
  Future<void> _openAddEditServicePopup({
    IndividualProviderServiceModel? service,
    int? index,
  }) async {
    final result = await showAddEditServiceDialog(
      context,
      existingService: service,
      nameHint: _serviceHintForCategory(),
    );
    if (result == null || !mounted) return;

    final duplicateIndex = _addedServices.indexWhere(
      (s) => s.name.toLowerCase() == result.name.toLowerCase(),
    );
    if (duplicateIndex != -1 && duplicateIndex != index) {
      _snack('"${result.name}" is already added', isSuccess: false);
      return;
    }

    setState(() {
      if (service != null && index != null) {
        _addedServices[index] = result;
      } else {
        _addedServices.add(result);
      }
    });
  }

  double get _baselineFee {
    if (_addedServices.isEmpty) return 0.0;
    final positive =
        _addedServices.map((s) => s.price).where((p) => p > 0).toList();
    if (positive.isEmpty) return _addedServices.first.price;
    return positive.reduce((a, b) => a < b ? a : b);
  }

  bool get _step1Valid =>
      _nameCtrl.text.trim().length >= 2 &&
      (!_isBusiness || _ownerNameCtrl.text.trim().length >= 2) &&
      _selectedCategory.isNotEmpty &&
      _cityCtrl.text.trim().isNotEmpty &&
      _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '').length >= 10 &&
      !_isUploadingPhoto &&
      _logoUrlCtrl.text.trim().isNotEmpty;

  bool get _step2Valid => _addedServices.isNotEmpty;

  void _next() {
    if (_currentStep == 0) {
      if (!_step1Valid) {
        if (_nameCtrl.text.trim().length < 2) {
          _err(_isBusiness
              ? 'Please enter your business or clinic name'
              : 'Please enter your full name');
          return;
        }
        if (_isBusiness && _ownerNameCtrl.text.trim().length < 2) {
          _err('Please enter the owner name');
          return;
        }
        final rawDigits = _phoneCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
        if (rawDigits.length < 10) {
          _err('Please enter a valid 10-digit phone number');
          return;
        }
        if (_cityCtrl.text.trim().isEmpty) {
          _err('Please enter your city in Chhattisgarh');
          return;
        }
        if (_selectedCategory.isEmpty) {
          _err('Please select a primary category');
          return;
        }
        if (_isUploadingPhoto) {
          _err('Please wait for storefront photo upload to finish');
          return;
        }
        if (_logoUrlCtrl.text.trim().isEmpty) {
          _err('Please upload or select a storefront photo');
          return;
        }
      }
    }
    if (_currentStep == 1) {
      if (!_step2Valid) {
        _err('Compulsory: Please add at least one service');
        return;
      }
    }
    if (_currentStep < 2) {
      setState(() => _currentStep++);
      _pageCtrl.animateToPage(_currentStep,
          duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } else {
      _save();
    }
  }

  void _back() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
      _pageCtrl.animateToPage(_currentStep,
          duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _save() async {
    final shiftErr = WorkingHoursHelper.validateShifts(_workingShifts);
    if (shiftErr != null) {
      setState(() => _shiftValidationError = shiftErr);
      _err(shiftErr);
      return;
    }

    setState(() => _isSaving = true);
    try {
      if (!kDevelopmentAuthBypass) {
        final user = AuthService.currentUser;
        if (user == null) throw Exception('Not logged in');

        // Firebase UIDs are NOT UUIDs — convert to deterministic UUID v5 so
        // Postgres UUID columns accept the value without a 400 error.
        final profileUuid = firebaseUidToUuid(user.id);

        final fee = _baselineFee;
        final services = _addedServices
            .map((s) => {
                  'id': s.id,
                  'name': s.name,
                  'description': s.description,
                  'fee': s.price,
                  'price': s.price,
                  'duration': s.durationMinutes,
                  'is_available': s.isAvailable,
                  'image_url': s.imageUrl,
                })
            .toList();

        // Phone: controller holds digits only; prefix +91 for storage
        final rawPhone = _phoneCtrl.text.trim();
        final fullPhone = rawPhone.isNotEmpty
            ? (rawPhone.startsWith('+') ? rawPhone : '+91$rawPhone')
            : '';

        final formattedCity = formatCityName(
            _cityCtrl.text.trim().isNotEmpty ? _cityCtrl.text.trim() : 'Raipur');

        final profileFullName =
            _isBusiness ? _ownerNameCtrl.text.trim() : _nameCtrl.text.trim();
        final ownerNameToSave =
            _isBusiness ? _ownerNameCtrl.text.trim() : null;

        // Ensure the profile row exists and upgrade its role before creating
        // the provider record (FK: providers.profile_id -> profiles.id).
        // Always use the returned profile ID because phone/email unification
        // may resolve to an existing customer profile row.
        final savedProfile = await ProfileRepository().upsert(
          id: user.id,
          role: 'individual_provider',
          fullName: profileFullName,
          phone: fullPhone.isNotEmpty ? fullPhone : null,
          email: user.email,
          city: formattedCity,
        );
        final resolvedProfileId =
            (savedProfile['id']?.toString().trim().isNotEmpty == true)
                ? savedProfile['id'].toString().trim()
                : profileUuid;
        await LocalStorageHelper.setString('user_id', resolvedProfileId);
        await LocalStorageHelper.setString(
            'last_active_role', 'Individual Service Provider');

        // Ensure business coordinates are captured before saving
        await _ensureCoordinates();

        final existingProv = await ProviderRepository().getByProfileId(
          resolvedProfileId,
          email: user.email,
        );
        if (existingProv != null) {
          final existingId = existingProv['id'] as String;
          await ProviderRepository().updateProvider(existingId, {
            'business_name': _nameCtrl.text.trim(),
            if (ownerNameToSave != null && ownerNameToSave.isNotEmpty)
              'owner_name': ownerNameToSave,
            'category': _selectedCategory,
            'services': services,
            'fee': fee,
            'is_business': _isBusiness,
            'city': formattedCity,
            'address': _addressCtrl.text.trim(),
            'latitude': _selectedLat,
            'longitude': _selectedLng,
            'phone': fullPhone,
            if (_bioCtrl.text.trim().isNotEmpty) 'bio': _bioCtrl.text.trim(),
            'working_hours': WorkingHoursHelper.buildWorkingHoursPayload(
              shifts: _workingShifts,
            ),
            if (_logoUrlCtrl.text.trim().isNotEmpty)
              'logo_url': _logoUrlCtrl.text.trim(),
          });
          _savedProviderId = existingId;
        } else {
          final created = await ProviderRepository().create(
            profileId: resolvedProfileId,
            businessName: _nameCtrl.text.trim(),
            ownerName: ownerNameToSave,
            category: _selectedCategory,
            services: services,
            fee: fee,
            isBusiness: _isBusiness,
            city: formattedCity,
            address: _addressCtrl.text.trim(),
            latitude: _selectedLat,
            longitude: _selectedLng,
            phone: fullPhone,
            bio: _bioCtrl.text.trim().isNotEmpty ? _bioCtrl.text.trim() : null,
            workingHours: WorkingHoursHelper.buildWorkingHoursPayload(
              shifts: _workingShifts,
            ),
            logoUrl: _logoUrlCtrl.text.trim(),
          );
          _savedProviderId = created['id']?.toString();
        }
        if (_savedProviderId != null && _savedProviderId!.isNotEmpty) {
          await LocalStorageHelper.setString(
            'active_provider_id',
            _savedProviderId!,
          );
        }

        // Sync back to globals so switching roles keeps context
        if (profileFullName.isNotEmpty) {
          userFullName = profileFullName;
          userName = userFullName.split(' ').first;
          await LocalStorageHelper.setString('user_full_name', userFullName);
        }
        if (fullPhone.isNotEmpty) userPhone = fullPhone;
        userCity = formattedCity;

        // Provider Welcome Notification
        try {
          await NotificationService().createNotification(
            userId: resolvedProfileId,
            title: 'Welcome to TokenX Provider! 🚀',
            body: 'Welcome ${_nameCtrl.text.trim()}! Your digital queue setup is ready. Complete your ID check to activate your profile.',
            type: 'System',
          );
        } catch (_) {}

        // WhatsApp Provider Welcome Message
        if (fullPhone.isNotEmpty) {
          try {
            await WhatsAppService.sendWelcomeMessage(
              phone: fullPhone,
              name: _nameCtrl.text.trim(),
              role: 'Individual Service Provider',
            );
          } catch (_) {}
        }
      }
      if (!mounted) return;
      final action = await Navigator.push<IdCheckResult>(
        context,
        MaterialPageRoute(
          builder: (_) => KycScreenServiceProviders(
            providerId: _savedProviderId,
            category: _selectedCategory,
            providerName: _nameCtrl.text.trim(),
            ownerName: _isBusiness ? _ownerNameCtrl.text.trim() : null,
          ),
        ),
      );
      if (!mounted || action == null) return;
      if (action == IdCheckResult.activate && !isProviderMembershipActive) {
        _showMembershipPaywallSheet();
      } else {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const ProviderDashboardScreen()),
          (r) => false,
        );
      }
    } catch (e, st) {
      if (!mounted) return;
      _err(CrashShieldService.instance.reportAndFormat(
        'provider_setup_save',
        e,
        stack: st,
        fallback: 'Could not save your listing right now. Please try again.',
      ));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showMembershipPaywallSheet() {
    final promoCtrl = TextEditingController();
    bool isPromoApplied = false;
    String? appliedPromoCode;
    int appliedPromoDays = 0;
    String? promoError;

    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF001F5C).withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.workspace_premium, color: Color(0xFF001F5C), size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Activate Listing & Membership',
                              style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              isPromoApplied
                                  ? 'Promo $appliedPromoCode applied · ${promoDurationLabel(appliedPromoDays)}'
                                  : 'TokenX Provider Plan (₹99/year)',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: isPromoApplied ? const Color(0xFF059669) : const Color(0xFF737685),
                                fontWeight: isPromoApplied ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isPromoApplied)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '₹99',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: Colors.grey,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                            Text(
                              'FREE',
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF059669),
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          '₹99/yr',
                          style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.bold, color: const Color(0xFF001F5C)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Text(
                      'Providers cannot post their listing or go live to customers until the ₹99/year membership fee is paid. You cannot open the store until membership is active.',
                      style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF991B1B)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Promo Code Card
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isPromoApplied ? const Color(0xFF10B981) : const Color(0xFFE5E7EB),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Have a Promo Code?',
                          style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        if (isPromoApplied) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFF6EE7B7)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.check_circle, color: Color(0xFF059669), size: 16),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Promo $appliedPromoCode applied! ${promoDurationLabel(appliedPromoDays)}.',
                                    style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF065F46)),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => setSheetState(() {
                                    isPromoApplied = false;
                                    appliedPromoCode = null;
                                    appliedPromoDays = 0;
                                    promoCtrl.clear();
                                    promoError = null;
                                  }),
                                  child: const Icon(Icons.close, size: 16, color: Color(0xFF065F46)),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 38,
                                  child: TextField(
                                    controller: promoCtrl,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    textCapitalization: TextCapitalization.characters,
                                    style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.bold),
                                    decoration: InputDecoration(
                                      hintText: 'Enter promo code (CAPS, no spaces)',
                                      hintStyle: GoogleFonts.poppins(fontSize: 10.5, color: Colors.grey),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 38,
                                child: ElevatedButton(
                                  onPressed: () {
                                    final raw = promoCtrl.text;
                                    final days = resolveProviderPromoDurationDays(raw);
                                    if (days != null) {
                                      setSheetState(() {
                                        isPromoApplied = true;
                                        appliedPromoCode = raw;
                                        appliedPromoDays = days;
                                        promoError = null;
                                      });
                                    } else {
                                      setSheetState(() {
                                        promoError = promoValidationErrorMessage(raw);
                                      });
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF001F5C),
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  child: Text('Apply', style: GoogleFonts.poppins(fontSize: 12, color: Colors.white)),
                                ),
                              ),
                            ],
                          ),
                          if (promoError != null) ...[
                            const SizedBox(height: 4),
                            Text(promoError!, style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFFDC2626))),
                          ],
                        ],
                      ],
                    ),
                  ),
                  if (!isPromoApplied) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Pay securely via Razorpay (Token-X)\n100% of customer service fees are paid directly to you.',
                        style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF1E40AF)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        String? codeToRedeem =
                            isPromoApplied ? appliedPromoCode : null;
                        int daysToRedeem = appliedPromoDays;
                        if (codeToRedeem == null && promoCtrl.text.isNotEmpty) {
                          final raw = promoCtrl.text;
                          final days = resolveProviderPromoDurationDays(raw);
                          if (days == null) {
                            setSheetState(() {
                              promoError = promoValidationErrorMessage(raw);
                            });
                            return;
                          }
                          codeToRedeem = raw;
                          daysToRedeem = days;
                        }
                        Navigator.pop(ctx);
                        if (codeToRedeem != null) {
                          final code = codeToRedeem;
                          final days = daysToRedeem > 0
                              ? daysToRedeem
                              : kProviderSubscriptionDurationDays;
                          final now = DateTime.now();
                          final expiry = now.add(Duration(days: days));
                          isProviderMembershipPaid = true;
                          providerMembershipExpiryDate = expiry;
                          providerMembershipPurchasedDate = now;
                          await LocalStorageHelper.setString('provider_membership_paid', 'true');
                          await LocalStorageHelper.setString('provider_membership_expiry', expiry.toIso8601String());
                          await LocalStorageHelper.setString('provider_membership_purchased', now.toIso8601String());
                          await LocalStorageHelper.setString('provider_membership_promo', code);
                          final hist = [
                            {
                              'id': 'MEM-${now.millisecondsSinceEpoch}',
                              'plan': providerMembershipPlanName,
                              'amount': 0.0,
                              'purchased_at': now.toIso8601String(),
                              'valid_from': now.toIso8601String(),
                              'valid_until': expiry.toIso8601String(),
                              'status': 'ACTIVE',
                              'payment_method': 'Promo Code ($code)',
                              'transaction_ref': 'PROMO-$code-${now.millisecondsSinceEpoch}',
                              'promo_code': code,
                            }
                          ];
                          providerMembershipHistory = hist;
                          await LocalStorageHelper.setString('provider_membership_history', jsonEncode(hist));
                          final pid = _savedProviderId ??
                              await LocalStorageHelper.getString('active_provider_id');
                          if (pid != null && pid.isNotEmpty) {
                            try {
                              await ProviderRepository().updateProvider(pid, {
                                'is_active': true,
                                'is_open': true,
                                'is_verified': true,
                              });
                              await ProviderRepository().setOpenStatus(pid, true);
                            } catch (_) {}
                          }
                          try {
                            await NotificationService().notifySubscriptionActivated(
                              providerId: pid ?? AuthService.currentUser?.id ?? kDevProviderId,
                              expiryDate: expiry,
                              amount: 0.0,
                            );
                          } catch (_) {}
                          if (mounted) {
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(builder: (_) => const ProviderDashboardScreen()),
                              (r) => false,
                            );
                          }
                        } else {
                          await _payMembershipAndGoLive();
                        }
                      },
                      icon: Icon(isPromoApplied ? Icons.card_giftcard : Icons.payment, color: Colors.white),
                      label: Text(
                        isPromoApplied
                            ? 'Claim ${promoDurationLabel(appliedPromoDays)} & Post Live'
                            : 'Pay ₹99/yr & Post Listing Live',
                        style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isPromoApplied ? const Color(0xFF059669) : const Color(0xFF001F5C),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.pushAndRemoveUntil(
                          context,
                          MaterialPageRoute(builder: (_) => const ProviderDashboardScreen()),
                          (r) => false,
                        );
                      },
                      child: Text('Save as Draft & Pay Later', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685))),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _payMembershipAndGoLive() async {
    final now = DateTime.now();
    final expiry = now.add(const Duration(days: kProviderSubscriptionDurationDays));
    final txnRef = 'SUB-${now.millisecondsSinceEpoch}';

    final outcome = await RazorpayPaymentService.payProviderSubscription(
      amount: kProviderAnnualSubscriptionFee,
      transactionRef: txnRef,
      prefillName: _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : null,
      prefillEmail: userEmail.isNotEmpty ? userEmail : null,
      prefillContact: _phoneCtrl.text.trim().isNotEmpty ? _phoneCtrl.text.trim() : null,
    );

    if (!outcome.succeeded) {
      if (mounted && outcome.message != null) {
        _err(outcome.message!);
      }
      return;
    }

    isProviderMembershipPaid = true;
    providerMembershipExpiryDate = expiry;
    providerMembershipPurchasedDate = now;
    await LocalStorageHelper.setString('provider_membership_paid', 'true');
    await LocalStorageHelper.setString('provider_membership_expiry', expiry.toIso8601String());
    await LocalStorageHelper.setString('provider_membership_purchased', now.toIso8601String());

    final hist = [
      {
        'id': 'MEM-${now.millisecondsSinceEpoch}',
        'plan': providerMembershipPlanName,
        'amount': kProviderAnnualSubscriptionFee,
        'purchased_at': now.toIso8601String(),
        'valid_from': now.toIso8601String(),
        'valid_until': expiry.toIso8601String(),
        'status': 'ACTIVE',
        'payment_method': outcome.paymentMethod,
        'transaction_ref': outcome.transactionRef,
      }
    ];
    providerMembershipHistory = hist;
    await LocalStorageHelper.setString('provider_membership_history', jsonEncode(hist));

    if (_savedProviderId != null && _savedProviderId!.isNotEmpty) {
      try {
        await ProviderRepository().updateProvider(_savedProviderId!, {
          'is_active': true,
          'is_open': true,
        });
      } catch (_) {}
    }

    try {
      await NotificationService().notifySubscriptionActivated(
        providerId: _savedProviderId ?? AuthService.currentUser?.id ?? kDevProviderId,
        expiryDate: expiry,
        amount: kProviderAnnualSubscriptionFee,
      );
    } catch (_) {}

    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const ProviderDashboardScreen()),
        (r) => false,
      );
    }
  }

  void _snack(String msg, {bool isSuccess = true}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Row(children: [
          Container(
              width: 4,
              height: 20,
              decoration: BoxDecoration(
                  color: isSuccess ? const Color(0xFF10B981) : const Color(0xFFFF6B6B),
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 12),
          Expanded(
              child: Text(msg,
                  style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.white))),
        ]),
        backgroundColor: const Color(0xFF1A1C2E),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 84),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ));
  }

  void _err(String msg) => _snack(msg, isSuccess: false);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildProgress(),
            Expanded(
              child: PageView(
                controller: _pageCtrl,
                physics: const NeverScrollableScrollPhysics(),
                children: [_step1(), _step2(), _step3()],
              ),
            ),
            _buildNav(),
          ],
        ),
      ),
    );
  }

  // Header + progress bar merged into one gradient container to avoid colour seam
  Widget _buildHeader() {
    const titles = ['Your Identity', 'Services & Pricing', 'Location & Hours'];
    const subtitles = [
      'How customers will find you',
      'What you offer & how you charge',
      'Where to find you & when',
    ];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: _back,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.arrow_back, color: Colors.white, size: 18),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Step ${_currentStep + 1} of 3',
                      style: GoogleFonts.poppins(
                          color: Colors.white.withOpacity(0.65),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 1),
                    Text(titles[_currentStep],
                        style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold)),
                    Text(subtitles[_currentStep],
                        style: GoogleFonts.poppins(
                            color: Colors.white.withOpacity(0.65), fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Progress bar — inside the same gradient container, no seam
          Row(
            children: List.generate(3, (i) {
              final done = i < _currentStep;
              final active = i == _currentStep;
              return Expanded(
                child: Container(
                  margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                  height: 4,
                  decoration: BoxDecoration(
                    color: done
                        ? const Color(0xFF4ADE80)
                        : active
                            ? Colors.white
                            : Colors.white.withOpacity(0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildProgress() {
    return const SizedBox.shrink(); // merged into _buildHeader
  }

  // -- Step 1: Identity -------------------------------------------------------
  Widget _step1() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _card([
          _title('Basic Details'),
          const SizedBox(height: 4),
          _subtitle('This is shown publicly on your provider card.'),
          const SizedBox(height: 18),

          // Individual / Business toggle
          _lbl('Provider Type', req: false),
          Row(children: [
            _toggle('Individual', Icons.person_outline, !_isBusiness,
                () => setState(() => _isBusiness = false)),
            const SizedBox(width: 10),
            _toggle('Business / Clinic', Icons.business_outlined, _isBusiness,
                () => setState(() {
                      _isBusiness = true;
                      if (_ownerNameCtrl.text.isEmpty && userFullName.isNotEmpty) {
                        _ownerNameCtrl.text = userFullName;
                      }
                    })),
          ]),
          const SizedBox(height: 18),

          _lbl(_isBusiness ? 'Business / Clinic Name' : 'Your Full Name',
              req: true),
          _tf(_nameCtrl,
              hint: _isBusiness ? 'e.g., Rajesh Verma Clinic' : 'e.g., Rajesh Verma',
              icon: _isBusiness ? Icons.business_outlined : Icons.badge_outlined),
          if (_isBusiness) ...[
            const SizedBox(height: 14),
            _lbl('Owner Name', req: true),
            _tf(_ownerNameCtrl,
                hint: 'e.g., Rajesh Verma',
                icon: Icons.person_outline),
          ],
          const SizedBox(height: 14),

          _lbl('Phone Number', req: true),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            onChanged: (_) => setState(() {}),
            decoration: _dec(hint: '98765 43210').copyWith(
              prefixIcon: null,
              prefix: Padding(
                padding: const EdgeInsets.only(left: 14, right: 4),
                child: Text(
                  '+91 ',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF111827),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          _lbl('City', req: true),
          _tf(_cityCtrl,
              hint: 'e.g., Raipur, Bhilai, Bilaspur', icon: Icons.location_city_outlined),
        ]),

        const SizedBox(height: 14),

        _card([
          _title('Primary Category'),
          _subtitle('Select the category that best describes your service.'),
          _reqNote(),
          const SizedBox(height: 14),

          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.8,
            children: _categories.map((c) {
              final sel = _selectedCategory == c.name;
              final isActive = _activeCategories.contains(c.name);
              return GestureDetector(
                onTap: () {
                  if (!isActive) {
                    _showComingSoonDialog(c.name);
                    return;
                  }
                  setState(() {
                    _selectedCategory = c.name;
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: !isActive
                        ? const Color(0xFFF9FAFB)
                        : (sel ? c.color.withValues(alpha: 0.12) : Colors.white),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: !isActive
                          ? const Color(0xFFE5E7EB)
                          : (sel ? c.color : const Color(0xFFE5E7EB)),
                      width: sel ? 1.5 : 1,
                    ),
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Row(children: [
                        Icon(c.icon,
                            color: !isActive
                                ? const Color(0xFF9CA3AF)
                                : (sel ? c.color : const Color(0xFF9CA3AF)),
                            size: 18),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(c.name,
                              style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight:
                                      sel ? FontWeight.w700 : FontWeight.w500,
                                  color: !isActive
                                      ? const Color(0xFF9CA3AF)
                                      : (sel ? c.color : const Color(0xFF374151))),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                        ),
                      ]),
                      if (!isActive)
                        Positioned(
                          top: -3,
                          right: -4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
                            ),
                            child: Text(
                              'Soon',
                              style: GoogleFonts.poppins(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF6B7280),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ]),

        const SizedBox(height: 14),

        _card([
          _titleWithStar('Business / Storefront Photo'),
          const SizedBox(height: 4),
          _subtitle(
              'Input an image URL, upload from gallery, or choose a preset for your storefront/clinic. This photo is shown on your live customer profile.'),
          _reqNote(),
          const SizedBox(height: 14),

          // Live Photo Preview
          if (_logoUrlCtrl.text.trim().isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  ImageUploadService.buildImage(
                    _logoUrlCtrl.text.trim(),
                    height: 160,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      height: 140,
                      color: const Color(0xFFF3F4F6),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.broken_image_outlined,
                              color: Color(0xFFBA1A1A), size: 36),
                          const SizedBox(height: 6),
                          Text('Invalid image link. Please provide a working URL.',
                              style: GoogleFonts.poppins(
                                  fontSize: 12, color: const Color(0xFFBA1A1A))),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_circle, color: Color(0xFF4ADE80), size: 14),
                        const SizedBox(width: 4),
                        Text('Active Business Photo',
                            style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: Colors.white,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isUploadingPhoto
                    ? null
                    : () async {
                        setState(() => _isUploadingPhoto = true);
                        try {
                          final existingBytes = await ImageUploadService
                              .resolveBytesFromUrlOrDataUri(
                            _logoUrlCtrl.text.trim(),
                          );
                          if (!mounted) return;
                          if (existingBytes == null) {
                            _err('Could not load this image for editing. Try uploading from gallery.');
                            return;
                          }
                          final editedBytes =
                              await StorefrontImageEditorSheet.show(
                            context,
                            imageBytes: existingBytes,
                          );
                          if (editedBytes == null || !mounted) return;
                          final editedUrl =
                              await ImageUploadService.uploadImageBytes(
                            editedBytes,
                            extension: 'png',
                          );
                          if (!mounted) return;
                          if (editedUrl != null && editedUrl.isNotEmpty) {
                            setState(() => _logoUrlCtrl.text = editedUrl);
                            _snack('Storefront poster adjusted & saved');
                          }
                        } finally {
                          if (mounted) setState(() => _isUploadingPhoto = false);
                        }
                      },
                icon: const Icon(Icons.crop_rotate, size: 17, color: Color(0xFF0052CC)),
                label: Text(
                  'Adjust & Crop Poster',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                    color: const Color(0xFF0052CC),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                  side: const BorderSide(color: Color(0xFF93C5FD), width: 1.2),
                  backgroundColor: const Color(0xFFEFF6FF),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[
            Container(
              height: 120,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFBA1A1A).withValues(alpha: 0.35),
                  style: BorderStyle.solid,
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.add_photo_alternate_outlined,
                      size: 36, color: Color(0xFFBA1A1A)),
                  const SizedBox(height: 6),
                  Text('No business photo added yet',
                      style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1B1C1C))),
                  Text('Mandatory to list on TokenX across Chhattisgarh',
                      style: GoogleFonts.poppins(
                          fontSize: 11, color: const Color(0xFF737685))),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Gallery Upload Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isUploadingPhoto
                  ? null
                  : () async {
                      setState(() => _isUploadingPhoto = true);
                      try {
                        final pickedUrl = await ImageUploadService
                            .pickEditAndUploadStorefrontImage(context);
                        if (pickedUrl != null &&
                            pickedUrl.isNotEmpty &&
                            mounted) {
                          setState(() {
                            _logoUrlCtrl.text = pickedUrl;
                          });
                        }
                      } finally {
                        if (mounted) setState(() => _isUploadingPhoto = false);
                      }
                    },
              icon: _isUploadingPhoto
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF001F5C),
                      ),
                    )
                  : const Icon(Icons.photo_library_outlined,
                      size: 18, color: Color(0xFF001F5C)),
              label: Text(
                _isUploadingPhoto
                    ? 'Uploading Photo...'
                    : 'Upload Photo from Gallery',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: const Color(0xFF001F5C),
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                    vertical: 12, horizontal: 16),
                side: const BorderSide(
                    color: Color(0xFF001F5C), width: 1.5),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text('OR ENTER IMAGE URL',
                    style: GoogleFonts.poppins(
                        fontSize: 10,
                        color: const Color(0xFF9CA3AF),
                        fontWeight: FontWeight.bold)),
              ),
              const Expanded(child: Divider(color: Color(0xFFE5E7EB))),
            ],
          ),
          const SizedBox(height: 12),

          _lbl('Business Photo Link / Direct URL', req: true),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _logoUrlCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: _dec(hint: 'https://... image link or pick preset below')
                      .copyWith(
                    prefixIcon: const Icon(Icons.link, size: 20, color: Color(0xFF737685)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                icon: const Icon(Icons.content_paste, size: 20),
                tooltip: 'Paste from clipboard',
                onPressed: () async {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null && data!.text!.trim().isNotEmpty) {
                    setState(() {
                      _logoUrlCtrl.text = data.text!.trim();
                    });
                  }
                },
              ),
              if (_logoUrlCtrl.text.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.clear, size: 20),
                  onPressed: () => setState(() => _logoUrlCtrl.clear()),
                ),
            ],
          ),
          const SizedBox(height: 12),

          Text('Or choose a verified business preset:',
              style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF4B5563))),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: (_categoryPhotoPresets[_selectedCategory] ??
                    _categoryPhotoPresets['Other']!)
                .map((preset) {
              final isSelected = _logoUrlCtrl.text.trim() == preset['url'];
              return InkWell(
                onTap: () {
                  setState(() {
                    _logoUrlCtrl.text = preset['url']!;
                  });
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF001F5C)
                        : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFF001F5C)
                          : const Color(0xFFE5E7EB),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isSelected ? Icons.check : Icons.photo_library_outlined,
                        size: 14,
                        color: isSelected ? Colors.white : const Color(0xFF374151),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        preset['label']!,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w500,
                          color: isSelected ? Colors.white : const Color(0xFF374151),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ]),
        const SizedBox(height: 80),
      ]),
    );
  }

  // -- Step 2: Services & Pricing ---------------------------------------------
  Widget _step2() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(children: [
        _card([
          _titleWithStar('Services You Offer'),
          _subtitle(
              'Tap "+ Add Service" to fill each service\'s name, individual price, duration, and description.'),
          _reqNote(),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () => _openAddEditServicePopup(),
              icon: const Icon(Icons.add, size: 20, color: Colors.white),
              label: Text(
                'Add Service',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0052CC),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (_addedServices.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline,
                      size: 18, color: Color(0xFF9CA3AF)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No services added yet. Tap "Add Service" above to add services with individual pricing.',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFF6B7280),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            ..._addedServices.asMap().entries.map((entry) {
              final idx = entry.key;
              final s = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: const Color(0xFF0052CC).withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF0052CC).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.design_services_outlined,
                            color: Color(0xFF0052CC),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF1B1C1C),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Icon(Icons.schedule,
                                      size: 13, color: Color(0xFF737685)),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${s.durationMinutes} mins',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11.5,
                                      color: const Color(0xFF737685),
                                    ),
                                  ),
                                ],
                              ),
                              if (s.description.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  s.description,
                                  style: GoogleFonts.poppins(
                                    fontSize: 11.5,
                                    color: const Color(0xFF6B7280),
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              s.price == 0 ? 'Free' : '₹${s.price.toInt()}',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF0052CC),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  constraints: const BoxConstraints(
                                      minWidth: 32, minHeight: 32),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.edit_outlined,
                                      size: 18, color: Color(0xFF0052CC)),
                                  tooltip: 'Edit service',
                                  onPressed: () => _openAddEditServicePopup(
                                    service: s,
                                    index: idx,
                                  ),
                                ),
                                IconButton(
                                  constraints: const BoxConstraints(
                                      minWidth: 32, minHeight: 32),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.delete_outline,
                                      size: 18, color: Color(0xFFBA1A1A)),
                                  tooltip: 'Remove service',
                                  onPressed: () => setState(
                                      () => _addedServices.removeAt(idx)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF059669).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(children: [
                const Icon(Icons.check_circle_outline,
                    color: Color(0xFF059669), size: 16),
                const SizedBox(width: 8),
                Text(
                    '${_addedServices.length} service${_addedServices.length > 1 ? 's' : ''} added with individual pricing',
                    style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFF059669),
                        fontWeight: FontWeight.w600)),
              ]),
            ),
          ],
        ]),
        const SizedBox(height: 14),
        _card([
          _title('How Pricing Works'),
          const SizedBox(height: 6),
          Text(
            'Each service you added above displays its own exact fee to customers. Customers pay your service fee directly to you via QR/UPI on visit.',
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: const Color(0xFF6B7280),
              height: 1.5,
            ),
          ),
        ]),
        const SizedBox(height: 80),
      ]),
    );
  }

  // -- Step 3: Location & Hours -----------------------------------------------
  Widget _step3() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(children: [
        _card([
          _title('Clinic / Service Address'),
          _subtitle('Shown to customers so they can locate you.'),
          _reqNote(),
          const SizedBox(height: 14),
          _lbl('Full Address', req: true),
          AddressAutocompleteField(
            controller: _addressCtrl,
            label: '',
            hint: 'e.g., 12, Shankar Nagar, Raipur or Civic Centre, Bhilai',
            maxLines: 2,
            onPlaceSelected: (result) {
              setState(() {
                _addressCtrl.text = result.displayName;
                if (result.city != null && result.city!.trim().isNotEmpty) {
                  _cityCtrl.text = formatCityName(result.city!.trim());
                } else {
                  final detected = extractCityName(result.displayName);
                  if (detected.isNotEmpty) {
                    _cityCtrl.text = formatCityName(detected);
                  }
                }
                _selectedLat = result.latitude;
                _selectedLng = result.longitude;
              });
            },
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isDetectingLocation ? null : _detectCurrentGpsLocation,
              icon: _isDetectingLocation
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location, size: 18, color: Color(0xFF0052CC)),
              label: Text(
                _isDetectingLocation ? 'Detecting Location...' : 'Use Current GPS Location',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0052CC),
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFF0052CC)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          if (_selectedLat != null && _selectedLng != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF10B981)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, size: 18, color: Color(0xFF10B981)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Business pinned on map: ${_selectedLat!.toStringAsFixed(4)}, ${_selectedLng!.toStringAsFixed(4)}',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF065F46),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ]),

        const SizedBox(height: 14),

        _card([
          _title('Working Hours'),
          _subtitle(
            'Set single or split-shift sessions (e.g. 9 AM–12 PM & 3 PM–9 PM).',
          ),
          const SizedBox(height: 14),
          WorkingShiftScheduleEditor(
            shifts: _workingShifts,
            errorText: _shiftValidationError,
            onChanged: (updatedShifts) {
              setState(() {
                _shiftValidationError = null;
                _workingShifts = updatedShifts;
              });
            },
          ),
        ]),

        const SizedBox(height: 14),

        _card([
          _title('About You'),
          _subtitle('Optional — helps build trust with new patients/customers.'),
          const SizedBox(height: 14),
          _lbl('Short Bio', req: false),
          TextField(
            controller: _bioCtrl,
            maxLines: 4,
            decoration: _dec(
                hint: 'Tell customers about your experience and speciality...'),
          ),
        ]),

        const SizedBox(height: 80),
      ]),
    );
  }

  // -- Bottom nav bar ---------------------------------------------------------
  Widget _buildNav() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 12,
              offset: const Offset(0, -3))
        ],
      ),
      child: Row(children: [
        if (_currentStep > 0) ...[
          Expanded(
            flex: 2,
            child: OutlinedButton(
              onPressed: _back,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                side: const BorderSide(color: Color(0xFFD1D5DB)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('Back',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF374151))),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          flex: 3,
          child: ElevatedButton(
            onPressed: _isSaving ? null : _next,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0052CC),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                          _currentStep == 2 ? 'Submit Profile' : 'Continue',
                          style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 15)),
                      const SizedBox(width: 6),
                      Icon(
                          _currentStep == 2
                              ? Icons.check_circle_outline
                              : Icons.arrow_forward,
                          color: Colors.white,
                          size: 18),
                    ],
                  ),
          ),
        ),
      ]),
    );
  }

  // -- Shared UI helpers ------------------------------------------------------

  Widget _card(List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, 2))
          ],
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  Widget _title(String t) => Text(t,
      style: GoogleFonts.poppins(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF111827)));

  Widget _titleWithStar(String t) => Text.rich(
        TextSpan(
          text: t,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF111827),
          ),
          children: const [
            TextSpan(
              text: ' *',
              style: TextStyle(
                color: Color(0xFFDC2626),
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ],
        ),
      );

  Widget _subtitle(String t) => Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(t,
          style: GoogleFonts.poppins(
              fontSize: 12, color: const Color(0xFF6B7280))));

  Widget _reqNote() => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(children: [
          Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                  color: Color(0xFFBA1A1A), shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text('Required to continue',
              style: GoogleFonts.poppins(
                  fontSize: 10,
                  color: const Color(0xFFBA1A1A),
                  fontWeight: FontWeight.w500)),
        ]),
      );

  Widget _lbl(String t, {bool req = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 2),
        child: Row(children: [
          Flexible(
            child: Text(t,
                style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF374151))),
          ),
          if (req) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFFFF6B6B).withOpacity(0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text('Required',
                  style: GoogleFonts.poppins(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFFBA1A1A),
                      letterSpacing: 0.3)),
            ),
          ],
        ]),
      );

  Widget _tf(TextEditingController ctrl,
      {required String hint,
      required IconData icon,
      TextInputType kb = TextInputType.text}) {
    return TextField(
      controller: ctrl,
      keyboardType: kb,
      onChanged: (_) => setState(() {}),
      decoration: _dec(hint: hint, icon: icon),
    );
  }

  InputDecoration _dec({required String hint, IconData? icon}) =>
      InputDecoration(
        hintText: hint,
        hintStyle:
            GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF9CA3AF)),
        prefixIcon: icon != null
            ? Icon(icon, size: 18, color: const Color(0xFF9CA3AF))
            : null,
        filled: true,
        fillColor: const Color(0xFFF9FAFB),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide:
                const BorderSide(color: Color(0xFF0052CC), width: 1.5)),
      );

  Widget _toggle(String label, IconData icon, bool sel, VoidCallback onTap) =>
      Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
            decoration: BoxDecoration(
              color: sel
                  ? const Color(0xFF0052CC).withOpacity(0.08)
                  : const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: sel ? const Color(0xFF0052CC) : const Color(0xFFE5E7EB),
                width: sel ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon,
                    size: 15,
                    color: sel
                        ? const Color(0xFF0052CC)
                        : const Color(0xFF9CA3AF)),
                const SizedBox(width: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        maxLines: 1,
                        style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight:
                                sel ? FontWeight.w700 : FontWeight.w500,
                            color: sel
                                ? const Color(0xFF0052CC)
                                : const Color(0xFF6B7280))),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  void dispose() {
    _pageCtrl.dispose();
    _nameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _cityCtrl.dispose();
    _logoUrlCtrl.dispose();
    _addressCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }
}

class _Cat {
  final String name;
  final IconData icon;
  final Color color;
  const _Cat(this.name, this.icon, this.color);
}

