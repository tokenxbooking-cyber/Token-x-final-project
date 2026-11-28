import 'enums.dart';

class IndividualQueueTokenModel {
  final String tokenNumber;
  final String customerName;
  final String serviceName;
  final DateTime estimatedTime;
  final QueueStatus status;

  const IndividualQueueTokenModel({
    required this.tokenNumber,
    required this.customerName,
    required this.serviceName,
    required this.estimatedTime,
    required this.status,
  });

  factory IndividualQueueTokenModel.fromJson(Map<String, dynamic> json) {
    return IndividualQueueTokenModel(
      tokenNumber: json['token_number'] ?? '',
      customerName: json['customer_name'] ?? '',
      serviceName: json['service_name'] ?? '',
      estimatedTime: json['estimated_time'] != null 
          ? DateTime.parse(json['estimated_time']) 
          : DateTime.now(),
      status: queueStatusFromString(json['status'] ?? ''),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'token_number': tokenNumber,
      'customer_name': customerName,
      'service_name': serviceName,
      'estimated_time': estimatedTime.toIso8601String(),
      'status': status.name,
    };
  }
}
