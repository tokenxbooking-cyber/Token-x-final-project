import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../data/individual_provider_data.dart';
import '../models/enums.dart';
import 'provider_dashboard_screen.dart';
import 'earnings_screen.dart';
import 'individual_current_job_screen.dart';
import 'individual_queue_management_screen.dart';

class ProviderBookingsScreen extends StatefulWidget {
  final ProviderWorkType initialWorkType;

  const ProviderBookingsScreen({
    super.key,
    this.initialWorkType = ProviderWorkType.queue,
  });

  @override
  State<ProviderBookingsScreen> createState() => _ProviderBookingsScreenState();
}

class _ProviderBookingsScreenState extends State<ProviderBookingsScreen> {
  final int _selectedIndex = 2; // Bookings tab
  int _selectedTabIndex = 0;
  late ProviderWorkType _workType;

  @override
  void initState() {
    super.initState();
    _workType = widget.initialWorkType;
  }

  @override
  Widget build(BuildContext context) {
    final isQueue = _workType == ProviderWorkType.queue;
    final queueTabs = ['Upcoming Tokens', 'Current Queue', 'Completed', 'Cancelled'];
    final taskTabs = ['Upcoming Jobs', 'Current Job', 'Completed Jobs', 'Cancelled Jobs', 'History'];
    final tabs = isQueue ? queueTabs : taskTabs;

    final bookings = isQueue
        ? MockIndividualProviderData.queueBookings
        : MockIndividualProviderData.taskBookings;

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        title: Image.asset(
          'assets/images/logo.png',
          height: 28,
        ),
        actions: [
          PopupMenuButton<ProviderWorkType>(
            icon: const Icon(Icons.tune, color: Colors.white),
            tooltip: 'Filter Provider Type',
            onSelected: (type) {
              setState(() {
                _workType = type;
                _selectedTabIndex = 0;
              });
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: ProviderWorkType.queue,
                child: Text('Queue Provider Bookings'),
              ),
              const PopupMenuItem(
                value: ProviderWorkType.task,
                child: Text('Task Provider Bookings'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bookings & Appointments',
                      style: GoogleFonts.poppins(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1B1C1C),
                      ),
                    ),
                    Text(
                      isQueue ? 'Digital Token Queue' : 'On-Demand Service Jobs',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: const Color(0xFF434654),
                      ),
                    ),
                  ],
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isQueue ? 'Queue' : 'Task',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0052CC),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Scrollable Tabs Header
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: List.generate(tabs.length, (idx) {
                final isSelected = _selectedTabIndex == idx;
                return GestureDetector(
                  onTap: () => setState(() => _selectedTabIndex = idx),
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF0052CC)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF0052CC)
                            : const Color(0xFFE4E2E1),
                      ),
                    ),
                    child: Text(
                      tabs[idx],
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected
                            ? Colors.white
                            : const Color(0xFF434654),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),

          const SizedBox(height: 8),

          // Bookings Content Area
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: bookings.length,
              itemBuilder: (context, index) {
                final b = bookings[index];
                return _buildBookingCard(b, isQueue).animate().fadeIn(
                      duration: 300.ms,
                      delay: Duration(milliseconds: index * 50),
                    );
              },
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
              MaterialPageRoute(
                  builder: (context) => const ProviderDashboardScreen()),
            );
          } else if (index == 1) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const EarningsScreen()),
            );
          } else if (index == 2) {
            return;
          } else if (index == 3) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                  builder: (context) => const ProviderDashboardScreen(initialTab: 4)),
            );
          }
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: const Color(0xFF003D9B),
        unselectedItemColor: const Color(0xFF737685),
        selectedLabelStyle:
            GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
        unselectedLabelStyle:
            GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w400),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.account_balance_wallet_outlined),
            activeIcon: Icon(Icons.account_balance_wallet),
            label: 'Earnings',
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

  Widget _buildBookingCard(IndividualBookingModel b, bool isQueue) {
    Color statusColor;
    String statusText;

    switch (b.status) {
      case JobStatus.inProgress:
        statusColor = const Color(0xFF0052CC);
        statusText = isQueue ? 'SERVING NOW' : 'IN PROGRESS';
        break;
      case JobStatus.accepted:
        statusColor = const Color(0xFF059669);
        statusText = isQueue ? 'WAITING IN QUEUE' : 'ACCEPTED';
        break;
      case JobStatus.pending:
        statusColor = const Color(0xFFD97706);
        statusText = 'PENDING';
        break;
      case JobStatus.completed:
        statusColor = const Color(0xFF737685);
        statusText = 'COMPLETED';
        break;
      case JobStatus.cancelled:
        statusColor = const Color(0xFFBA1A1A);
        statusText = 'CANCELLED';
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E2E1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: const Color(0xFF0052CC).withValues(alpha: 0.1),
                    backgroundImage: b.customerAvatarUrl.isNotEmpty
                        ? NetworkImage(b.customerAvatarUrl)
                        : null,
                    child: b.customerAvatarUrl.isEmpty
                        ? Text(
                            b.customerName.isNotEmpty ? b.customerName[0] : 'U',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0052CC),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.customerName,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1B1C1C),
                        ),
                      ),
                      Text(
                        b.serviceName,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF434654),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusText,
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
          const Divider(color: Color(0xFFE4E2E1), height: 1),
          const SizedBox(height: 12),

          // Details Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.schedule, size: 16, color: Color(0xFF737685)),
                  const SizedBox(width: 6),
                  Text(
                    '${b.date} • ${b.time}',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: const Color(0xFF434654),
                    ),
                  ),
                ],
              ),
              Text(
                '₹${b.amount.toInt()}',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0052CC),
                ),
              ),
            ],
          ),

          if (isQueue && b.tokenNumber.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.confirmation_number_outlined,
                    size: 16, color: Color(0xFF0052CC)),
                const SizedBox(width: 6),
                Text(
                  'Token: ${b.tokenNumber}',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0052CC),
                  ),
                ),
              ],
            ),
          ],

          if (!isQueue && b.address.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.location_on_outlined,
                    size: 16, color: Color(0xFF737685)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    b.address,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: const Color(0xFF434654),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],

          // Card Action Buttons
          if (b.status == JobStatus.inProgress) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 38,
              child: ElevatedButton(
                onPressed: () {
                  if (isQueue) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            const IndividualQueueManagementScreen(),
                      ),
                    );
                  } else {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const IndividualCurrentJobScreen(),
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0052CC),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  isQueue ? 'Manage Live Queue' : 'Open Active Job',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
