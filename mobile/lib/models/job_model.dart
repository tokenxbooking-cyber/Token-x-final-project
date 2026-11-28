import 'enums.dart';

class IndividualCurrentJobModel {
  final String id;
  final String customerName;
  final String customerAvatarUrl;
  final String customerPhone;
  final String serviceName;
  final String address;
  final String customerNote;
  final double distanceKm;
  JobStatus status;
  final DateTime scheduledTime;
  final String bookingTime;
  final int estimatedDurationMinutes;
  final double estimatedEarnings;

  IndividualCurrentJobModel({
    required this.id,
    required this.customerName,
    required this.customerAvatarUrl,
    required this.customerPhone,
    required this.serviceName,
    required this.address,
    required this.customerNote,
    required this.distanceKm,
    required this.status,
    required this.scheduledTime,
    required this.bookingTime,
    required this.estimatedDurationMinutes,
    required this.estimatedEarnings,
  });

  factory IndividualCurrentJobModel.fromJson(Map<String, dynamic> json) {
    return IndividualCurrentJobModel(
      id: json['id'] ?? '',
      customerName: json['customer_name'] ?? '',
      customerAvatarUrl: json['customer_avatar_url'] ?? '',
      customerPhone: json['customer_phone'] ?? '',
      serviceName: json['service_name'] ?? '',
      address: json['address'] ?? '',
      customerNote: json['customer_note'] ?? '',
      distanceKm: (json['distance_km'] ?? 0.0).toDouble(),
      status: jobStatusFromString(json['status'] ?? ''),
      scheduledTime: json['scheduled_time'] != null 
          ? DateTime.parse(json['scheduled_time']) 
          : DateTime.now(),
      bookingTime: json['booking_time'] ?? '',
      estimatedDurationMinutes: json['estimated_duration_minutes'] ?? 0,
      estimatedEarnings: (json['estimated_earnings'] ?? 0.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'customer_name': customerName,
      'customer_avatar_url': customerAvatarUrl,
      'customer_phone': customerPhone,
      'service_name': serviceName,
      'address': address,
      'customer_note': customerNote,
      'distance_km': distanceKm,
      'status': status.name,
      'scheduled_time': scheduledTime.toIso8601String(),
      'booking_time': bookingTime,
      'estimated_duration_minutes': estimatedDurationMinutes,
      'estimated_earnings': estimatedEarnings,
    };
  }
}
