import 'package:flutter/material.dart';

class AppServicesData {
  static List<ServiceCategoryModel> get categories => [
    ServiceCategoryModel(
      id: 'cat_health',
      title: 'Healthcare Services',
      name: 'Healthcare Services',
      description: 'Doctors, Nursing, Hospitals',
      bgColor: const Color(0xFFE0F2FE),
      primaryColor: const Color(0xFF0284C7),
      icon: Icons.local_hospital,
      subCategories: [
        ServiceCategoryModel(
          id: 'sub_doctor',
          name: 'Doctor services',
          description: 'OPD Bookings and Home Visits',
          services: [
            ServiceItemModel(
              id: 'srv_doctor_opd',
              title: 'Doctor OPD Bookings',
              description: 'Book an appointment for OPD consultation.',
              providerName: 'City General Hospital',
              rating: 4.8,
              reviews: 124,
              price: 500,
              startingPrice: 500,
              icon: Icons.medical_services,
            ),
            ServiceItemModel(
              id: 'srv_doctor_home',
              title: 'Home Visit By Doctor',
              description: 'Request a doctor visit to your home.',
              providerName: 'HealthCare At Home',
              rating: 4.7,
              reviews: 89,
              price: 1500,
              startingPrice: 1500,
              isComingSoon: true,
              icon: Icons.home_work,
            ),
          ],
        ),
        ServiceCategoryModel(
          id: 'sub_nursing',
          name: 'Nursing services',
          description: 'Nurse at home, Hospital support',
          services: [
            ServiceItemModel(
              id: 'srv_nurse_home',
              title: 'Nurse At Home',
              description: 'Professional nursing care at home.',
              providerName: 'CarePlus Nursing',
              rating: 4.9,
              reviews: 200,
              price: 800,
              startingPrice: 800,
              isComingSoon: true,
              icon: Icons.personal_injury,
            ),
            ServiceItemModel(
              id: 'srv_hospital_nursing',
              title: 'Hospital Nursing Support',
              description: 'Dedicated nursing support in hospital.',
              providerName: 'CarePlus Nursing',
              rating: 4.6,
              reviews: 150,
              price: 1200,
              startingPrice: 1200,
              icon: Icons.local_hospital,
            ),
          ],
        ),
        ServiceCategoryModel(
          id: 'sub_hospital',
          name: 'Hospital Services',
          description: 'Medical & diagnostic lab tests',
          services: [
            ServiceItemModel(
              id: 'srv_medical_tests',
              title: 'Medical tests / lab tests',
              description: 'Pathology and diagnostic lab tests.',
              providerName: 'AccuLabs',
              rating: 4.7,
              reviews: 410,
              price: 300,
              startingPrice: 300,
              icon: Icons.biotech,
            ),
          ],
        ),
      ],
    ),
    ServiceCategoryModel(
      id: 'cat_home',
      title: 'Home Services',
      name: 'Home Services',
      description: 'Repair & maintenance',
      bgColor: const Color(0xFFFEF3C7),
      primaryColor: const Color(0xFFD97706),
      icon: Icons.home_repair_service,
      subCategories: [
        ServiceCategoryModel(
          id: 'sub_repair',
          name: 'Home Repair & maintenance',
          description: 'Plumber, Electrician, Cleaning, Cook, Carpenter',
          services: [
            ServiceItemModel(id: 'srv_plumber', title: 'Plumber', description: 'Expert plumbing services.', providerName: 'FixIt Plumbers', rating: 4.7, reviews: 210, price: 300, startingPrice: 300, isComingSoon: true, icon: Icons.plumbing),
            ServiceItemModel(id: 'srv_electrician', title: 'Electrician', description: 'Electrical repairs and wiring.', providerName: 'Volt Experts', rating: 4.6, reviews: 156, price: 400, startingPrice: 400, isComingSoon: true, icon: Icons.electrical_services),
            ServiceItemModel(id: 'srv_cleaner', title: 'Cleaner / House cleaning', description: 'Deep house cleaning services.', providerName: 'Sparkle Clean', rating: 4.8, reviews: 300, price: 800, startingPrice: 800, isComingSoon: true, icon: Icons.cleaning_services),
            ServiceItemModel(id: 'srv_cook', title: 'Cook (men / women)', description: 'Professional cooking services at home.', providerName: 'HomeChefs', rating: 4.9, reviews: 120, price: 500, startingPrice: 500, isComingSoon: true, icon: Icons.restaurant),
            ServiceItemModel(id: 'srv_carpenter', title: 'Carpenter', description: 'Furniture repair and woodworking.', providerName: 'WoodWorks', rating: 4.5, reviews: 90, price: 600, startingPrice: 600, isComingSoon: true, icon: Icons.handyman),
          ],
        ),
      ],
    ),
    ServiceCategoryModel(
      id: 'cat_personal',
      title: 'Personal care services',
      name: 'Personal care services',
      description: 'Salon, Beauty, Spa, Rentals',
      bgColor: const Color(0xFFFCE7F3),
      primaryColor: const Color(0xFFDB2777),
      icon: Icons.face_retouching_natural,
      subCategories: [
        ServiceCategoryModel(
          id: 'sub_personal_care',
          name: 'Salon, Beauty & Rentals',
          description: 'Salon booking, Beauty parlour, Spa, Makeup, Rentals',
          services: [
            ServiceItemModel(id: 'srv_salon', title: 'Salon Booking', description: 'Haircuts, styling, and grooming.', providerName: 'Style Studio', rating: 4.8, reviews: 320, price: 250, startingPrice: 250, icon: Icons.content_cut),
            ServiceItemModel(id: 'srv_beauty', title: 'Beauty parlour', description: 'Facials, waxing, and beauty treatments.', providerName: 'Glow Beauty', rating: 4.7, reviews: 400, price: 500, startingPrice: 500, icon: Icons.brush),
            ServiceItemModel(id: 'srv_spa', title: 'Spa', description: 'Relaxing massage and spa therapy.', providerName: 'Zen Spa', rating: 4.9, reviews: 250, price: 1200, startingPrice: 1200, icon: Icons.spa),
            ServiceItemModel(id: 'srv_makeup', title: 'Makeup artist', description: 'Professional makeup for events.', providerName: 'Glamour Looks', rating: 4.8, reviews: 180, price: 2000, startingPrice: 2000, isComingSoon: true, icon: Icons.face),
            ServiceItemModel(id: 'srv_photo', title: 'Photographer', description: 'Event photography and photoshoots.', providerName: 'LensCraft', rating: 4.6, reviews: 110, price: 1500, startingPrice: 1500, isComingSoon: true, icon: Icons.camera_alt),
            ServiceItemModel(id: 'srv_bike', title: 'Bike Rental', description: 'Rent a bike for local travel.', providerName: 'RideEasy', rating: 4.5, reviews: 300, price: 200, startingPrice: 200, isComingSoon: true, icon: Icons.motorcycle),
            ServiceItemModel(id: 'srv_car', title: 'Car Rental', description: 'Rent a car for outstation or local.', providerName: 'DriveNow', rating: 4.7, reviews: 450, price: 1500, startingPrice: 1500, isComingSoon: true, icon: Icons.directions_car),
            ServiceItemModel(id: 'srv_scooter', title: 'Scooter Rental', description: 'Rent a scooter for daily commute.', providerName: 'RideEasy', rating: 4.6, reviews: 220, price: 150, startingPrice: 150, isComingSoon: true, icon: Icons.electric_scooter),
          ],
        ),
      ],
    ),
    ServiceCategoryModel(
      id: 'cat_local',
      title: 'Local Business Services',
      name: 'Local Business Services',
      description: 'Food & restaurant',
      bgColor: const Color(0xFFDCFCE7),
      primaryColor: const Color(0xFF16A34A),
      icon: Icons.store,
      subCategories: [
        ServiceCategoryModel(
          id: 'sub_food',
          name: 'Food & restaurant',
          description: 'Take away / dining, menu + Price + Quantity',
          services: [
            ServiceItemModel(id: 'srv_restaurant', title: 'Restaurant', description: 'Dine-in and takeaway options.', providerName: 'Taste Hub', rating: 4.8, reviews: 500, price: 0, startingPrice: 0, isFoodService: true, isComingSoon: true, icon: Icons.restaurant_menu),
            ServiceItemModel(id: 'srv_cafe', title: 'Cafe', description: 'Coffee, snacks, and beverages.', providerName: 'The Daily Grind', rating: 4.9, reviews: 450, price: 0, startingPrice: 0, isFoodService: true, isComingSoon: true, icon: Icons.local_cafe),
            ServiceItemModel(id: 'srv_fast_food', title: 'Fast Food Centre', description: 'Quick bites and fast food.', providerName: 'Bite Stop', rating: 4.5, reviews: 320, price: 0, startingPrice: 0, isFoodService: true, isComingSoon: true, icon: Icons.fastfood),
          ],
        ),
      ],
    ),
  ];

