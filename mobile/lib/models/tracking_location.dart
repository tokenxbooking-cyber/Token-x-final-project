// lib/models/tracking_location.dart

/// A timestamped location update from a provider device.
class TrackingLocation {
  final double latitude;
  final double longitude;
  final DateTime timestamp; // maps to updated_at
  final double? heading;
  final double? speed; // in m/s (from geolocator)
  final double? accuracy; // in meters (from geolocator)
  final bool isOnline;

  const TrackingLocation({
    required this.latitude,
    required this.longitude,
    required this.timestamp,
    this.heading,
    this.speed,
    this.accuracy,
    this.isOnline = true,
  });

  factory TrackingLocation.fromJson(Map<String, dynamic> json) {
    return TrackingLocation(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      timestamp: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'].toString()).toLocal()
          : DateTime.now(),
      heading: json['heading'] != null ? (json['heading'] as num).toDouble() : null,
      speed: json['speed'] != null ? (json['speed'] as num).toDouble() : null,
      accuracy: json['accuracy'] != null ? (json['accuracy'] as num).toDouble() : null,
      isOnline: json['is_online'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        'updated_at': timestamp.toUtc().toIso8601String(),
        if (heading != null) 'heading': heading,
        if (speed != null) 'speed': speed,
        if (accuracy != null) 'accuracy': accuracy,
        'is_online': isOnline,
      };
}
