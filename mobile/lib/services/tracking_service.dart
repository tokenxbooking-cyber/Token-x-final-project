import 'dart:async';
import 'package:geolocator/geolocator.dart';
import '../models/tracking_location.dart';
import '../services/insforge_client.dart';

import '../globals.dart';

class TrackingService {
  static final TrackingService instance = TrackingService._();
  TrackingService._();

  final _client = InsForgeClient.instance;
  StreamSubscription<Position>? _gpsSub;

  DateTime? _lastPublishTime;

  /// Starts publishing the current device's GPS to the provider_locations table.
  /// Used by the provider app/screen.
  Future<void> startPublishingLocation(String providerId) async {
    // 1. Verify permissions
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    if (permission == LocationPermission.deniedForever) return;

    // 2. Start stream
    _gpsSub?.cancel();
    _gpsSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: kGpsDistanceFilterMeters, // Only trigger if moved
      ),
    ).listen((Position position) async {
      final now = DateTime.now();

      // Ignore inaccurate readings
      if (position.accuracy > kGpsMinAccuracyMeters) {
        return;
      }
      
      // Throttle to max publish rate
      if (_lastPublishTime != null && now.difference(_lastPublishTime!).inSeconds < kGpsPublishIntervalSeconds) {
        return;
      }
      
      _lastPublishTime = now;

      // Upsert into InsForge
      try {
        await _client.from('provider_locations').insert({
          'provider_id': providerId,
          'latitude': position.latitude,
          'longitude': position.longitude,
          'heading': position.heading,
          'speed': position.speed,
          'accuracy': position.accuracy,
          'is_online': true,
          'updated_at': now.toUtc().toIso8601String(),
        });
      } catch (e) {
        // Silently ignore network failures during background tracking
      }
    });
  }

  /// Stops publishing location and marks provider as offline
  Future<void> stopPublishingLocation(String providerId) async {
    await _gpsSub?.cancel();
    _gpsSub = null;
    try {
      await _client.from('provider_locations').update({
        'is_online': false,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {}
  }

  /// Subscribes to a provider's location. Used by the customer screen.
  Stream<TrackingLocation> subscribeToProvider(String providerId) {
    late StreamController<TrackingLocation> controller;
    Timer? pollTimer;
    
    controller = StreamController<TrackingLocation>.broadcast(
      onListen: () async {
        // Fetch initial state immediately
        Future<void> fetchAndAdd() async {
          try {
            final dataList = await _client.from('provider_locations')
              .select('*')
              .eq('provider_id', providerId)
              .limit(1)
              .execute();
            if (dataList.isNotEmpty && !controller.isClosed) {
              controller.add(TrackingLocation.fromJson(dataList.first));
            }
          } catch (_) {}
        }
        
        await fetchAndAdd();

        // Start polling (simulating realtime over HTTP for MVP)
        pollTimer = Timer.periodic(const Duration(seconds: kGpsPublishIntervalSeconds), (timer) {
          fetchAndAdd();
        });
      },
      onCancel: () {
        pollTimer?.cancel();
      },
    );

    return controller.stream;
  }
}