  static List<ServiceItemModel> get featuredServices {
    return categories
        .expand((c) => c.subCategories)
        .expand((s) => s.services)
        .toList();
  }

  static List<ServiceItemModel> get getServicesByCategory => featuredServices;

  static List<ServiceItemModel> get allServices => featuredServices;

  static List<String> get allServiceNames {
    return categories
        .expand((c) => c.subCategories)
        .expand((s) => s.services)
        .map((s) => s.title)
        .toList();
  }

  /// Services that require KYC verification before the provider can go live.
  /// Currently: all Healthcare services (doctors, nurses, hospitals).
  static Set<String> get kycRequiredServiceNames {
    return categories
        .where((c) => c.id == 'cat_health')
        .expand((c) => c.subCategories)
        .expand((s) => s.services)
        .map((s) => s.title)
        .toSet();
  }

  /// Returns true if ANY of the selected service names are in a KYC-required category.
  static bool requiresKyc(Set<String> selectedServices) {
    return selectedServices.any((s) => kycRequiredServiceNames.contains(s));
  }

  /// Active categories/services currently enabled for live booking (Doctors & Salons).
  /// Home-visit / at-home offerings remain Coming Soon.
  static bool isCategoryOrServiceActive(String name) {
    final lower = name.toLowerCase().trim();
    if (lower.contains('home visit') ||
        lower.contains('at home') ||
        lower == 'home services' ||
        lower.contains('coming soon')) {
      return false;
    }
    // Doctor & Healthcare categories
    if (lower.contains('health') ||
        lower.contains('doctor') ||
        lower.contains('clinic') ||
        lower.contains('hospital') ||
        lower.contains('diagnostic') ||
        lower.contains('lab') ||
        lower.contains('opd') ||
        lower.contains('nurse') ||
        lower.contains('nursing') ||
        lower.contains('medical')) {
      return true;
    }
    // Salon & Beauty categories
    if (lower.contains('salon') ||
        lower.contains('spa') ||
        lower.contains('beauty') ||
        lower.contains('haircut') ||
        lower.contains('grooming') ||
        lower.contains('parlour')) {
      return true;
    }
    return false;
  }
}

