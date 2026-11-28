import 'package:flutter/material.dart';

class MockBusinessData {
  static BusinessModel get businessInfo => BusinessModel();
  static BusinessModel get business => BusinessModel();
  static Map<String, dynamic> get dashboardAnalytics => {};
  static List<QueueTokenModel> get currentQueue => [];
  static List<QueueTokenModel> get queueTokens => [];
  static List<BusinessServiceModel> get activeServices => [];
  static List<BusinessServiceModel> get services => [];
  static List<BranchModel> get branches => [];
  static List<BusinessReviewModel> get recentReviews => [];
  static List<BusinessReviewModel> get reviews => [];
  static List<BusinessDocumentModel> get businessDocuments => [];
  static List<BusinessDocumentModel> get documents => [];
  static List<WorkingDayModel> get workingHours => [];
  static List<WorkingDayModel> getDefaultWorkingHours() => [];
  static List<BusinessEmployeeModel> get employees => [];
  static List<PaymentTransactionModel> get recentTransactions => [];
  static List<PaymentTransactionModel> get transactions => [];
  static List<GalleryItemModel> get galleryImages => [];
  static List<GalleryItemModel> get gallery => [];
  static SubscriptionPlanModel get currentSubscription => SubscriptionPlanModel();
  static List<SubscriptionPlanModel> get subscriptionPlans => [];

  // Analytics
  static List<double> get weeklyRevenue => [];
  static List<String> get weekDays => [];
  static List<double> get weeklyBookings => [];
  static List<double> get peakHours => [];
  static List<String> get hourLabels => [];
}

class BusinessModel {
  final String id = '';
  final String name = '';
  final String description = '';
  final int totalReviews = 0;
  final String coverUrl = '';
  final bool isVerified = false;
  final String category = '';
  final String logoUrl = '';
  final String currentStatus = '';
  final double rating = 0.0;
  final int totalEmployees = 0;
  final int todayBookings = 0;
  final int activeQueue = 0;
  final double monthlyRevenue = 0.0;
  final String phone = '';
  final String email = '';
  final String website = '';
  final String instagram = '';
  final String facebook = '';
  final String address = '';
  final String landmark = '';
  final String city = '';
  final String pincode = '';
  final String ownerName = '';
  final String ownerPhone = '';
  final int branchCount = 0;
  final int serviceRadius = 0;
  final bool isGstVerified = false;
  final String gstNumber = '';
  final String registrationNumber = '';
  final String businessType = '';
  final String state = '';
  final String subscriptionExpiry = '';
}

class QueueTokenModel {
  final String tokenNumber;
  final String customerName;
  final String serviceName;
  final String employeeName;
  final String time;
  final String status; // 'Waiting', 'Serving', 'Completed', 'Hold', 'Skip'
  final int waitMinutes;
  final String? bookingId;

  QueueTokenModel({
    required this.tokenNumber,
    required this.customerName,
    required this.serviceName,
    required this.employeeName,
    required this.time,
    required this.status,
    required this.waitMinutes,
    this.bookingId,
  });
}

class BusinessEmployeeModel {
  final String id;
  final String name;
  final String role;
  final String avatarUrl;
  final String imageUrl;
  final String status;
  final int jobsCompleted;
  final int todayBookings;
  final double rating;
  final String availability;
  final int experienceYears;
  final String qualification;
  final String joinDate;
  final String phone;
  final String email;
  final List<String> certificates;
  final List<String> assignedServices;

  BusinessEmployeeModel({
    this.id = '',
    this.name = '',
    this.role = '',
    this.avatarUrl = '',
    this.imageUrl = '',
    this.status = '',
    this.jobsCompleted = 0,
    this.todayBookings = 0,
    this.rating = 0.0,
    this.availability = 'Available',
    this.experienceYears = 0,
    this.qualification = '',
    this.joinDate = '',
    this.phone = '',
    this.email = '',
    this.certificates = const [],
    this.assignedServices = const [],
  });
}

class BusinessServiceModel {
  final String id;
  final bool isAvailable;
  final IconData icon;
  final Color color;
  final String title;
  final double price;
  final int durationMinutes;
  final String category;
  final String description;
  final List<String> assignedEmployeeIds;
  final List<String> requiredDocuments;

  BusinessServiceModel({
    this.id = '',
    this.isAvailable = true,
    this.icon = Icons.circle,
    this.color = Colors.grey,
    this.title = '',
    this.price = 0.0,
    this.durationMinutes = 0,
    this.category = '',
    this.description = '',
    this.assignedEmployeeIds = const [],
    this.requiredDocuments = const [],
  });
}

class BranchModel {
  final String id;
  final String status;
  final String name;
  final String address;
  final String phone;
  final String managerName;
  final int todayBookings;
  final int employeeCount;
  final String openTime;
  final String closeTime;
  final String imageUrl;

  BranchModel({
    this.id = '',
    this.status = '',
    this.name = '',
    this.address = '',
    this.phone = '',
    this.managerName = '',
    this.todayBookings = 0,
    this.employeeCount = 0,
    this.openTime = '',
    this.closeTime = '',
    this.imageUrl = '',
  });
}

class BusinessReviewModel {
  final String id = '';
  final String customerAvatarUrl = '';
  final String customerName = '';
  final String serviceName = '';
  final double rating = 0.0;
  final String date = '';
  final String comment = '';
  final String? businessReply = null;
}

class BusinessDocumentModel {
  final String id = '';
  final String status = '';
  final IconData icon = Icons.circle;
  final String title = '';
  final String documentType = '';
  final String uploadedDate = '';
  final String expiryDate = '';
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
