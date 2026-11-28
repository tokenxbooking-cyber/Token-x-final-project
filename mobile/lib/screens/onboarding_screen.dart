import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'role_selection_screen.dart';
import '../services/local_storage_helper.dart';

class OnboardingPageData {
  final String imageUrl;
  final String title;
  final String subtitle;

  OnboardingPageData({
    required this.imageUrl,
    required this.title,
    required this.subtitle,
  });
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  double _pageOffset = 0.0;

  final List<OnboardingPageData> _pages = [
    OnboardingPageData(
      imageUrl: 'assets/images/2.png',
      title: 'Digital Token Booking',
      subtitle: 'No more physical waiting lines. Secure your spot instantly and manage your time efficiently.',
    ),
    OnboardingPageData(
      imageUrl: 'assets/images/3.png',
      title: 'Real-Time Tracking',
      subtitle: 'Track your position in the queue dynamically and receive instant alerts.',
    ),

    OnboardingPageData(
      imageUrl: 'assets/images/1.png',
      title: 'Connect with Service Providers',
      subtitle: 'Find and book services instantly',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pageController.addListener(() {
      setState(() {
        _pageOffset = _pageController.page ?? 0.0;
      });
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_currentPage < _pages.length - 1) {
      _pageController.animateToPage(
        _currentPage + 1,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _skip() {
    _pageController.animateToPage(
      _pages.length - 1,
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    bool isLastPage = _currentPage == _pages.length - 1;

    return Scaffold(
      backgroundColor: const Color(0xFF001F5C),
      body: Stack(
        children: [
          // Background Glows
          Positioned(
            top: -100,
            right: -100,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF0052CC).withValues(alpha: 0.4),
                    const Color(0xFF0052CC).withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -100,
            left: -100,
            child: Container(
              width: 400,
              height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF0060A8).withValues(alpha: 0.3),
                    const Color(0xFF0060A8).withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxHeight < 50 || constraints.maxWidth < 50) {
                  return const SizedBox.shrink();
                }
                return Column(
                  children: [
                // Top Content Area (Swipeable)
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    onPageChanged: (index) {
                      setState(() {
                        _currentPage = index;
                      });
                    },
                    itemCount: _pages.length,
                    itemBuilder: (context, index) {
                      // Calculate blur based on distance from current exact page offset
                      double blurAmount = (_pageOffset - index).abs() * 15.0;
                      
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24.0),
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(sigmaX: blurAmount, sigmaY: 0),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Illustration
                                SizedBox(
                                  width: double.infinity,
                                  height: index == 1 ? 260 : 360,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      // Image
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(24),
                                        child: _pages[index].imageUrl.startsWith('http')
                                            ? Image.network(
                                                _pages[index].imageUrl,
                                                fit: BoxFit.contain,
                                              )
                                            : Image.asset(
                                                _pages[index].imageUrl,
                                                fit: BoxFit.contain,
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 40),
                                // Title
                                Text(
                                  _pages[index].title,
                                  style: GoogleFonts.poppins(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    letterSpacing: -0.5,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 16),
                                // Subtitle
                                Text(
                                  _pages[index].subtitle,
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                    color: Colors.white.withValues(alpha: 0.8),
                                    height: 1.5,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Fixed Bottom Controls
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    child: isLastPage
                        ? _buildLastPageControls()
                        : _buildStandardControls(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
        ],
      ),
    );
  }

  Widget _buildStandardControls() {
    return Row(
      key: const ValueKey('standard'),
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Skip Button
        TextButton(
          onPressed: _skip,
          style: TextButton.styleFrom(
            foregroundColor: Colors.white.withValues(alpha: 0.7),
            textStyle: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: const Text('Skip'),
        ),
        
        // Progress Indicators
        Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(_pages.length, (index) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: _buildDot(index == _currentPage),
            );
          }),
        ),
        
        // Next Button
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF0052CC),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IconButton(
            onPressed: _nextPage,
            icon: const Icon(Icons.arrow_forward, color: Colors.white),
            iconSize: 24,
          ),
        ),
      ],
    );
  }

  Widget _buildLastPageControls() {
    return Column(
      key: const ValueKey('last'),
      mainAxisSize: MainAxisSize.min,
      children: [
        // Progress Indicators
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_pages.length, (index) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: _buildDot(index == _currentPage),
            );
          }),
        ),
        const SizedBox(height: 32),
        // Get Started Button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () async {
              await LocalStorageHelper.setString('has_seen_onboarding', 'true');
              if (!mounted) return;
              Navigator.of(context).pushReplacement(
                PageRouteBuilder(
                  pageBuilder: (context, animation, secondaryAnimation) => const RoleSelectionScreen(),
                  transitionsBuilder: (context, animation, secondaryAnimation, child) {
                    const begin = Offset(1.0, 0.0);
                    const end = Offset.zero;
                    var tween = Tween(begin: begin, end: end).chain(CurveTween(curve: Curves.easeOutQuart));
                    return SlideTransition(position: animation.drive(tween), child: child);
                  },
                  transitionDuration: const Duration(milliseconds: 600),
                ),
              );
            },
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
                letterSpacing: 0.02,
              ),
            ),
            child: const Text('Get Started'),
          ),
        ),
      ],
    );
  }

  Widget _buildDot(bool isActive) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: isActive ? 24 : 8,
      height: 8,
      decoration: BoxDecoration(
        color: isActive ? Colors.white : Colors.white.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(4),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.4),
                  blurRadius: 8,
                )
              ]
            : null,
      ),
    );
  }
}