class ServiceCategoryModel {
  final String id, name, iconUrl, title, description;
  final int colorValue;
  final List<ServiceItemModel> services;
  final List<ServiceCategoryModel> subCategories;
  final Color bgColor;
  final Color primaryColor;
  final IconData icon;

  ServiceCategoryModel({
    this.id = '',
    this.name = '',
    this.title = '',
    this.iconUrl = '',
    this.description = '',
    this.colorValue = 0,
    this.services = const [],
    this.subCategories = const [],
    this.bgColor = Colors.white,
    this.primaryColor = Colors.blue,
    this.icon = Icons.home,
  });
}

class ServiceItemModel {
  final String id, title, providerName, categoryId, subCategoryName, description;
  final double rating, price, startingPrice;
  final int reviews;
  final bool isFoodService;
  final bool isComingSoon;
  final List<MenuItemModel>? sampleMenu;
  final IconData icon;
  final int quantity;

  ServiceItemModel({
    this.id = '',
    this.title = '',
    this.providerName = '',
    this.categoryId = '',
    this.subCategoryName = '',
    this.description = '',
    this.rating = 0.0,
    this.price = 0.0,
    this.startingPrice = 0.0,
    this.reviews = 0,
    this.isFoodService = false,
    this.isComingSoon = false,
    this.sampleMenu,
    this.icon = Icons.star,
    this.quantity = 0,
  });
}

class MenuItemModel {
  final String id;
  final String name;
  final String description;
  final double price;
  final String category;
  final bool isVeg;
  final String imageUrl;
  int quantity;

  MenuItemModel({
    this.id = '',
    this.name = '',
    this.description = '',
    this.price = 0.0,
    this.category = '',
    this.isVeg = true,
    this.imageUrl = '',
    this.quantity = 0,
  });
}
