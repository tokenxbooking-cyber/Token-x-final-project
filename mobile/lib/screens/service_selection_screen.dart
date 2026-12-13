import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/services_data.dart';
import '../globals.dart';
import '../models/provider_model.dart';
import '../services/auth_service.dart';
import '../services/insforge_repository.dart';
import '../services/map_config.dart';
import '../services/image_upload_service.dart';
import 'home_screen.dart';
import 'search_screen.dart';
import 'booking_confirmation_screen.dart';
import 'booking_history_screen.dart';
import 'customer_profile_screen.dart';

class ServiceSelectionScreen extends StatefulWidget {
  final ServiceItemModel? selectedService;
  final ProviderModel? provider;

  const ServiceSelectionScreen({
    super.key,
    this.selectedService,
    this.provider,
  });

  /// Customers may only book slots for Today, Tomorrow, or Day After Tomorrow.
  static List<Map<String, String>> buildAllowedBookingDates([DateTime? anchor]) {
    final now = anchor ?? DateTime.now();
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const shortLabels = ['Today', 'Tomorrow', 'Day After'];
    const fullLabels = ['Today', 'Tomorrow', 'Day After Tomorrow'];

    return List.generate(3, (i) {
      final d = now.add(Duration(days: i));
      final weekday = days[d.weekday - 1];
      final month = months[d.month - 1];
      return {
        'label': shortLabels[i],
        'fullLabel': fullLabels[i],
        'day': weekday,
        'date': '${d.day}',
        'month': month,
        'year': '${d.year}',
        'shortDate': '${d.day} $month',
        'full': '${fullLabels[i]} ($weekday, ${d.day} $month)',
      };
    });
  }

  /// Normalizes the customer's checked services into `{name, fee, duration}` maps
  /// so multiple services can share a single token and time slot.
  static List<Map<String, dynamic>> extractSelectedServices(
    List<dynamic>? rawServices,
    Set<int> selectedIndices,
  ) {
    if (rawServices == null || rawServices.isEmpty) return const [];
    final indices = selectedIndices
        .where((idx) => idx >= 0 && idx < rawServices.length)
        .toList()
      ..sort();

    final result = <Map<String, dynamic>>[];
    for (final idx in indices) {
      final raw = rawServices[idx];
      final s = raw is Map<String, dynamic>
          ? raw
          : (raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});
      final name = s['name']?.toString().trim().isNotEmpty == true
          ? s['name'].toString().trim()
          : 'Service ${idx + 1}';
      final rawFee = s['fee'] ?? s['price'] ?? 0;
      final fee = rawFee is num
          ? rawFee.toDouble()
          : (double.tryParse(rawFee.toString()) ?? 0.0);
      final duration = int.tryParse(s['duration']?.toString() ?? '') ?? 30;
      result.add({
        'name': name,
        'fee': fee,
        'duration': duration,
      });
    }
    return result;
  }

  /// Total combined provider service fee paid at the venue for all selected services.
  static double sumSelectedServicesFee(List<Map<String, dynamic>> services) {
    var total = 0.0;
    for (final s in services) {
      final fee = s['fee'];
      if (fee is num) {
        total += fee.toDouble();
      } else if (fee != null) {
        total += double.tryParse(fee.toString()) ?? 0.0;
      }
    }
    return total;
  }

  /// Total combined duration (minutes) across all selected services.
  static int sumSelectedServicesDuration(List<Map<String, dynamic>> services) {
    var total = 0;
    for (final s in services) {
      final d = s['duration'];
      total += d is num ? d.toInt() : (int.tryParse(d?.toString() ?? '') ?? 30);
    }
    return total;
  }

  /// Joins selected service names cleanly for single-token booking storage & UI.
  static String formatCombinedServiceNames(
    List<Map<String, dynamic>> services, {
    required String fallback,
  }) {
    if (services.isEmpty) return fallback;
    return services
        .map((s) => s['name']?.toString().trim() ?? '')
        .where((n) => n.isNotEmpty)
        .join(', ');
  }

  @override
  State<ServiceSelectionScreen> createState() => _ServiceSelectionScreenState();
}

class _ServiceSelectionScreenState extends State<ServiceSelectionScreen> {
  int _selectedIndex = 1; // Search flow
  int _selectedDateIndex = 0;
  int _selectedTimeIndex = 0;
  final Set<int> _selectedServiceIndices = <int>{};
  
  // Food & Restaurant specific state:
  String _orderType = 'Take away'; // 'Take away' or 'Dining'
  late List<MenuItemModel> _menuItems;

  late ServiceItemModel _activeService;
  ProviderModel? _provider;

  List<Map<String, String>> _dates = [];
  List<Map<String, dynamic>> _times = [];
  final List<Map<String, dynamic>> _reviews = [];

