import 'enums.dart';

class ProviderModel {
  final String id;
  final String businessName;
  final String category;
  final String phone;
  final String address;
  final double? latitude;
  final double? longitude;
  final bool isActive;
  final bool isVerified;
  final String? bio;
  final double rating;
  final double? hourlyRate;
  /// Business logo / profile photo URL (required for dashboard banner)
  final String? logoUrl;

  // ── Map / token status fields ─────────────────────────────────────────────
  final bool isOpen;
  final int currentToken;
  final int estimatedWaitMinutes;
  final bool tokensAvailable;
  final String city;
  final Map<String, dynamic>? workingHours;
  final List<dynamic>? services;

  const ProviderModel({
    required this.id,
    required this.businessName,
    required this.category,
    required this.phone,
    required this.address,
    this.latitude,
    this.longitude,
    required this.isActive,
    required this.isVerified,
    this.bio,
    this.rating = 0.0,
    this.hourlyRate,
    this.logoUrl,
    this.isOpen = false,
    this.currentToken = 0,
    this.estimatedWaitMinutes = 0,
    this.tokensAvailable = false,
    this.city = 'Raipur',
    this.workingHours,
    this.services,
  });

  factory ProviderModel.fromJson(Map<String, dynamic> json) {
    return ProviderModel(
      id: json['id'] ?? '',
      businessName: json['business_name'] ?? '',
      category: json['category'] ?? '',
      phone: json['phone'] ?? '',
      address: json['address'] ?? '',
      latitude: json['latitude'] != null ? (json['latitude'] as num).toDouble() : null,
      longitude: json['longitude'] != null ? (json['longitude'] as num).toDouble() : null,
      isActive: json['is_active'] ?? false,
      isVerified: json['is_verified'] ?? false,
      bio: json['bio'],
      rating: (json['rating'] != null && (json['rating'] as num).toDouble() > 0)
          ? (json['rating'] as num).toDouble().clamp(1.0, 5.0)
          : 5.0,
      hourlyRate: json['hourly_rate'] != null
          ? (json['hourly_rate'] as num).toDouble()
          : (json['fee'] != null ? (json['fee'] as num).toDouble() : null),
      logoUrl: json['logo_url'] as String?,
      isOpen: json['is_open'] ?? false,
      currentToken: json['current_token'] ?? 0,
      estimatedWaitMinutes: json['estimated_wait_minutes'] ?? 0,
      tokensAvailable: json['tokens_available'] ?? true,
      city: json['city'] ?? 'Raipur',
      workingHours: json['working_hours'] is Map<String, dynamic>
          ? (json['working_hours'] as Map<String, dynamic>)
          : null,
      services: json['services'] is List ? (json['services'] as List) : null,
    );
  }

  ProviderModel copyWith({
    String? id,
    String? businessName,
    String? category,
    String? phone,
    String? address,
    double? latitude,
    double? longitude,
    bool? isActive,
    bool? isVerified,
    String? bio,
    double? rating,
    double? hourlyRate,
    String? logoUrl,
    bool? isOpen,
    int? currentToken,
    int? estimatedWaitMinutes,
    bool? tokensAvailable,
    String? city,
    Map<String, dynamic>? workingHours,
    List<dynamic>? services,
  }) {
    return ProviderModel(
      id: id ?? this.id,
      businessName: businessName ?? this.businessName,
      category: category ?? this.category,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      isActive: isActive ?? this.isActive,
      isVerified: isVerified ?? this.isVerified,
      bio: bio ?? this.bio,
      rating: rating != null ? rating.clamp(1.0, 5.0) : this.rating,
      hourlyRate: hourlyRate ?? this.hourlyRate,
      logoUrl: logoUrl ?? this.logoUrl,
      isOpen: isOpen ?? this.isOpen,
      currentToken: currentToken ?? this.currentToken,
      estimatedWaitMinutes: estimatedWaitMinutes ?? this.estimatedWaitMinutes,
      tokensAvailable: tokensAvailable ?? this.tokensAvailable,
      city: city ?? this.city,
      workingHours: workingHours ?? this.workingHours,
      services: services ?? this.services,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_name': businessName,
      'category': category,
      'phone': phone,
      'address': address,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      'is_active': isActive,
      'is_verified': isVerified,
      if (bio != null) 'bio': bio,
      'rating': rating,
      if (hourlyRate != null) 'hourly_rate': hourlyRate,
      if (logoUrl != null) 'logo_url': logoUrl,
      'is_open': isOpen,
      'current_token': currentToken,
      'estimated_wait_minutes': estimatedWaitMinutes,
      'tokens_available': tokensAvailable,
      'city': city,
      if (workingHours != null) 'working_hours': workingHours,
      if (services != null) 'services': services,
    };
  }
}

