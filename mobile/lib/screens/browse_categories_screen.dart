import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/services_data.dart';
import '../widgets/coming_soon_dialog.dart';
import 'search_screen.dart';
import 'service_selection_screen.dart';

class BrowseCategoriesScreen extends StatefulWidget {
  const BrowseCategoriesScreen({super.key});

  @override
  State<BrowseCategoriesScreen> createState() => _BrowseCategoriesScreenState();
}

class _BrowseCategoriesScreenState extends State<BrowseCategoriesScreen> {
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final categories = AppServicesData.categories;

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Browse Categories',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: Colors.white),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SearchScreen()),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Search Input inside category browser
            Container(
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: TextField(
                onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
                style: GoogleFonts.poppins(fontSize: 14, color: const Color(0xFF1B1C1C)),
                decoration: InputDecoration(
                  hintText: 'Search doctor, plumber, salon, cafe...',
                  hintStyle: GoogleFonts.poppins(fontSize: 14, color: const Color(0xFF737685)),
                  prefixIcon: const Icon(Icons.search, color: Color(0xFF737685)),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Render categories
            ...categories.map((category) {
              // Filter subcategories & services if search query active
              final matchingSubCats = category.subCategories.where((sub) {
                if (_searchQuery.isEmpty) return true;
                final subMatch = sub.name.toLowerCase().contains(_searchQuery);
                final serviceMatch = sub.services.any((s) =>
                    s.title.toLowerCase().contains(_searchQuery) ||
                    s.description.toLowerCase().contains(_searchQuery));
                return subMatch || serviceMatch;
              }).toList();

              if (_searchQuery.isNotEmpty && matchingSubCats.isEmpty) {
                return const SizedBox.shrink();
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Category Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: category.bgColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(category.icon, color: category.primaryColor, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          category.title,
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1B1C1C),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Subcategories accordion / list
                  ...matchingSubCats.map((subCat) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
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
                      child: Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          initiallyExpanded: true,
                          title: Text(
                            subCat.name,
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF003D9B),
                            ),
                          ),
                          subtitle: Text(
                            subCat.description,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF737685),
                            ),
                          ),
                          children: [
                            const Divider(height: 1, color: Color(0xFFE4E2E1)),
                            ...subCat.services.map((service) {
                              final isActive = AppServicesData.isCategoryOrServiceActive(service.title) ||
                                  AppServicesData.isCategoryOrServiceActive(category.title);
                              return ListTile(
                                leading: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: isActive ? category.bgColor : const Color(0xFFF3F4F6),
                                  child: Icon(
                                    service.icon,
                                    color: isActive ? category.primaryColor : const Color(0xFF9CA3AF),
                                    size: 18,
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        service.title,
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: isActive ? const Color(0xFF1B1C1C) : const Color(0xFF6B7280),
                                        ),
                                      ),
                                    ),
                                    if (!isActive)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF3F4F6),
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
                                        ),
                                        child: Text(
                                          'Soon',
                                          style: GoogleFonts.poppins(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF6B7280),
                                          ),
                                        ),
                                      )
                                    else if (service.isFoodService)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFD1FAE5),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          'Food / Menu',
                                          style: GoogleFonts.poppins(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: const Color(0xFF059669),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                subtitle: Text(
                                  service.description,
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    color: const Color(0xFF737685),
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: const Icon(Icons.chevron_right, color: Color(0xFF737685)),
                                onTap: () {
                                  if (!isActive) {
                                    showComingSoonDialog(context, categoryName: service.title);
                                    return;
                                  }
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => ServiceSelectionScreen(
                                        selectedService: service,
                                      ),
                                    ),
                                  );
                                },
                              );
                            }),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}