  @override
  void initState() {
    super.initState();
    _provider = widget.provider;
    _activeService = widget.selectedService ?? AppServicesData.allServices.first;
    _initDates();

    if (_provider != null) {
      _times = _generateTimeSlots(_provider!.workingHours);
      _ensureDefaultServiceSelected();
    }
    // Always fetch latest provider info and reviews from DB
    _loadProviderFromDb();
    _loadReviews();

    if (_activeService.isFoodService && _activeService.sampleMenu != null) {
      _menuItems = _activeService.sampleMenu!
          .map((item) => MenuItemModel(
                id: item.id,
                name: item.name,
                price: item.price,
                description: item.description,
                quantity: item.quantity,
              ))
          .toList();
    } else {
      _menuItems = [];
    }
  }

  void _initDates() {
    _dates = ServiceSelectionScreen.buildAllowedBookingDates();
  }

  TimeOfDay? _parseTimeString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final str = raw.trim().toUpperCase();

    // Match 12-hour: e.g. "10:00 AM", "10:30 PM", "10 AM", "9 PM"
    final amPmMatch = RegExp(r'^(\d{1,2})(?::(\d{2}))?\s*(AM|PM)$').firstMatch(str);
    if (amPmMatch != null) {
      int hour = int.parse(amPmMatch.group(1)!);
      int minute = amPmMatch.group(2) != null ? int.parse(amPmMatch.group(2)!) : 0;
      final isPm = amPmMatch.group(3) == 'PM';
      if (isPm && hour < 12) hour += 12;
      if (!isPm && hour == 12) hour = 0;
      return TimeOfDay(hour: hour, minute: minute);
    }

    // Match 24-hour: e.g. "10:00", "22:00"
    final h24Match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(str);
    if (h24Match != null) {
      int hour = int.parse(h24Match.group(1)!);
      int minute = int.parse(h24Match.group(2)!);
      return TimeOfDay(hour: hour, minute: minute);
    }

