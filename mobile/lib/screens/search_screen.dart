import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:math' as math;

import '../data/services_data.dart';
import 'home_screen.dart';
import 'booking_history_screen.dart';
import 'customer_profile_screen.dart';
import 'notifications_screen.dart';
import 'provider_map_screen.dart';
import 'service_selection_screen.dart';
import '../widgets/coming_soon_dialog.dart';

import '../globals.dart' as g;
import '../services/insforge_repository.dart';
import '../services/address_suggestions_service.dart';
import '../services/location_service.dart';
import '../services/map_config.dart';
import '../models/provider_model.dart';
import '../widgets/address_picker_sheet.dart';
import '../widgets/location_guard_dialog.dart';

class SearchScreen extends StatefulWidget {
  final String? initialCategoryFilter;
  final String? initialSearchQuery;
  final String? headerTitle;
  final bool showBackButton;
  final Future<List<ProviderModel>> Function()? providersLoader;

  const SearchScreen({
    super.key,
    this.initialCategoryFilter,
    this.initialSearchQuery,
    this.headerTitle,
    this.showBackButton = false,
    this.providersLoader,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  int _selectedIndex = 1; // Search tab is index 1
  late final TextEditingController _searchCtrl;
  String _searchQuery = '';
  String _selectedCategoryFilter = 'All';

  List<ProviderModel> _allProviders = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _searchQuery = widget.initialSearchQuery?.trim() ?? '';
    _searchCtrl = TextEditingController(text: _searchQuery);
    _selectedCategoryFilter = _normalizeInitialFilter(widget.initialCategoryFilter);
    _fetchProviders();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || widget.providersLoader != null) return;
      if (!g.isCustomSearchAddress) {
        final permState = await LocationGuard.ensureLocationReady(
          context,
          reason:
              'Turn on device location so TokenX can find nearby providers around you.',
        );
        if (!mounted || permState != LocationPermissionState.granted) return;
      }
      final res =
          await AddressSuggestionsService.instance.resolveAndSyncCurrentGps();
      if (res != null && mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _normalizeInitialFilter(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'All';
    final lower = raw.toLowerCase();
    if (lower.contains('personal')) return 'Personal Care';
    if (lower.contains('health')) return 'Healthcare Services';
    if (lower.contains('home')) return 'Home Services';
    if (lower.contains('local') || lower.contains('food') || lower.contains('business')) {
      return 'Local Business Services';
    }
    return raw;
  }

  Future<void> _fetchProviders() async {
    setState(() => _isLoading = true);
    try {
      final List<ProviderModel> providers;
      if (widget.providersLoader != null) {
        providers = (await widget.providersLoader!())
            .where((p) => p.isActive)
            .toList();
      } else {
        final providersData = await ProviderRepository().getAll();
        providers = providersData
            .map(ProviderModel.fromJson)
            .where((p) => p.isActive)
            .toList();
      }

      if (mounted) {
        setState(() {
          _allProviders = providers;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // User location: dynamically backed by GPS or user-chosen search address.
  double get _userLat => g.activeSearchLat;
  double get _userLon => g.activeSearchLng;

  bool _matchesCategoryFilter(String providerCat, String filter) {
    if (filter == 'All') return true;
    final cat = providerCat.toLowerCase().trim();
    final f = filter.toLowerCase().trim();
    if (cat == f) return true;

    if (filter == 'Healthcare Services') {
      return cat.contains('health') ||
          cat.contains('doctor') ||
          cat.contains('clinic') ||
          cat.contains('hospital') ||
          cat.contains('diagnostic') ||
          cat.contains('lab') ||
          cat.contains('nurs') ||
          cat.contains('medic');
    }
    if (filter == 'Home Services') {
      return cat.contains('home') ||
          cat.contains('electric') ||
          cat.contains('plumb') ||
          cat.contains('carpent') ||
          cat.contains('repair') ||
          cat.contains('clean') ||
          cat.contains('appliance');
    }
    if (filter.contains('Personal care') || filter == 'Personal Care') {
      return cat.contains('person') ||
          cat.contains('salon') ||
          cat.contains('spa') ||
          cat.contains('beauty') ||
          cat.contains('hair') ||
          cat.contains('barber') ||
          cat.contains('massage');
    }
    if (filter.contains('Local Business') || filter == 'Food & Business') {
      return cat.contains('local') ||
          cat.contains('business') ||
          cat.contains('food') ||
          cat.contains('cafe') ||
          cat.contains('restaurant') ||
          cat.contains('lawyer') ||
          cat.contains('account') ||
          cat.contains('ca');
    }
    return cat.contains(f);
  }

  String _calculateDistance(double? providerLat, double? providerLon) {
    if (providerLat == null || providerLon == null) return '1.2 km'; // fallback

    const R = 6371; // Earth radius in km
    final dLat = _deg2rad(providerLat - _userLat);
    final dLon = _deg2rad(providerLon - _userLon);
    final a = 
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_deg2rad(_userLat)) * math.cos(_deg2rad(providerLat)) * 
      math.sin(dLon / 2) * math.sin(dLon / 2); 
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a)); 
    final d = R * c; // Distance in km
    
    if (d < 1) {
      return '${(d * 1000).round()} m';
    }
    return '${d.toStringAsFixed(1)} km';
  }

  double _deg2rad(double deg) {
    return deg * (math.pi / 180);
  }

  @override
  Widget build(BuildContext context) {
    // Filter providers by search query (businessName, category, city, address, services) and category filter
    final queryMatched = searchRegisteredProviders(_allProviders, _searchQuery);
    final matchedProviders = queryMatched.where((p) {
      return _matchesCategoryFilter(p.category, _selectedCategoryFilter);
    }).toList();

    final nearbyResult = AddressSuggestionsService.instance.filterAndSortProviders(
      matchedProviders,
      userLat: _userLat,
      userLon: _userLon,
      radiusKm: AddressSuggestionsService.defaultRadiusKm,
    );
    final filteredProviders = nearbyResult.entries;

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: widget.showBackButton,
        leading: widget.showBackButton
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: widget.headerTitle != null && widget.headerTitle!.trim().isNotEmpty
            ? Text(
                widget.headerTitle!,
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              )
            : Image.asset(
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
      body: Column(
        children: [
          // Search Header
          Container(
            color: const Color(0xFFFBF9F8),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                // Search / switch address bar
                InkWell(
                  onTap: () async {
                    final picked = await showAddressPickerSheet(
                      context,
                      title: 'Search by Address',
                    );
                    if (picked != null && mounted) {
                      setState(() {});
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF0052CC).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          g.isCustomSearchAddress
                              ? Icons.edit_location_alt_outlined
                              : Icons.my_location,
                          size: 18,
                          color: const Color(0xFF0052CC),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                g.isCustomSearchAddress
                                    ? 'Searching near selected address (15 km)'
                                    : 'Showing nearby providers (within 15 km)',
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF737685),
                                ),
                              ),
                              Text(
                                g.activeSearchShortLabel,
                                style: GoogleFonts.poppins(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF1B1C1C),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          'Change',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0052CC),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFF0F0F0)),
                        ),
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (val) => setState(() => _searchQuery = val),
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            color: const Color(0xFF1B1C1C),
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search doctor, plumber, salon, cafe...',
                            hintStyle: GoogleFonts.poppins(
                              fontSize: 14,
                              color: const Color(0xFF737685),
                            ),
                            prefixIcon: const Icon(Icons.search, color: Color(0xFF737685)),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ProviderMapScreen(),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0052CC),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.map_outlined,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Category Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildCategoryChip('All'),
                      const SizedBox(width: 8),
                      _buildCategoryChip('Healthcare Services'),
                      const SizedBox(width: 8),
                      _buildCategoryChip('Home Services'),
                      const SizedBox(width: 8),
                      _buildCategoryChip('Personal Care', displayLabel: 'Personal Care'),
                      const SizedBox(width: 8),
                      _buildCategoryChip('Local Business Services', displayLabel: 'Food & Business'),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Fallback note if no providers were found within 15 km
          if (!_isLoading && nearbyResult.usedFallbackBeyondRadius)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFFE082)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline,
                      size: 16, color: Color(0xFFB76E00)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'No providers found within 15 km of ${g.activeSearchShortLabel}. Showing nearest available providers.',
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF7B5800),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // List of Service Providers
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _fetchProviders,
                    color: const Color(0xFF0052CC),
                    child: filteredProviders.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(height: MediaQuery.of(context).size.height * 0.15),
                              Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 72,
                                      height: 72,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0052CC).withValues(alpha: 0.08),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.storefront_outlined,
                                        size: 36,
                                        color: Color(0xFF0052CC),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      _selectedCategoryFilter != 'All' && _searchQuery.isEmpty
                                          ? 'No registered providers in $_selectedCategoryFilter yet'
                                          : (_searchQuery.isNotEmpty || _selectedCategoryFilter != 'All'
                                              ? 'No matching providers found'
                                              : 'No providers registered yet'),
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.poppins(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF1B1C1C),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 24),
                                      child: Text(
                                        (_searchQuery.isNotEmpty || _selectedCategoryFilter != 'All')
                                            ? (_allProviders.isNotEmpty
                                                ? 'Only real verified providers appear here. View all ${_allProviders.length} listed provider(s) or adjust filters.'
                                                : 'Try adjusting your search terms or filters')
                                            : 'Only real profiles saved in the database appear here.\nPull down to refresh or register a provider.',
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          color: const Color(0xFF737685),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    if (_allProviders.isNotEmpty &&
                                        (_searchQuery.isNotEmpty ||
                                            _selectedCategoryFilter != 'All')) ...[
                                      ElevatedButton.icon(
                                        onPressed: () {
                                          _searchCtrl.clear();
                                          setState(() {
                                            _searchQuery = '';
                                            _selectedCategoryFilter = 'All';
                                          });
                                        },
                                        icon: const Icon(Icons.storefront_outlined, size: 18),
                                        label: Text(
                                          'Show All Listed Providers (${_allProviders.length})',
                                          style: GoogleFonts.poppins(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF0052CC),
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                    ],
                                    OutlinedButton.icon(
                                      onPressed: _fetchProviders,
                                      icon: const Icon(Icons.refresh, size: 18),
                                      label: Text(
                                        'Refresh List',
                                        style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF0052CC),
                                        side: const BorderSide(color: Color(0xFF0052CC)),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            itemCount: filteredProviders.length,
                            separatorBuilder: (context, index) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final entry = filteredProviders[index];
                              final p = entry.provider;
                              final displayPrice = p.hourlyRate != null && p.hourlyRate! > 0
                                  ? '₹${p.hourlyRate!.toInt()}'
                                  : (p.hourlyRate == 0 ? 'Free' : 'Var.');
                              return _buildServiceCard(
                                provider: p,
                                name: p.businessName,
                                service: p.category,
                                category: p.category,
                                rating: p.rating > 0 ? p.rating.clamp(1.0, 5.0).toStringAsFixed(1) : '5.0',
                                reviews: '0',
                                distance: _calculateDistance(p.latitude, p.longitude),
                                price: displayPrice,
                                hourlyRate: p.hourlyRate,
                                logoUrl: p.logoUrl,
                                serviceId: p.id,
                                isOpen: p.isOpen,
                              );
                            },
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

  Widget _buildCategoryChip(String categoryKey, {String? displayLabel}) {
    final isSelected = _selectedCategoryFilter == categoryKey;
    final text = displayLabel ?? categoryKey;

    return FilterChip(
      selected: isSelected,
      label: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected ? Colors.white : const Color(0xFF1B1C1C),
        ),
      ),
      selectedColor: const Color(0xFF003D9B),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? const Color(0xFF003D9B) : const Color(0xFFE4E2E1),
        ),
      ),
      onSelected: (val) {
        setState(() {
          _selectedCategoryFilter = categoryKey;
        });
      },
    );
  }

  Widget _buildServiceCard({
    ProviderModel? provider,
    required String name,
    required String service,
    required String category,
    required String rating,
    required String reviews,
    required String distance,
    required String price,
    required String? logoUrl,
    required String serviceId,
    required double? hourlyRate,
    bool isOpen = false,
  }) {
    return GestureDetector(
      onTap: () {
        final match = ServiceItemModel(
          id: serviceId, // We use provider ID as service ID for the booking engine
          title: category,
          providerName: name,
          categoryId: category,
          startingPrice: hourlyRate ?? 0.0,
          price: hourlyRate ?? 0.0,
          rating: double.tryParse(rating) ?? 0.0,
          isFoodService: category == 'Local Business Services',
          icon: Icons.store,
        );
        final isAllowed = AppServicesData.isCategoryOrServiceActive(category) ||
            AppServicesData.isCategoryOrServiceActive(match.title);
        if (!isAllowed) {
          showComingSoonDialog(context, categoryName: category.isNotEmpty ? category : match.title);
          return;
        }

        Navigator.push(
          context,
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) => ServiceSelectionScreen(
              provider: provider,
              selectedService: match,
            ),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              const begin = Offset(0.0, 0.05);
              const end = Offset.zero;
              const curve = Curves.easeInOutCubic;

              var tween = Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
              var fadeAnimation = Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: curve)).animate(animation);

              return FadeTransition(
                opacity: fadeAnimation,
                child: SlideTransition(
                  position: animation.drive(tween),
                  child: child,
                ),
              );
            },
            transitionDuration: const Duration(milliseconds: 300),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(12),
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
        child: Row(
          children: [
            _buildProviderAvatar(logoUrl, category, name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1B1C1C),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: isOpen ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: isOpen ? const Color(0xFFA5D6A7) : const Color(0xFFFFCDD2),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: isOpen ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isOpen ? 'Open' : 'Closed',
                              style: GoogleFonts.poppins(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isOpen ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    service,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0052CC),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star,
                            color: (rating == '0.0' || rating.startsWith('0')) ? const Color(0xFF9E9E9E) : const Color(0xFFFFB800),
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            (rating == '0.0' || rating.startsWith('0')) ? 'New' : '$rating ($reviews)',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: (rating == '0.0' || rating.startsWith('0')) ? FontWeight.w600 : FontWeight.w400,
                              color: (rating == '0.0' || rating.startsWith('0')) ? const Color(0xFF0052CC) : const Color(0xFF737685),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.location_on_outlined, color: Color(0xFF737685), size: 14),
                          const SizedBox(width: 2),
                          Text(
                            distance,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF737685),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  price,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF003D9B),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0052CC),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Book',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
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

  Widget _buildProviderAvatar(String? logoUrl, String category, String name) {
    if (logoUrl != null && logoUrl.trim().isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          logoUrl,
          width: 72,
          height: 72,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildCategoryPlaceholder(category, name),
        ),
      );
    }
    return _buildCategoryPlaceholder(category, name);
  }

  Widget _buildCategoryPlaceholder(String category, String name) {
    final cat = category.toLowerCase();
    Color bg = const Color(0xFFE3F2FD);
    Color fg = const Color(0xFF0052CC);
    IconData icon = Icons.business;

    if (cat.contains('doctor') || cat.contains('clinic') || cat.contains('hospital') || cat.contains('health')) {
      bg = const Color(0xFFE0F2FE);
      fg = const Color(0xFF0284C7);
      icon = Icons.local_hospital_outlined;
    } else if (cat.contains('electric')) {
      bg = const Color(0xFFFEF3C7);
      fg = const Color(0xFFD97706);
      icon = Icons.electric_bolt_outlined;
    } else if (cat.contains('plumb')) {
      bg = const Color(0xFFCFFAFE);
      fg = const Color(0xFF0891B2);
      icon = Icons.plumbing_outlined;
    } else if (cat.contains('salon') || cat.contains('spa') || cat.contains('beauty')) {
      bg = const Color(0xFFFCE7F3);
      fg = const Color(0xFFDB2777);
      icon = Icons.content_cut_outlined;
    } else if (cat.contains('diag') || cat.contains('lab')) {
      bg = const Color(0xFFF3E8FF);
      fg = const Color(0xFF7C3AED);
      icon = Icons.science_outlined;
    } else if (cat.contains('lawyer')) {
      bg = const Color(0xFFF1F5F9);
      fg = const Color(0xFF334155);
      icon = Icons.gavel_outlined;
    } else if (cat.contains('account') || cat.contains('ca')) {
      bg = const Color(0xFFDCFCE7);
      fg = const Color(0xFF16A34A);
      icon = Icons.calculate_outlined;
    }

    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'P';

    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: fg, size: 28),
          const SizedBox(height: 2),
          Text(
            initial,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
