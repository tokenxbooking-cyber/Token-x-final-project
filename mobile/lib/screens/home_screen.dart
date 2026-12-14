import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'search_screen.dart';
import 'booking_history_screen.dart';
import 'browse_categories_screen.dart';
import 'customer_profile_screen.dart';
import 'notifications_screen.dart';
import 'provider_map_screen.dart';
import 'live_queue_tracking_screen.dart';
import '../services/insforge_repository.dart';
import '../services/auth_service.dart';
import '../globals.dart';
import '../services/permissions_service.dart';
import '../services/app_update_service.dart';
import '../services/location_service.dart';
import '../widgets/coming_soon_dialog.dart';
import '../widgets/consumer_safe_fallback.dart';
import '../widgets/location_guard_dialog.dart';
import '../services/address_suggestions_service.dart';
import '../widgets/address_picker_sheet.dart';
import '../services/map_config.dart';
import '../services/local_storage_helper.dart';
import '../services/notification_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  Map<String, dynamic>? _upcomingBooking;
  bool _loadingBooking = true;

  @override
  void initState() {
    super.initState();
    _persistActiveSession();
    _fetchUpcomingBooking();
    restoreCachedSearchLocation().then((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initLocationAndPermissions();
      if (mounted) {
        AppUpdateService.instance.checkForUpdatesSafely(context);
      }
    });
  }

  Future<void> _persistActiveSession() async {
    try {
      await LocalStorageHelper.setString('is_logged_in', 'true');
      await LocalStorageHelper.setString('last_active_role', 'Customer');
      if (userFullName.isNotEmpty) {
        await LocalStorageHelper.setString('user_full_name', userFullName);
      }
      if (userEmail.isNotEmpty) {
        await LocalStorageHelper.setString('user_email', userEmail);
      }
      if (userPhone.isNotEmpty) {
        await LocalStorageHelper.setString('user_phone', userPhone);
      }
      if (userCity.isNotEmpty) {
        await LocalStorageHelper.setString('user_city', userCity);
      }
      final uid = AuthService.currentUser?.id ?? AuthService.currentFirebaseUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        await LocalStorageHelper.setString('user_id', uid);
      }
    } catch (_) {}
  }

  Future<void> _initLocationAndPermissions() async {
    await AppPermissionsService.instance.requestStartupPermissionsIfNeeded();
    if (!mounted) return;
    final state = await LocationGuard.ensureLocationReady(
      context,
      reason:
          'Turn on device location so TokenX can automatically detect your area and show nearby verified services.',
    );
    if (state == LocationPermissionState.granted) {
      await AddressSuggestionsService.instance.resolveAndSyncCurrentGps();
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _fetchUpcomingBooking() async {
    try {
      final repo = BookingRepository();
      String? currentUid = AuthService.currentUser?.id ??
          AuthService.currentFirebaseUser?.uid;
      if (currentUid == null || currentUid.isEmpty) {
        currentUid = await LocalStorageHelper.getString('user_id');
      }
      if ((currentUid == null || currentUid.isEmpty) &&
          kDebugMode &&
          kDevelopmentAuthBypass) {
        currentUid = kDevCustomerId;
      }
      if (currentUid == null || currentUid.isEmpty) {
        if (mounted) setState(() => _loadingBooking = false);
        return;
      }
      final bookings = await repo.getCustomerBookings(currentUid);
      unawaited(
        NotificationService().syncIncomingNotifications(
          currentUid,
          isProvider: false,
        ),
      );
      // Find the first active (confirmed, serving, upcoming, in_progress) booking that is NOT expired
      final active = bookings.where((b) {
        if (isBookingExpired(b)) return false;
        final s = (b['status'] as String? ?? '').toLowerCase();
        return s == 'confirmed' || s == 'serving' || s == 'upcoming' || s == 'in_progress';
      }).toList();
      
      if (mounted) {
        setState(() {
          _upcomingBooking = active.isNotEmpty ? active.first : null;
          _loadingBooking = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingBooking = false);
    }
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
        title: Image.asset(
          'assets/images/logo.png',
          height: 28,
        ),
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_none, color: Colors.white),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const NotificationsScreen()),
                  );
                },
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFFBA1A1A),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BackupStatusBanner(
                  onRefresh: () {
                    if (mounted) _fetchUpcomingBooking();
                  },
                ),
                // Greeting + Active Service Location Pill
            Text(
              'Hello, ${userName.isNotEmpty ? userName : 'there'} 👋',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF737685),
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () async {
                final picked = await showAddressPickerSheet(
                  context,
                  title: 'Search Providers Near Address',
                );
                if (picked != null && mounted) {
                  setState(() {});
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF0052CC).withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isCustomSearchAddress
                          ? Icons.edit_location_alt_outlined
                          : Icons.my_location,
                      size: 16,
                      color: const Color(0xFF0052CC),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        activeSearchShortLabel,
                        style: GoogleFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1B1C1C),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down,
                      size: 18,
                      color: Color(0xFF0052CC),
                    ),
                  ],
                ),
              ),
            ),
            if (!isLocationInsideChhattisgarh(
              lat: activeSearchLat,
              lng: activeSearchLng,
              address: activeSearchAddress,
            ))
              _buildOutsideChhattisgarhBanner(),
            const SizedBox(height: 10),
            Text(
              'What service do you\nneed?',
              style: GoogleFonts.poppins(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1B1C1C),
                height: 1.2,
              ),
            ),
            const SizedBox(height: 24),

            // Search Bar (Expanded to prevent overflow)
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SearchScreen()),
                );
              },
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    const Icon(Icons.search, color: Color(0xFF737685)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Search doctor, plumber, salon, cafe...',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: const Color(0xFF737685),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Upcoming Token Section
            Text(
              'Upcoming Token',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 12),
            _buildTokenCard(),
            const SizedBox(height: 32),

            // Popular Services Section
            Text(
              'Popular Services',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 16),

            // Services Grid
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 0.9,
              children: [
                _buildServiceCard(
                  'Hospitals',
                  Icons.local_hospital_outlined,
                  const Color(0xFFE3F2FD),
                  const Color(0xFF0052CC),
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const ProviderMapScreen(initialFilter: 'Hospital'))),
                ),
                _buildServiceCard(
                  'Clinics',
                  Icons.medical_services_outlined,
                  const Color(0xFFE3F2FD),
                  const Color(0xFF0052CC),
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const ProviderMapScreen(initialFilter: 'Clinic'))),
                ),
                _buildServiceCard(
                  'Govt. Offices',
                  Icons.account_balance_outlined,
                  const Color(0xFFF9FAFB),
                  const Color(0xFF9CA3AF),
                  isComingSoon: true,
                  onTap: () => showComingSoonDialog(context, categoryName: 'Govt. Offices'),
                ),
                _buildServiceCard(
                  'Banks',
                  Icons.account_balance_wallet_outlined,
                  const Color(0xFFF9FAFB),
                  const Color(0xFF9CA3AF),
                  isComingSoon: true,
                  onTap: () => showComingSoonDialog(context, categoryName: 'Banks'),
                ),
                _buildServiceCard(
                  'Salons',
                  Icons.content_cut_outlined,
                  const Color(0xFFFCE7F3),
                  const Color(0xFFDB2777),
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const ProviderMapScreen(initialFilter: 'Salon'))),
                ),
                _buildServiceCard(
                  'More',
                  Icons.more_horiz,
                  const Color(0xFFF0EDED),
                  const Color(0xFF434654),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const BrowseCategoriesScreen()),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          if (index == 1) {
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

  Widget _buildOutsideChhattisgarhBanner() {
    final cityName = extractCityName(
      activeSearchShortLabel.isNotEmpty ? activeSearchShortLabel : activeSearchAddress,
    );
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFED7AA)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEA580C).withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFEA580C).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.location_off_outlined, color: Color(0xFFEA580C), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Operating Only in Chhattisgarh',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: const Color(0xFF9A3412),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'We have only expanded across Chhattisgarh and are not operating at your location ($cityName) yet, but soon we will come to your location! 🚀',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    color: const Color(0xFFC2410C),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () async {
                    final picked = await showAddressPickerSheet(
                      context,
                      title: 'Choose Chhattisgarh City',
                    );
                    if (picked != null && mounted) setState(() {});
                  },
                  child: Text(
                    'Explore Chhattisgarh Providers →',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF9A3412),
                      decoration: TextDecoration.underline,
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

  Widget _buildTokenCard() {
    if (_loadingBooking) {
      return Container(
        height: 110,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: const Color(0xFF0052CC).withValues(alpha: 0.08),
        ),
        child: const Center(child: CircularProgressIndicator(color: Color(0xFF0052CC))),
      );
    }

    // ── Real active booking ──
    if (_upcomingBooking != null) {
      final b = _upcomingBooking!;
      final provider = b['providers'] as Map<String, dynamic>?;
      final String providerName = provider?['business_name'] ?? b['provider_name'] ?? 'Service Provider';
      final String category = provider?['category'] ?? b['service'] ?? 'Service';
      final String tokenDisplay = b['token_display'] ?? (b['token_number'] != null ? 'TK-${(b['token_number'] as int).toString().padLeft(3, '0')}' : 'Active');
      final String dateStr = b['queue_date'] ?? _formatDate(b['date'] ?? b['created_at']);
      final String timeStr = b['scheduled_time'] ?? _formatTime(b['date'] ?? b['created_at']);
      final String serviceName = b['service'] ?? 'General Service';
      final String providerId = b['provider_id']?.toString() ?? provider?['id']?.toString() ?? '';
      final int tokenNumber = (b['token_number'] as num?)?.toInt() ?? 1;
      final String bookingId = b['id']?.toString() ?? '';

      return GestureDetector(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => LiveQueueTrackingScreen(
                bookingId: bookingId,
                tokenNumber: tokenNumber,
                tokenDisplay: tokenDisplay,
                providerId: providerId,
                providerName: providerName,
                serviceName: serviceName,
              ),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [Color(0xFF003D9B), Color(0xFF001F5C)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF003D9B).withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                providerName,
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                category,
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.9),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Token: $tokenDisplay',
                          style: GoogleFonts.poppins(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.confirmation_number_outlined, color: Colors.white, size: 22),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.medical_services_outlined, color: Colors.white70, size: 15),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      serviceName,
                      style: GoogleFonts.poppins(fontSize: 12, color: Colors.white.withValues(alpha: 0.9)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.calendar_today, color: Colors.white70, size: 14),
                        const SizedBox(width: 4),
                        Text(dateStr, style: GoogleFonts.poppins(fontSize: 11, color: Colors.white)),
                        if (timeStr.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          const Icon(Icons.schedule, color: Colors.white70, size: 14),
                          const SizedBox(width: 4),
                          Text(timeStr, style: GoogleFonts.poppins(fontSize: 11, color: Colors.white)),
                        ],
                      ],
                    ),
                    Row(
                      children: [
                        Text(
                          'Track Live',
                          style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF4ADE80)),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_forward_ios, color: Color(0xFF4ADE80), size: 10),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ── No booking — Show engaging CTA ──
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BrowseCategoriesScreen()),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            colors: [Color(0xFF001F5C), Color(0xFF0052CC)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0052CC).withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Left: text content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Skip the Queue',
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No waiting in line!',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Book your token now & arrive\njust in time.',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.85),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Book Now',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF6366F1),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_forward, size: 14, color: Color(0xFF6366F1)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Right: illustration icon
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/token_illustration.png',
                  width: 90,
                  height: 90,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 6),
                Text(
                  'Your token\nawaits!',
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    color: Colors.white.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(dynamic rawDate) {
    if (rawDate == null) return 'Today';
    try {
      final dt = DateTime.parse(rawDate.toString()).toLocal();
      final now = DateTime.now();
      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        return 'Today';
      }
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return 'Today';
    }
  }

  String _formatTime(dynamic rawDate) {
    if (rawDate == null) return '10:30 AM';
    try {
      final dt = DateTime.parse(rawDate.toString()).toLocal();
      final hour = dt.hour;
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = hour >= 12 ? 'PM' : 'AM';
      final displayHour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
      return '$displayHour:$minute $period';
    } catch (_) {
      return '10:30 AM';
    }
  }

  Widget _buildServiceCard(
    String title,
    IconData icon,
    Color bgColor,
    Color iconColor, {
    VoidCallback? onTap,
    bool isComingSoon = false,
  }) {
    return GestureDetector(
      onTap: onTap ??
          () {
            if (isComingSoon) {
              showComingSoonDialog(context, categoryName: title);
            } else {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const BrowseCategoriesScreen()),
              );
            }
          },
      child: Container(
        decoration: BoxDecoration(
          color: isComingSoon ? const Color(0xFFF9FAFB) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: isComingSoon ? Border.all(color: const Color(0xFFE5E7EB)) : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isComingSoon ? const Color(0xFFF3F4F6) : bgColor,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      color: isComingSoon ? const Color(0xFF9CA3AF) : iconColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      title,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isComingSoon ? const Color(0xFF9CA3AF) : const Color(0xFF1B1C1C),
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            if (isComingSoon)
              Positioned(
                top: 8,
                right: 8,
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
                      fontSize: 8,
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
  }
}
