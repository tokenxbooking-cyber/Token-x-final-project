import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/insforge_repository.dart';
import '../services/auth_service.dart';
import '../services/local_storage_helper.dart';
import '../widgets/consumer_safe_fallback.dart';
import '../globals.dart';

import 'home_screen.dart';
import 'search_screen.dart';
import 'customer_profile_screen.dart';
import 'notifications_screen.dart';
import 'booking_detail_screen.dart';
import 'live_queue_tracking_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';

class BookingHistoryScreen extends StatefulWidget {
  const BookingHistoryScreen({super.key});

  @override
  State<BookingHistoryScreen> createState() => _BookingHistoryScreenState();
}

class _BookingHistoryScreenState extends State<BookingHistoryScreen> {
  int _selectedIndex = 2; // Bookings tab active
  int _selectedTab = 0; // 0: Upcoming, 1: Completed, 2: Postponed, 3: Expired

  Future<List<dynamic>>? _bookingsFuture;

  @override
  void initState() {
    super.initState();
    _fetchBookings();
  }

  void _fetchBookings() {
    _bookingsFuture = _loadBookingsSafe();
  }

  Future<List<dynamic>> _loadBookingsSafe() async {
    String? userId = AuthService.currentUser?.id ??
        FirebaseAuth.instance.currentUser?.uid;
    if (userId == null || userId.isEmpty) {
      userId = await LocalStorageHelper.getString('user_id');
    }
    if ((userId == null || userId.isEmpty) &&
        kDebugMode &&
        kDevelopmentAuthBypass) {
      userId = kDevCustomerId;
    }
    if (userId == null || userId.isEmpty) {
      return [];
    }
    return BookingRepository().getCustomerBookings(userId);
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
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header & Policy Explanation
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your Bookings',
                    style: GoogleFonts.poppins(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF003D9B),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'No cancellations permitted. Appointments auto-postpone for 30 days. Unused tokens expire after 30 days.',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: const Color(0xFF737685),
                    ),
                  ),
                ],
              ),
            ),

            // Segmented Tabs
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE4E2E1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    _buildTab(0, 'Upcoming'),
                    _buildTab(1, 'Completed'),
                    _buildTab(2, 'Postponed'),
                    _buildTab(3, 'Expired'),
                  ],
                ),
              ),
            ),

            BackupStatusBanner(
              onRefresh: () {
                if (mounted) setState(_fetchBookings);
              },
            ),

            // Booking List
            Expanded(
              child: (kDebugMode && kDevelopmentAuthBypass)
                  ? _buildMockContent()
                  : FutureBuilder<List<dynamic>>(
                      future: _bookingsFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }

                        if (snapshot.hasError) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.calendar_today_outlined,
                                      size: 48, color: Colors.grey.shade400),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No bookings found',
                                    style: GoogleFonts.poppins(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF1B1C1C),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Bookings will appear here once you take a token.',
                                    style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      color: const Color(0xFF737685),
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton.icon(
                                    onPressed: () => setState(_fetchBookings),
                                    icon: const Icon(Icons.refresh, size: 16),
                                    label: const Text('Refresh'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF001F5C),
                                      foregroundColor: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        final allBookings = snapshot.data ?? [];

                        // Filter based on selected tab
                        final statusMap = {
                          0: 'upcoming',
                          1: 'completed',
                          2: 'postponed',
                          3: 'expired'
                        };
                        final selectedStatus = statusMap[_selectedTab];

                        final filteredBookings = allBookings
                            .where((b) {
                              final mapB = b is Map<String, dynamic> ? b : Map<String, dynamic>.from(b as Map);
                              final bool expired = isBookingExpired(mapB);
                              final s = (mapB['status'] as String? ?? 'upcoming').toLowerCase();

                              if (selectedStatus == 'upcoming') {
                                if (expired || s == 'expired' || s == 'completed' || s == 'cancelled' || s == 'postponed') {
                                  return false;
                                }
                                return s == 'upcoming' || s == 'confirmed' || s == 'serving' || s == 'in_progress' || s == 'scheduled';
                              } else if (selectedStatus == 'expired') {
                                return expired || s == 'expired';
                              } else if (selectedStatus == 'completed') {
                                return s == 'completed';
                              } else if (selectedStatus == 'postponed') {
                                return s == 'postponed' && !expired;
                              }
                              return s == selectedStatus;
                            })
                            .toList();

                        if (filteredBookings.isEmpty) {
                          return ListView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                            children: [
                              _buildEmptyState(),
                            ],
                          );
                        }

                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                          itemCount: filteredBookings.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 16),
                          itemBuilder: (context, index) {
                            final booking = filteredBookings[index];
                            return _buildDynamicCard(booking);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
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

  Widget _buildTab(int index, String title) {
    final isSelected = _selectedTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedTab = index;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? const Color(0xFF003D9B) : const Color(0xFF434654),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: Color(0xFFF5F3F3), // surface-container-low
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.event_busy,
                size: 64,
                color: Color(0xFF737685), // outline
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No Bookings Found',
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'You don\'t have any ${['upcoming', 'completed', 'postponed', 'expired'][_selectedTab]} bookings at the moment.',
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: const Color(0xFF434654),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            if (_selectedTab == 0)
              ElevatedButton(
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (context) => const SearchScreen()),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF003D9B),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
                child: Text(
                  'Book an Appointment',
                  style: GoogleFonts.poppins(fontSize: 14, color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMockContent() {
    List<Widget> children = [];
    if (_selectedTab == 0) {
      children = [
        _buildUpcomingCard1(),
        const SizedBox(height: 16),
        _buildUpcomingCard2(),
      ];
    } else if (_selectedTab == 1) {
      children = [
        _buildCompletedCard(),
      ];
    } else if (_selectedTab == 2) {
      children = [
        _buildPostponedCard(),
      ];
    } else if (_selectedTab == 3) {
      children = [
        _buildExpiredCard(),
      ];
    }

    if (children.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [_buildEmptyState()],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: children,
    );
  }

  Widget _buildUpcomingCard1() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E2E1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Dr. Rajesh Verma',
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1B1C1C),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Doctor OPD Booking',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFF0052CC),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F2FD),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Upcoming',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0052CC),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_today, size: 14, color: Color(0xFF737685)),
                const SizedBox(width: 6),
                Text('Today, 10:30 AM', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF1B1C1C))),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const BookingDetailScreen(initialStatus: 'scheduled'),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF003D9B),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text(
                    'Postpone / Details',
                    style: GoogleFonts.poppins(fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUpcomingCard2() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E2E1)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Elena Rodriguez Studio',
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1B1C1C),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Salon At Home',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFFDB2777),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCE7F3),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Upcoming',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFFDB2777),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_today, size: 14, color: Color(0xFF737685)),
                const SizedBox(width: 6),
                Text('Tomorrow, 02:00 PM', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF1B1C1C))),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const BookingDetailScreen(initialStatus: 'scheduled'),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF003D9B),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text(
                    'Postpone / Details',
                    style: GoogleFonts.poppins(fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompletedCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E2E1)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Marcus Chen Electricals',
                      style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text('Electrician Repair', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Completed',
                  style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF059669)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPostponedCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF59E0B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'City Medical Centre',
                      style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text('General Consultation', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Auto-Postponed',
                  style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFF92400E)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.update, size: 16, color: Color(0xFFD97706)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Auto-postponed for 30 days with same provider. Must be used before expiry.',
                    style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF92400E)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const BookingDetailScreen(initialStatus: 'postponed'),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF003D9B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                'View & Manage Token',
                style: GoogleFonts.poppins(fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpiredCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBA1A1A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Master Chef Ramesh',
                      style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text('Cook (men / women)', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF737685))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFDAD6),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Expired',
                  style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.bold, color: const Color(0xFF93000A)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFDAD6).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.event_busy, size: 16, color: Color(0xFFBA1A1A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Not redeemed within 30 days of auto-postponement. Token expired.',
                    style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF93000A)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const BookingDetailScreen(initialStatus: 'expired'),
                  ),
                );
              },
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFBA1A1A)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                'View Expired Details',
                style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFFBA1A1A), fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDynamicCard(dynamic bookingData) {
    final booking = Map<String, dynamic>.from(bookingData as Map);
    final isExpired = isBookingExpired(booking);
    if (isExpired) {
      booking['status'] = 'expired';
    }
    final provider = booking['providers'] as Map<String, dynamic>?;
    final businessName = provider?['business_name'] ?? booking['provider_name'] ?? 'Service Provider';
    final category = provider?['category'] ?? booking['service'] ?? 'Service';
    final tokenDisplay = booking['token_display'] ??
        (booking['token_number'] != null ? 'TK-${(booking['token_number'] as int).toString().padLeft(3, '0')}' : 'MS-001');
    final service = booking['service'] ?? 'General Service';
    final queueDate = booking['queue_date'] ??
        (booking['created_at'] != null ? booking['created_at'].toString().split('T')[0] : (booking['date'] ?? ''));
    final status = (booking['status'] as String? ?? 'upcoming').toLowerCase();
    final isActive = !isExpired && (status == 'upcoming' || status == 'confirmed' || status == 'serving' || status == 'in_progress');

    // Status text and color logic
    Color statusBgColor;
    Color statusTextColor;
    String statusText;
    IconData statusIcon;

    switch (status) {
      case 'completed':
        statusBgColor = const Color(0xFFD1FAE5);
        statusTextColor = const Color(0xFF059669);
        statusText = 'Completed';
        statusIcon = Icons.circle;
        break;
      case 'postponed':
        statusBgColor = const Color(0xFFFEF3C7);
        statusTextColor = const Color(0xFF92400E);
        statusText = 'Auto-Postponed';
        statusIcon = Icons.update;
        break;
      case 'expired':
        statusBgColor = const Color(0xFFFFDAD6);
        statusTextColor = const Color(0xFF93000A);
        statusText = 'Expired';
        statusIcon = Icons.event_busy;
        break;
      case 'in_progress':
      case 'serving':
        statusBgColor = const Color(0xFFDCFCE7);
        statusTextColor = const Color(0xFF166534);
        statusText = 'Serving Now';
        statusIcon = Icons.play_circle_fill;
        break;
      case 'upcoming':
      case 'confirmed':
      default:
        statusBgColor = const Color(0xFFE8F5E9);
        statusTextColor = const Color(0xFF2E7D32);
        statusText = 'Confirmed';
        statusIcon = Icons.calendar_today;
        break;
    }

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => BookingDetailScreen(
              booking: booking,
              initialStatus: status,
            ),
          ),
        ).then((_) {
          if (mounted) setState(_fetchBookings);
        });
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: status == 'expired'
                ? const Color(0xFFBA1A1A)
                : status == 'postponed'
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFFE4E2E1),
          ),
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
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        businessName,
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1B1C1C),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        category,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF737685),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusBgColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    statusText,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: statusTextColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (status == 'postponed' || status == 'expired') ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: statusBgColor.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(statusIcon, size: 16, color: statusTextColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        status == 'postponed'
                            ? 'Auto-postponed for 30 days with same provider.'
                            : 'Not redeemed within 30 days. Token expired.',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: statusTextColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF003D9B),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          tokenDisplay,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        service,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF434654),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  if (queueDate.isNotEmpty)
                    Row(
                      children: [
                        const Icon(Icons.calendar_today, size: 13, color: Color(0xFF737685)),
                        const SizedBox(width: 4),
                        Text(
                          queueDate,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: const Color(0xFF737685),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (isActive) ...[
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => LiveQueueTrackingScreen(
                              bookingId: booking['id']?.toString() ?? '',
                              tokenNumber: (booking['token_number'] as num?)?.toInt() ?? 1,
                              tokenDisplay: tokenDisplay,
                              providerId: booking['provider_id']?.toString() ?? '',
                              providerName: businessName,
                              serviceName: service,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.radar, size: 16, color: Colors.white),
                      label: Text(
                        'Track Live',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0052CC),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => BookingDetailScreen(
                            booking: booking,
                            initialStatus: status,
                          ),
                        ),
                      ).then((_) {
                        if (mounted) setState(_fetchBookings);
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: status == 'expired'
                            ? const Color(0xFFBA1A1A)
                            : const Color(0xFF003D9B),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      status == 'expired' ? 'View Details' : 'Manage Booking',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: status == 'expired'
                            ? const Color(0xFFBA1A1A)
                            : const Color(0xFF003D9B),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