    return null;
  }

  List<Map<String, dynamic>> _generateTimeSlots(Map<String, dynamic>? workingHours) {
    TimeOfDay start = const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay end = const TimeOfDay(hour: 18, minute: 0);

    if (workingHours != null) {
      final s = _parseTimeString(workingHours['start']?.toString());
      final e = _parseTimeString(workingHours['end']?.toString());
      if (s != null) start = s;
      if (e != null) end = e;
    }

    int startMin = start.hour * 60 + start.minute;
    int endMin = end.hour * 60 + end.minute;

    if (endMin <= startMin) {
      endMin = startMin + 8 * 60; // 8-hour shift fallback
    }

    final List<Map<String, dynamic>> slots = [];
    int current = startMin;
    while (current <= endMin) {
      final h = current ~/ 60;
      final m = current % 60;
      final hour12 = (h % 12 == 0) ? 12 : (h % 12);
      final amPm = (h < 12 || h == 24) ? 'AM' : 'PM';
      final timeStr = '${hour12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $amPm';
      slots.add({
        'time': timeStr,
        'available': true,
      });
      current += 30; // 30-minute interval
    }

    if (slots.isEmpty) {
      slots.add({'time': '10:00 AM', 'available': true});
    }
    return slots;
  }

  double get _currentRating {
    if (_reviews.isNotEmpty) {
      double total = 0.0;
      int count = 0;
      for (final r in _reviews) {
        final val = double.tryParse(r['rating']?.toString() ?? '0') ?? 0.0;
        if (val > 0) {
          total += val;
          count++;
        }
      }
      if (count > 0) {
        final avg = total / count;
        // Rating can NEVER be 0.0; minimum is 1.0, maximum is 5.0
        return double.parse(avg.clamp(1.0, 5.0).toStringAsFixed(1));
      }
    }
    if (_provider != null && _provider!.rating > 0) {
      return double.parse(_provider!.rating.clamp(1.0, 5.0).toStringAsFixed(1));
    }
    return 5.0; // Baseline default for provider, NEVER 0.0!
  }

  Future<void> _loadReviews() async {
    final provId = (_provider?.id.isNotEmpty == true)
        ? _provider!.id
        : (widget.selectedService?.id ?? '');
    if (provId.isEmpty) return;
    try {
      final reviews = await ReviewRepository().getReviewsByProvider(provId);
      if (mounted && reviews.isNotEmpty) {
        setState(() {
          _reviews.clear();
          _reviews.addAll(reviews);
          if (_provider != null) {
            _provider = _provider!.copyWith(rating: _currentRating);
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _loadProviderFromDb() async {
    final provId = (_provider?.id.isNotEmpty == true)
        ? _provider!.id
        : (widget.selectedService?.id ?? '');
    if (provId.isNotEmpty) {
      try {
        final data = await ProviderRepository().getById(provId);
        if (data != null && mounted) {
          setState(() {
            _provider = ProviderModel.fromJson(data);
            _times = _generateTimeSlots(_provider!.workingHours);
            _ensureDefaultServiceSelected();
          });
        }
      } catch (_) {}
      await _loadReviews();
    }
    if (mounted && _times.isEmpty) {
      setState(() {
        _times = _generateTimeSlots(null);
      });
    }
  }

  double get _calculatedTotal {
    if (_activeService.isFoodService) {
      double total = 0;
      for (var item in _menuItems) {
        total += item.price * item.quantity;
      }
      return total > 0 ? total : _activeService.startingPrice;
    }
    return _activeService.startingPrice;
  }

  void _ensureDefaultServiceSelected() {
    final services = _provider?.services;
    if (services == null || services.isEmpty) return;
    _selectedServiceIndices.removeWhere((i) => i < 0 || i >= services.length);
    if (_selectedServiceIndices.isNotEmpty) return;
    for (var i = 0; i < services.length; i++) {
      final s = services[i];
      if (s is! Map || s['is_available'] != false) {
        _selectedServiceIndices.add(i);
        return;
      }
    }
    _selectedServiceIndices.add(0);
  }

  List<Map<String, dynamic>> get _selectedServiceItems {
    _ensureDefaultServiceSelected();
    return ServiceSelectionScreen.extractSelectedServices(
      _provider?.services,
      _selectedServiceIndices,
    );
  }

  double get _serviceFee {
    if (_activeService.isFoodService) {
      return _calculatedTotal;
    }
    final items = _selectedServiceItems;
    if (items.isNotEmpty) {
      return ServiceSelectionScreen.sumSelectedServicesFee(items);
    }
    if (_provider?.hourlyRate != null) {
      return _provider!.hourlyRate!;
    }
    return _calculatedTotal;
  }

  String get _selectedServiceName {
    return ServiceSelectionScreen.formatCombinedServiceNames(
      _selectedServiceItems,
      fallback: '${_getCategoryName()} Service',
    );
  }

  String _getProviderName() {
    if (_provider != null && _provider!.businessName.trim().isNotEmpty) {
      return _provider!.businessName.trim();
    }
    if (_activeService.providerName.isNotEmpty && _activeService.providerName != 'Provider') {
      return _activeService.providerName;
    }
    return _activeService.title;
  }

  String _getCategoryName() {
    if (_provider != null && _provider!.category.trim().isNotEmpty) {
      return _provider!.category.trim();
    }
    return _activeService.subCategoryName.isNotEmpty ? _activeService.subCategoryName : _activeService.title;
  }

  String _getProviderAddress() {
    if (_provider != null) {
      final addr = _provider!.address.trim();
      final rawCity = _provider!.city.trim().isNotEmpty ? _provider!.city.trim() : 'Raipur';
      final city = formatCityName(rawCity);
      if (addr.isNotEmpty) {
        // If addr ends with or contains lowercase city, ensure it is formatted with first letter capitalized
        final parts = addr.split(',').map((p) => p.trim()).toList();
        if (parts.isNotEmpty) {
          final lastPart = parts.last;
          if (lastPart.toLowerCase() == city.toLowerCase()) {
            parts[parts.length - 1] = city;
            return parts.join(', ');
          }
        }
        return '$addr, $city';
      }
      if (city.isNotEmpty) return city;
    }
    return 'Chhattisgarh, India';
  }

  String _getProviderBio() {
    if (_provider?.bio != null && _provider!.bio!.trim().isNotEmpty) {
      return _provider!.bio!.trim();
    }
    final cat = _getCategoryName();
    return 'Experienced and certified $cat professional dedicated to providing high-quality on-demand service in ${_getProviderAddress()}. Committed to prompt response, customer satisfaction, and reliable service.';
  }

  String _getWorkingHoursDisplay() {
    if (_provider?.workingHours != null) {
      final s = _provider!.workingHours!['start']?.toString();
      final e = _provider!.workingHours!['end']?.toString();
      if (s != null && e != null && s.isNotEmpty && e.isNotEmpty) {
        return '$s - $e';
      }
    }
    return '10:00 AM - 10:00 PM';
  }

  IconData _getCategoryIcon() {
    final cat = _getCategoryName().toLowerCase();
    if (cat.contains('electric')) return Icons.bolt;
    if (cat.contains('plumb')) return Icons.plumbing;
    if (cat.contains('carpenter')) return Icons.handyman;
    if (cat.contains('clean')) return Icons.cleaning_services;
    if (cat.contains('doctor') || cat.contains('clinic') || cat.contains('health')) return Icons.medical_services_outlined;
    if (cat.contains('salon') || cat.contains('barber')) return Icons.content_cut;
    if (cat.contains('food') || cat.contains('restaurant')) return Icons.restaurant;
    return Icons.business_center_outlined;
  }

  String _getProviderImage() {
    if (_provider?.logoUrl != null && _provider!.logoUrl!.trim().isNotEmpty) {
      return _provider!.logoUrl!;
    }
    final cat = _getCategoryName().toLowerCase();
    if (cat.contains('electric')) {
      return 'https://images.unsplash.com/photo-1621905251189-08b45d6a269e?auto=format&fit=crop&w=1200&q=80';
    } else if (cat.contains('plumb')) {
      return 'https://images.unsplash.com/photo-1581578731548-c64695cc6952?auto=format&fit=crop&w=1200&q=80';
    } else if (cat.contains('carpenter')) {
      return 'https://images.unsplash.com/photo-1540555700478-4be289fbecef?auto=format&fit=crop&w=1200&q=80';
    } else if (cat.contains('clean')) {
      return 'https://images.unsplash.com/photo-1581578731548-c64695cc6952?auto=format&fit=crop&w=1200&q=80';
    } else if (cat.contains('salon') || cat.contains('barber')) {
      return 'https://images.unsplash.com/photo-1503951914875-452162b0f3f1?auto=format&fit=crop&w=1200&q=80';
    } else if (cat.contains('food') || cat.contains('restaurant')) {
      return 'https://images.unsplash.com/photo-1517248135467-4c7edcad34c4?auto=format&fit=crop&w=1200&q=80';
    } else if (cat.contains('doctor') || cat.contains('clinic') || cat.contains('health')) {
      return 'https://images.unsplash.com/photo-1519494026892-80bbd2d6fd0d?auto=format&fit=crop&w=1200&q=80';
    }
    return 'https://images.unsplash.com/photo-1581092160607-ee22621dd758?auto=format&fit=crop&w=1200&q=80';
  }

  void _showWriteReviewBottomSheet() {
    int selectedStars = 5;
    final textController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 24,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Write a Review',
                    style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold, color: const Color(0xFF1B1C1C)),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Rate your experience with ${_getProviderName()}',
                    style: GoogleFonts.poppins(fontSize: 14, color: const Color(0xFF737685)),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      return IconButton(
                        icon: Icon(
                          index < selectedStars ? Icons.star : Icons.star_border,
                          color: const Color(0xFFFFB400),
                          size: 40,
                        ),
                        onPressed: () {
                          setModalState(() {
                            selectedStars = index + 1;
                          });
                        },
                      );
                    }),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: textController,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Share your feedback (Optional)...',
                      hintStyle: GoogleFonts.poppins(color: const Color(0xFFC3C6D6)),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF0052CC)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () async {
                        final comment = textController.text.trim();
                        final finalComment = comment.isNotEmpty ? comment : 'Excellent service and great professionalism!';
                        Navigator.pop(context);

                        final provId = (_provider?.id.isNotEmpty == true)
                            ? _provider!.id
                            : (widget.selectedService?.id ?? '');

                        final currentUser = AuthService.currentUser;
                        final customerId = currentUser?.id ?? '';
                        final customerName = (currentUser?.name?.isNotEmpty == true)
                            ? currentUser!.name!
                            : (currentUser?.email?.isNotEmpty == true ? currentUser!.email!.split('@').first : 'You');

                        // Optimistic UI update
                        setState(() {
                          _reviews.insert(0, {
                            'id': 'temp-${DateTime.now().millisecondsSinceEpoch}',
                            'provider_id': provId,
                            'customer_id': customerId,
                            'customer_name': customerName,
                            'name': customerName,
                            'rating': selectedStars.toDouble(),
                            'comment': finalComment,
                            'created_at': DateTime.now().toUtc().toIso8601String(),
                            'date': 'Just now',
                          });
                          if (_provider != null) {
                            _provider = _provider!.copyWith(rating: _currentRating);
                          }
                        });

                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Review submitted successfully!',
                              style: GoogleFonts.poppins(),
                            ),
                            backgroundColor: const Color(0xFF0052CC),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );

                        // Permanent database save
                        if (provId.isNotEmpty) {
                          try {
                            await ReviewRepository().addReview(
                              providerId: provId,
                              customerId: customerId,
                              customerName: customerName,
                              rating: selectedStars.toDouble(),
                              comment: finalComment,
                            );
                            await _loadReviews();
                            await _loadProviderFromDb();
                          } catch (_) {}
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0052CC),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        'Submit Review',
                        style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverAppBar(
                backgroundColor: const Color(0xFF001F5C),
                expandedHeight: 240.0,
                pinned: true,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
                title: Text(
                  _activeService.isFoodService ? 'Food Order & Token' : 'Provider Profile',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                centerTitle: true,
                actions: [
                  IconButton(
                    icon: const Icon(Icons.refresh, color: Colors.white),
                    tooltip: 'Refresh Status',
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await _loadProviderFromDb();
                      if (mounted) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Provider status: ${(_provider?.isOpen ?? false) ? "🟢 Open" : "🔴 Closed"}',
                              style: GoogleFonts.poppins(),
                            ),
                            duration: const Duration(seconds: 1),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      ImageUploadService.buildImage(
                        _getProviderImage(),
                        fit: _getProviderImage().contains('#fit=contain')
                            ? BoxFit.contain
                            : BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          color: const Color(0xFF001F5C),
                          alignment: Alignment.center,
                          child: Icon(_getCategoryIcon(),
                              size: 64, color: Colors.white24),
                        ),
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            color: const Color(0xFF001F5C),
                            alignment: Alignment.center,
                            child: const CircularProgressIndicator(
                                color: Colors.white24),
                          );
                        },
                      ),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              const Color(0xFF001F5C).withValues(alpha: 0.8),
                              Colors.transparent,
                              const Color(0xFF001F5C).withValues(alpha: 0.4),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Provider Profile Info
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _getProviderName(),
                                  style: GoogleFonts.poppins(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF1B1C1C),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _getCategoryName(),
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0052CC),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Icon(Icons.location_on, color: Color(0xFF737685), size: 16),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        _getProviderAddress(),
                                        style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          color: const Color(0xFF737685),
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0052CC).withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFF0052CC).withValues(alpha: 0.15)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.access_time_filled, size: 14, color: Color(0xFF0052CC)),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Hours: ${_getWorkingHoursDisplay()}',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF0052CC),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              // Open / Closed Status Badge
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: (_provider?.isOpen ?? false)
                                      ? const Color(0xFFE8F5E9)
                                      : const Color(0xFFFFEBEE),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: (_provider?.isOpen ?? false)
                                        ? const Color(0xFFA5D6A7)
                                        : const Color(0xFFFFCDD2),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: (_provider?.isOpen ?? false)
                                            ? const Color(0xFF2E7D32)
                                            : const Color(0xFFC62828),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      (_provider?.isOpen ?? false) ? 'Open' : 'Closed',
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: (_provider?.isOpen ?? false)
                                            ? const Color(0xFF2E7D32)
                                            : const Color(0xFFC62828),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              // Rating Badge: Real rating (never 0.0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFF8E1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(0xFFFFECB3),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.star,
                                      color: Color(0xFFFFB400),
                                      size: 14,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _currentRating.toStringAsFixed(1),
                                      style: GoogleFonts.poppins(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF1B1C1C),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      
                      // Open / Closed Status Alert Banner
                      Container(
                        margin: const EdgeInsets.only(top: 14),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: (_provider?.isOpen ?? false)
                              ? const Color(0xFFE8F5E9)
                              : const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (_provider?.isOpen ?? false)
                                ? const Color(0xFFA5D6A7)
                                : const Color(0xFFFFCC80),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              (_provider?.isOpen ?? false)
                                  ? Icons.check_circle_outline
                                  : Icons.do_not_disturb_on_outlined,
                              color: (_provider?.isOpen ?? false)
                                  ? const Color(0xFF2E7D32)
                                  : const Color(0xFFE65100),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                (_provider?.isOpen ?? false)
                                    ? 'Provider is currently Open and accepting token bookings.'
                                    : 'Provider is currently Closed. You can schedule an advance time slot for when service resumes.',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: (_provider?.isOpen ?? false)
                                      ? const Color(0xFF1B5E20)
                                      : const Color(0xFFB7410E),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      
                      const SizedBox(height: 24),
                      Text(
                        'About Provider',
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1B1C1C),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _getProviderBio(),
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: const Color(0xFF434654),
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Select Service Section
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              _provider?.services != null && _provider!.services!.isNotEmpty
                                  ? 'Select Services'
                                  : 'Service to Book',
                              style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF1B1C1C),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (_provider?.services != null && _provider!.services!.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE3F2FD),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _provider!.services!.length > 1
                                    ? 'Multi-Select · 1 Token (₹${kCustomerTokenFee.toInt()})'
                                    : '${_provider!.services!.length} Service Available',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0052CC),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_provider?.services != null && _provider!.services!.isNotEmpty) ...[
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _provider!.services!.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (context, idx) {
                            final raw = _provider!.services![idx];
                            final Map<String, dynamic> s = raw is Map<String, dynamic>
                                ? raw
                                : (raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});
                            final isSelected = _selectedServiceIndices.contains(idx);
                            final sName = s['name']?.toString() ?? 'Service ${idx + 1}';
                            final sFee = (s['fee'] ?? s['price'] ?? 0) is num
                                ? ((s['fee'] ?? s['price']) as num).toDouble()
                                : double.tryParse((s['fee'] ?? s['price'] ?? 0).toString()) ?? 0.0;
                            final sDuration = s['duration']?.toString() ?? '30';
                            final sDesc = s['description']?.toString() ?? '';
                            final isAvail = s['is_available'] != false;

                            return GestureDetector(
                              onTap: isAvail
                                  ? () {
                                      if (isSelected && _selectedServiceIndices.length <= 1) {
                                        ScaffoldMessenger.of(context)
                                          ..hideCurrentSnackBar()
                                          ..showSnackBar(
                                            const SnackBar(
                                              content: Text('Keep at least one service selected for your token.'),
                                            ),
                                          );
                                        return;
                                      }
                                      setState(() {
                                        if (isSelected) {
                                          _selectedServiceIndices.remove(idx);
                                        } else {
                                          _selectedServiceIndices.add(idx);
                                        }
                                      });
                                    }
                                  : null,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: !isAvail
                                      ? const Color(0xFFF5F5F5)
                                      : (isSelected ? const Color(0xFFF0F5FF) : Colors.white),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: !isAvail
                                        ? const Color(0xFFE0E0E0)
                                        : (isSelected ? const Color(0xFF0052CC) : const Color(0xFFE4E2E1)),
                                    width: isSelected ? 2 : 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: isSelected ? 0.06 : 0.02),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(6),
                                          color: isSelected ? const Color(0xFF0052CC) : Colors.transparent,
                                          border: Border.all(
                                            color: isSelected ? const Color(0xFF0052CC) : const Color(0xFF737685),
                                            width: 2,
                                          ),
                                        ),
                                        child: isSelected
                                            ? const Icon(Icons.check, size: 14, color: Colors.white)
                                            : null,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  sName,
                                                  style: GoogleFonts.poppins(
                                                    fontSize: 15,
                                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                                    color: isAvail ? const Color(0xFF1B1C1C) : const Color(0xFF737685),
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                sFee == 0 ? 'Free' : '₹${sFee.toStringAsFixed(0)}',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.bold,
                                                  color: isAvail ? const Color(0xFF0052CC) : const Color(0xFF737685),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (sDesc.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              sDesc,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.poppins(
                                                fontSize: 12,
                                                color: const Color(0xFF737685),
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              const Icon(Icons.schedule, size: 14, color: Color(0xFF737685)),
                                              const SizedBox(width: 4),
                                              Text(
                                                '$sDuration mins',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 11,
                                                  color: const Color(0xFF737685),
                                                ),
                                              ),
                                              if (!isAvail) ...[
                                                const SizedBox(width: 10),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFFFEBEE),
                                                    borderRadius: BorderRadius.circular(4),
                                                  ),
                                                  child: Text(
                                                    'Currently Unavailable',
                                                    style: GoogleFonts.poppins(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w600,
                                                      color: Colors.red.shade700,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        if (_selectedServiceItems.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFA7F3D0)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.confirmation_number_outlined,
                                    size: 18, color: Color(0xFF059669)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${_selectedServiceItems.length} ${_selectedServiceItems.length == 1 ? 'service' : 'services'} • Single Token (₹${kCustomerTokenFee.toInt()} only)',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF065F46),
                                        ),
                                      ),
                                      Text(
                                        'Est. ${ServiceSelectionScreen.sumSelectedServicesDuration(_selectedServiceItems)} mins total · At visit: ₹${_serviceFee.toStringAsFixed(0)}',
                                        style: GoogleFonts.poppins(
                                          fontSize: 11,
                                          color: const Color(0xFF047857),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ] else ...[
                        // Fallback single card when provider has not added custom services yet
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE3F2FD),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(_getCategoryIcon(), color: const Color(0xFF0052CC), size: 24),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      '${_getCategoryName()} Service',
                                      style: GoogleFonts.poppins(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: const Color(0xFF1B1C1C),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'On-demand professional ${_getCategoryName()} appointment with verified expertise.',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  color: const Color(0xFF737685),
                                ),
                              ),
                              const SizedBox(height: 16),
                              const Divider(color: Color(0xFFE4E2E1), height: 1),
                              const SizedBox(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.schedule, color: Color(0xFF737685), size: 20),
                                      const SizedBox(width: 8),
                                      Text(
                                        _activeService.isFoodService ? 'Token slot reserved' : '30 mins session',
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          color: const Color(0xFF737685),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    _serviceFee == 0 ? 'Free' : '₹${_serviceFee.toStringAsFixed(0)}',
                                    style: GoogleFonts.poppins(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF0052CC),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      
                      // Special Food Section: Take away / Dining + Menu Selection
                      if (_activeService.isFoodService) ...[
                        const SizedBox(height: 24),
                        Text(
                          'Service Type',
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1B1C1C),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _orderType = 'Take away'),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  decoration: BoxDecoration(
                                    color: _orderType == 'Take away' ? const Color(0xFF0052CC) : Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: _orderType == 'Take away' ? const Color(0xFF0052CC) : const Color(0xFFC3C6D6),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.takeout_dining,
                                        color: _orderType == 'Take away' ? Colors.white : const Color(0xFF1B1C1C),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Take away',
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: _orderType == 'Take away' ? Colors.white : const Color(0xFF1B1C1C),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _orderType = 'Dining'),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  decoration: BoxDecoration(
                                    color: _orderType == 'Dining' ? const Color(0xFF0052CC) : Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: _orderType == 'Dining' ? const Color(0xFF0052CC) : const Color(0xFFC3C6D6),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.table_restaurant,
                                        color: _orderType == 'Dining' ? Colors.white : const Color(0xFF1B1C1C),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Dining',
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: _orderType == 'Dining' ? Colors.white : const Color(0xFF1B1C1C),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Select Menu Items ( Price + Quantity )',
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1B1C1C),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._menuItems.map((item) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                )
                              ],
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF1B1C1C),
                                        ),
                                      ),
                                      Text(
                                        item.description,
                                        style: GoogleFonts.poppins(
                                          fontSize: 11,
                                          color: const Color(0xFF737685),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '₹${item.price.toStringAsFixed(0)} each',
                                        style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF0052CC),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF0EDED),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      IconButton(
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(Icons.remove, size: 16, color: Color(0xFF1B1C1C)),
                                        onPressed: () {
                                          if (item.quantity > 0) {
                                            setState(() => item.quantity--);
                                          }
                                        },
                                      ),
                                      Text(
                                        '${item.quantity}',
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF1B1C1C),
                                        ),
                                      ),
                                      IconButton(
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(Icons.add, size: 16, color: Color(0xFF1B1C1C)),
                                        onPressed: () {
                                          setState(() => item.quantity++);
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],

                      const SizedBox(height: 32),
                      
                      // Select Date (Restricted to Today, Tomorrow & Day After Tomorrow)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Select Date',
                              style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF1B1C1C),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE3F2FD),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Next 3 days only',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0052CC),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      Row(
                        children: List.generate(_dates.length, (index) {
                          final date = _dates[index];
                          final isSelected = index == _selectedDateIndex;

                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: index < _dates.length - 1 ? 10 : 0,
                              ),
                              child: GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _selectedDateIndex = index;
                                  });
                                },
                                child: Container(
                                  height: 82,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(0xFF0052CC)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color(0xFF0052CC)
                                          : const Color(0xFFC3C6D6),
                                    ),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                              color: const Color(0xFF0052CC)
                                                  .withValues(alpha: 0.3),
                                              blurRadius: 8,
                                              offset: const Offset(0, 4),
                                            )
                                          ]
                                        : [
                                            BoxShadow(
                                              color: Colors.black
                                                  .withValues(alpha: 0.04),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            )
                                          ],
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        date['label']!,
                                        style: GoogleFonts.poppins(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: isSelected
                                              ? Colors.white
                                              : const Color(0xFF1B1C1C),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${date['shortDate']} · ${date['day']}',
                                        style: GoogleFonts.poppins(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: isSelected
                                              ? Colors.white
                                                  .withValues(alpha: 0.85)
                                              : const Color(0xFF737685),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                      
                      const SizedBox(height: 32),
                      
                      // Available Time Slots
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Available Time Slots (${_times.length})',
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF1B1C1C),
                            ),
                          ),
                          Text(
                            'IST',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF737685),
                            ),
                          ),
                        ],
                      ),
                      if (!(_provider?.isOpen ?? false)) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF3E0),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFFFCC80)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline, size: 16, color: Color(0xFFE65100)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Provider is currently closed. Booking any slot below will reserve an advance appointment.',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: const Color(0xFFB7410E),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          childAspectRatio: 2.5,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: _times.length,
                        itemBuilder: (context, index) {
                          final time = _times[index];
                          final isAvailable = time['available'] as bool;
                          final isSelected = index == _selectedTimeIndex;
                          
                          return GestureDetector(
                            onTap: isAvailable
                                ? () {
                                    setState(() {
                                      _selectedTimeIndex = index;
                                    });
                                  }
                                : null,
                            child: Container(
                              decoration: BoxDecoration(
                                color: isSelected ? const Color(0xFFE3F2FD) : Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSelected ? const Color(0xFF0052CC) : const Color(0xFFC3C6D6),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                time['time'] as String,
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                                  color: isAvailable
                                      ? (isSelected ? const Color(0xFF0052CC) : const Color(0xFF1B1C1C))
                                      : const Color(0xFFC3C6D6),
                                ),
                              ),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 40),

                      // Ratings & Reviews Section
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Ratings & Reviews',
                              style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF1B1C1C),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton(
                            onPressed: _showWriteReviewBottomSheet,
                            child: Text(
                              'Write a Review',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF0052CC),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (_reviews.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE4E2E1)),
                          ),
                          child: Center(
                            child: Column(
                              children: [
                                const Icon(Icons.star_outline_rounded, size: 36, color: Color(0xFFC3C6D6)),
                                const SizedBox(height: 8),
                                Text(
                                  'No reviews yet',
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF1B1C1C),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Be the first to share your experience with ${_getProviderName()}!',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: const Color(0xFF737685),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ..._reviews.map((r) {
                          final rawRating = r['rating'];
                          final stars = (rawRating is num) ? rawRating.round() : 5;
                          final reviewer = (r['customer_name'] as String?) ??
                              (r['name'] as String?) ??
                              'Verified Client';
                          final comment = (r['comment'] as String?) ?? '';
                          final createdAt = r['created_at'] != null
                              ? DateTime.tryParse(r['created_at'].toString())
                              : null;
                          final dateStr = (r['date'] as String?) ??
                              (createdAt != null
                                  ? '${createdAt.day}/${createdAt.month}/${createdAt.year}'
                                  : 'Just now');

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE4E2E1)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 16,
                                          backgroundColor: const Color(0xFFE3F2FD),
                                          child: Text(
                                            reviewer.isNotEmpty ? reviewer[0].toUpperCase() : 'U',
                                            style: const TextStyle(color: Color(0xFF0052CC), fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              reviewer,
                                              style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: const Color(0xFF1B1C1C)),
                                            ),
                                            Text(
                                              dateStr,
                                              style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF9E9E9E)),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: List.generate(
                                        5,
                                        (index) => Icon(
                                          Icons.star,
                                          size: 14,
                                          color: index < stars ? const Color(0xFFFFB400) : const Color(0xFFE4E2E1),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  comment,
                                  style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF737685)),
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ],
          ),
          
          // Bottom Action Button
          Positioned(
            bottom: 24,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0052CC).withValues(alpha: 0.4),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: () {
                    final selectedDate = _dates.isNotEmpty && _selectedDateIndex < _dates.length
                        ? (_dates[_selectedDateIndex]['full'] ??
                            '${_dates[_selectedDateIndex]['day']} ${_dates[_selectedDateIndex]['date']}')
                        : 'Today';
                    final selectedTime = _times.isNotEmpty && _selectedTimeIndex < _times.length
                        ? _times[_selectedTimeIndex]['time'] as String
                        : '10:00 AM';
                    final selectedQueueDate =
                        DateTime.now().add(Duration(days: _selectedDateIndex));

                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => BookingConfirmationScreen(
                          serviceFee: _serviceFee,
                          serviceName: _selectedServiceName,
                          selectedServices: _selectedServiceItems,
                          providerId: _provider?.id ?? _activeService.id,
                          providerName: _getProviderName(),
                          category: _getCategoryName(),
                          bookingDate: selectedDate,
                          queueDate: selectedQueueDate,
                          bookingTime: selectedTime,
                          isProviderOpen: _provider?.isOpen ?? false,
                        ),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 32),
                    backgroundColor: const Color(0xFF0052CC),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    elevation: 0,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          _activeService.isFoodService
                              ? 'Confirm $_orderType Token (₹${_calculatedTotal.toStringAsFixed(0)})'
                              : (_selectedServiceItems.length > 1
                                  ? 'Book ${_selectedServiceItems.length} Services (1 Token)'
                                  : ((_provider?.isOpen ?? false)
                                      ? 'Confirm Time Slot'
                                      : 'Schedule Advance Slot')),
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        (_provider?.isOpen ?? false)
                            ? Icons.arrow_forward_rounded
                            : Icons.calendar_month_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          if (index == 0) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const HomeScreen()),
            );
          } else if (index == 1) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const SearchScreen()),
            );
          } else if (index == 2) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const BookingHistoryScreen()),
            );
          } else if (index == 3) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const CustomerProfileScreen()),
            );
          } else {
            setState(() {
              _selectedIndex = index;
            });
          }
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: const Color(0xFF003D9B),
        unselectedItemColor: const Color(0xFF737685),
        selectedLabelStyle: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w500),
        unselectedLabelStyle: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w400),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.search_outlined),
            activeIcon: Icon(Icons.search),
            label: 'Search',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.confirmation_number_outlined),
            activeIcon: Icon(Icons.confirmation_number),
            label: 'Bookings',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