class IndividualProviderModel {
  final String id;
  final String name;
  final String title;
  final String category;
  final String serviceType;
  final ProviderWorkType workType;
  final bool isVerified;
  final double rating;
  final int totalReviews;
  final int completedJobs;
  final int experienceYears;
  final String bio;
  final String avatarUrl;
  final String coverUrl;
  final String phone;
  final String email;
  final String city;
  final double serviceRadius;
  final AvailabilityStatus availabilityStatus;
  final List<String> certificates;
  final double todayEarnings;
  final double weeklyEarnings;
  final double monthlyEarnings;

  const IndividualProviderModel({
    required this.id,
    required this.name,
    required this.title,
    required this.category,
    required this.serviceType,
    required this.workType,
    required this.isVerified,
    required this.rating,
    required this.totalReviews,
    required this.completedJobs,
    required this.experienceYears,
    required this.bio,
    required this.avatarUrl,
    required this.coverUrl,
    required this.phone,
    required this.email,
    required this.city,
    required this.serviceRadius,
    required this.availabilityStatus,
    required this.certificates,
    required this.todayEarnings,
    required this.weeklyEarnings,
    required this.monthlyEarnings,
  });

  factory IndividualProviderModel.fromJson(Map<String, dynamic> json) {
    return IndividualProviderModel(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      title: json['title'] ?? '',
      category: json['category'] ?? '',
      serviceType: json['service_type'] ?? '',
      workType: providerWorkTypeFromString(json['work_type'] ?? ''),
      isVerified: json['is_verified'] ?? false,
      rating: (json['rating'] ?? 0.0).toDouble(),
      totalReviews: json['total_reviews'] ?? 0,
      completedJobs: json['completed_jobs'] ?? 0,
      experienceYears: json['experience_years'] ?? 0,
      bio: json['bio'] ?? '',
      avatarUrl: json['avatar_url'] ?? '',
      coverUrl: json['cover_url'] ?? '',
      phone: json['phone'] ?? '',
      email: json['email'] ?? '',
      city: json['city'] ?? '',
      serviceRadius: (json['service_radius'] ?? 0.0).toDouble(),
      availabilityStatus: availabilityStatusFromString(json['availability_status'] ?? ''),
      certificates: List<String>.from(json['certificates'] ?? []),
      todayEarnings: (json['today_earnings'] ?? 0.0).toDouble(),
      weeklyEarnings: (json['weekly_earnings'] ?? 0.0).toDouble(),
      monthlyEarnings: (json['monthly_earnings'] ?? 0.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'title': title,
      'category': category,
      'service_type': serviceType,
      'work_type': workType.name,
      'is_verified': isVerified,
      'rating': rating,
      'total_reviews': totalReviews,
      'completed_jobs': completedJobs,
      'experience_years': experienceYears,
      'bio': bio,
      'avatar_url': avatarUrl,
      'cover_url': coverUrl,
      'phone': phone,
      'email': email,
      'city': city,
      'service_radius': serviceRadius,
      'availability_status': availabilityStatus.name,
      'certificates': certificates,
      'today_earnings': todayEarnings,
      'weekly_earnings': weeklyEarnings,
      'monthly_earnings': monthlyEarnings,
    };
  }
}
