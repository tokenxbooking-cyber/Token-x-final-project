import 'package:flutter/material.dart';
import '../models/enums.dart';
import '../models/provider_model.dart';

class MockIndividualProviderData {
  static IndividualProviderModel get providerInfo => _getMockProvider();
  static IndividualProviderModel get provider => _getMockProvider();
  static IndividualProviderModel get mockQueueProvider => _getMockProvider();
  
  static IndividualProviderModel _getMockProvider() {
    return IndividualProviderModel(
      id: '1',
      name: 'John Smith',
      title: 'Expert Plumber',
      category: 'Plumbing',
      serviceType: 'Home Service',
      workType: ProviderWorkType.task,
      isVerified: true,
      rating: 4.8,
      totalReviews: 120,
      completedJobs: 250,
      experienceYears: 5,
      bio: 'Professional plumber with 5 years experience.',
      avatarUrl: '',
      coverUrl: '',
      phone: '1234567890',
      email: 'john@example.com',
      city: 'New York',
      serviceRadius: 15.0,
      availabilityStatus: AvailabilityStatus.available,
      certificates: [],
      todayEarnings: 150.0,
      weeklyEarnings: 800.0,
      monthlyEarnings: 3200.0,
    );
  }
  static AnalyticsModel get dashboardAnalytics => AnalyticsModel();
  static AnalyticsModel get taskAnalytics => AnalyticsModel();
  static AnalyticsModel get queueAnalytics => AnalyticsModel();
  static List<IndividualQueueTokenModel> get currentQueue => [];
  static List<IndividualQueueTokenModel> get queueTokens => [];
  static List<IndividualProviderServiceModel> get activeServices => [];
  static List<IndividualProviderServiceModel> get services => [];
  static List<IndividualProviderServiceModel> get queueServices => [];
  static List<IndividualProviderServiceModel> get taskServices => [];
  static List<ReviewModel> get recentReviews => [];
  static List<ReviewModel> get reviews => [];
  static List<ReviewModel> get queueProviderReviews => [];
  static List<ReviewModel> get taskProviderReviews => [];
  static List<WorkingDayModel> get workingHours => [];
  static List<WorkingDayModel> getDefaultWorkingHours() => [];
  static List<PaymentTransactionModel> get recentTransactions => [];
  static List<PaymentTransactionModel> get transactions => [];
  static List<GalleryItemModel> get galleryImages => [];
  static List<GalleryItemModel> get gallery => [];
  static List<GalleryItemModel> get queueProviderGallery => [];
  static List<GalleryItemModel> get taskProviderGallery => [];
  static SubscriptionPlanModel get currentSubscription => SubscriptionPlanModel();
  static List<SubscriptionPlanModel> get subscriptionPlans => [];

  static IndividualProviderModel get providerDetails => _getMockProvider();

  static List<IndividualBookingModel> get queueBookings => [];
  static List<IndividualBookingModel> get taskBookings => [];

  // Analytics
  static List<double> get weeklyRevenue => [];
  static List<String> get weekDays => [];
  static List<double> get weeklyBookings => [];
  static List<double> get peakHours => [];
  static List<String> get hourLabels => [];
}



class IndividualQueueTokenModel {
  final String tokenNumber;
  final QueueStatus status;
  final int waitMinutes;
  final String customerName;
  final String serviceName;
  final String time;
  final String customerPhone;
  final String customerAvatarUrl;

  IndividualQueueTokenModel({
    this.tokenNumber = '',
    this.status = QueueStatus.waiting,
    this.waitMinutes = 0,
    this.customerName = '',
    this.serviceName = '',
    this.time = '',
    this.customerPhone = '',
    this.customerAvatarUrl = '',
  });

  IndividualQueueTokenModel copyWith({
    String? tokenNumber,
    QueueStatus? status,
    int? waitMinutes,
    String? customerName,
    String? serviceName,
    String? time,
    String? customerPhone,
    String? customerAvatarUrl,
  }) {
    return IndividualQueueTokenModel(
      tokenNumber: tokenNumber ?? this.tokenNumber,
      status: status ?? this.status,
      waitMinutes: waitMinutes ?? this.waitMinutes,
      customerName: customerName ?? this.customerName,
      serviceName: serviceName ?? this.serviceName,
      time: time ?? this.time,
      customerPhone: customerPhone ?? this.customerPhone,
      customerAvatarUrl: customerAvatarUrl ?? this.customerAvatarUrl,
    );
  }
}

class IndividualProviderServiceModel {
  final String id;
  final bool isAvailable;
  final IconData icon;
  final Color color;
  final String title;
  final double price;
  final int durationMinutes;
  final String category;
  final String description;
  final String name;
  final String imageUrl;

  IndividualProviderServiceModel({
    this.id = '',
    this.isAvailable = true,
    this.icon = Icons.circle,
    this.color = Colors.grey,
    this.title = '',
    this.price = 0.0,
    this.durationMinutes = 0,
    this.category = '',
    this.description = '',
    this.name = '',
    this.imageUrl = '',
  });
}

class AnalyticsModel {
  final double totalRevenue = 0.0;
  final int totalCompleted = 0;
  final double avgRating = 0.0;
  final int repeatCustomers = 0;
  final int avgWaitMinutes = 0;
  final int totalTokensToday = 0;
  final Map<String, dynamic> peakHours = {};
  final int avgJobDurationMinutes = 0;
  final int travelDistanceKm = 0;
}

class ReviewModel {
  final String id = '';
  final String customerAvatarUrl = '';
  final String customerName = '';
  final String serviceName = '';
  final double rating = 0.0;
  final String date = '';
  final String comment = '';
  final String? reply = null;
}

class WorkingDayModel {
  final String id = '';
  bool isHoliday = false;
  bool isOpen = true;
  final String shortDay = '';
  final String day = '';
  String openTime = '';
  String closeTime = '';
  bool hasLunchBreak = false;
  String lunchStart = '';
  String lunchEnd = '';
}

class IndividualBookingModel {
  final String id = '';
  final String customerName = '';
  final String customerAvatarUrl = '';
  final String serviceName = '';
  final String date = '';
  final String time = '';
  final JobStatus status = JobStatus.pending;
  final String address = '';
  final double amount = 0.0;
  final String jobStatus = '';
  final String tokenNumber = '';
}

class PaymentTransactionModel {
  final String id = '';
  final String status = '';
  final String paymentMethod = '';
  final String customerName = '';
  final String serviceName = '';
  final String tokenNumber = '';
  final String date = '';
  final String time = '';
  final double amount = 0.0;
}

class GalleryItemModel {
  final String id = '';
  final String category = '';
  final String imageUrl = '';
  final String caption = '';
}

class SubscriptionPlanModel {
  final String id = '';
  final double yearlyPrice = 0.0;
  final double monthlyPrice = 0.0;
  final Color color = Colors.grey;
  final bool isPopular = false;
  final String name = '';
  final List<String> features = const [];
}
