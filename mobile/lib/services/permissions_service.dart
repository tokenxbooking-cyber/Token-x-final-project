import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionSummary {
  final PermissionStatus location;
  final PermissionStatus notification;
  final PermissionStatus storage;

  const PermissionSummary({
    required this.location,
    required this.notification,
    required this.storage,
  });

  bool get isLocationGranted => location.isGranted || location.isLimited;
  bool get isNotificationGranted => notification.isGranted || notification.isProvisional;
  bool get isStorageGranted => storage.isGranted || storage.isLimited;
}

/// Handles standard native OS runtime permission prompts for Android & iOS.
class AppPermissionsService {
  AppPermissionsService._();
  static final AppPermissionsService instance = AppPermissionsService._();

  bool _startupRequested = false;

  /// Triggers standard native OS permission prompts once per app session
  /// for Location, Notifications, and Storage/Photos.
  Future<PermissionSummary?> requestStartupPermissionsIfNeeded() async {
    if (kIsWeb || _startupRequested) return null;
    _startupRequested = true;
    return requestAllEssentialPermissions();
  }

  /// Requests Location and Notifications sequentially via native platform
  /// permission sheets. Photo uploads use the Android system Photo Picker,
  /// avoiding unnecessary broad READ_MEDIA_IMAGES permission requests.
  Future<PermissionSummary> requestAllEssentialPermissions() async {
    if (kIsWeb) {
      return const PermissionSummary(
        location: PermissionStatus.granted,
        notification: PermissionStatus.granted,
        storage: PermissionStatus.granted,
      );
    }

    final locationStatus = await Permission.locationWhenInUse.request();
    final notificationStatus = await Permission.notification.request();

    return PermissionSummary(
      location: locationStatus,
      notification: notificationStatus,
      storage: PermissionStatus.granted,
    );
  }

  Future<PermissionStatus> requestLocationPermission() async {
    if (kIsWeb) return PermissionStatus.granted;
    return Permission.locationWhenInUse.request();
  }

  Future<PermissionStatus> requestNotificationPermission() async {
    if (kIsWeb) return PermissionStatus.granted;
    return Permission.notification.request();
  }

  Future<PermissionStatus> requestStoragePermission() async {
    if (kIsWeb) return PermissionStatus.granted;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return Permission.photos.request();
    }
    // Android 13+ uses READ_MEDIA_IMAGES (Permission.photos); older Android uses Permission.storage.
    final photos = await Permission.photos.request();
    if (photos.isGranted || photos.isLimited) {
      return photos;
    }
    final storage = await Permission.storage.request();
    return storage.isGranted ? storage : photos;
  }

  Future<PermissionSummary> checkCurrentStatuses() async {
    if (kIsWeb) {
      return const PermissionSummary(
        location: PermissionStatus.granted,
        notification: PermissionStatus.granted,
        storage: PermissionStatus.granted,
      );
    }
    final location = await Permission.locationWhenInUse.status;
    final notification = await Permission.notification.status;
    final photos = await Permission.photos.status;
    final storage = (photos.isGranted || photos.isLimited || defaultTargetPlatform == TargetPlatform.iOS)
        ? photos
        : await Permission.storage.status;
    return PermissionSummary(
      location: location,
      notification: notification,
      storage: storage,
    );
  }

  Future<bool> openDeviceSettings() => openAppSettings();
}

