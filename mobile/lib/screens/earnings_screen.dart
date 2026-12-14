import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'provider_dashboard_screen.dart';
import 'provider_bookings_screen.dart';
import 'notifications_screen.dart';

class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  final int _selectedIndex = 1; // Earnings tab

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Earnings',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined, color: Colors.white),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Section: Total Earnings & Chart
            Container(
              padding: const EdgeInsets.all(16),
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Earnings',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: const Color(0xFF434654),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0EDED), // surface-container
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Text(
                              'This Month',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                color: const Color(0xFF1B1C1C),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.expand_more, size: 18, color: Color(0xFF434654)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '₹45,000',
                        style: GoogleFonts.poppins(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF003D9B), // primary
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFA2C9FF), // secondary-fixed-dim
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '+12% vs last month',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF47A1FF), // secondary-container
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  
                  // Abstract Chart Representation
                  Container(
                    height: 128,
                    padding: const EdgeInsets.only(top: 16),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: Color(0xFFDCD9D9))),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _buildChartBar(flex: 1, heightFactor: 0.33, opacity: 0.2),
                        const SizedBox(width: 4),
                        _buildChartBar(flex: 1, heightFactor: 0.5, opacity: 0.4),
                        const SizedBox(width: 4),
                        _buildChartBar(flex: 1, heightFactor: 0.4, opacity: 0.3),
                        const SizedBox(width: 4),
                        _buildChartBar(flex: 1, heightFactor: 0.75, opacity: 0.6),
                        const SizedBox(width: 4),
                        _buildChartBar(flex: 1, heightFactor: 0.66, opacity: 0.5),
                        const SizedBox(width: 4),
                        _buildChartBar(flex: 1, heightFactor: 1.0, opacity: 1.0),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Oct 1', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685))),
                      Text('Oct 8', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685))),
                      Text('Oct 15', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685))),
                      Text('Oct 22', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685))),
                      Text('Oct 29', style: GoogleFonts.poppins(fontSize: 11, color: const Color(0xFF737685))),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Request Payout Button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Payout requested successfully')),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF003D9B),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                      ),
                      child: Text(
                        'Request Payout',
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
            const SizedBox(height: 24),

            // Recent Transactions
            Text(
              'Recent Transactions',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 16),
            Container(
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
                children: [
                  _buildTransactionItem(
                    title: 'Deep Cleaning',
                    date: '24 Oct • 10:00 AM',
                    amount: '+₹1,500',
                    icon: Icons.cleaning_services,
                    statusText: 'Completed',
                    statusIcon: Icons.circle,
                    statusColor: const Color(0xFF006400),
                  ),
                  const Divider(height: 1, color: Color(0xFFF0EDED)),
                  _buildTransactionItem(
                    title: 'Pipe Repair',
                    date: '22 Oct • 02:30 PM',
                    amount: '+₹850',
                    icon: Icons.plumbing,
                    statusText: 'Completed',
                    statusIcon: Icons.circle,
                    statusColor: const Color(0xFF006400),
                  ),
                  const Divider(height: 1, color: Color(0xFFF0EDED)),
                  _buildTransactionItem(
                    title: 'Wiring Issue',
                    date: '20 Oct • 04:00 PM',
                    amount: '+₹2,200',
                    icon: Icons.electrical_services,
                    statusText: 'Processing',
                    statusIcon: Icons.schedule,
                    statusColor: const Color(0xFF737685), // outline
                  ),
                  const Divider(height: 1, color: Color(0xFFF0EDED)),
                  InkWell(
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Viewing all transactions')),
                      );
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'View All Transactions',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF003D9B),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Payout History
            Text(
              'Payout History',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 16),
            Container(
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
                children: [
                  _buildPayoutItem(
                    title: 'Bank Transfer',
                    date: '01 Oct • HDFC ****4321',
                    amount: '-₹38,000',
                    status: 'Settled',
                  ),
                  const Divider(height: 1, color: Color(0xFFF0EDED)),
                  _buildPayoutItem(
                    title: 'Bank Transfer',
                    date: '01 Sep • HDFC ****4321',
                    amount: '-₹42,500',
                    status: 'Settled',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          if (index == 0) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const ProviderDashboardScreen()),
            );
          } else if (index == 1) return;
          else if (index == 2) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const ProviderBookingsScreen()),
            );
          } else if (index == 3) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const ProviderDashboardScreen(initialTab: 4)),
            );
          }
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: const Color(0xFF003D9B), // primary
        unselectedItemColor: const Color(0xFF737685), // outline
        selectedLabelStyle: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
        unselectedLabelStyle: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w400),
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

  Widget _buildChartBar({required int flex, required double heightFactor, required double opacity}) {
    return Expanded(
      flex: flex,
      child: FractionallySizedBox(
        alignment: Alignment.bottomCenter,
        heightFactor: heightFactor,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0052CC).withValues(alpha: opacity),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
          ),
        ),
      ),
    );
  }

  Widget _buildTransactionItem({
    required String title,
    required String date,
    required String amount,
    required IconData icon,
    required String statusText,
    required IconData statusIcon,
    required Color statusColor,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFD3E4FF), // secondary-fixed
                ),
                child: Icon(icon, color: const Color(0xFF004881), size: 20), // on-secondary-fixed-variant
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  Text(
                    date,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: const Color(0xFF434654),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                amount,
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF003D9B),
                ),
              ),
              Row(
                children: [
                  Icon(statusIcon, size: 14, color: statusColor),
                  const SizedBox(width: 4),
                  Text(
                    statusText,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: statusColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPayoutItem({
    required String title,
    required String date,
    required String amount,
    required String status,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFB2C5FF), // primary-fixed-dim
                ),
                child: const Icon(Icons.account_balance, color: Color(0xFF001848), size: 20), // on-primary-fixed
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1B1C1C),
                    ),
                  ),
                  Text(
                    date,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: const Color(0xFF434654),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                amount,
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1B1C1C),
                ),
              ),
              Text(
                status,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: const Color(0xFF006400),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
