import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile/services/location_service.dart';
import 'package:mobile/widgets/location_guard_dialog.dart';

class _FakeGeolocatorPlatform extends GeolocatorPlatform {
  bool serviceEnabled = false;
  LocationPermission checkPermResult = LocationPermission.whileInUse;
  LocationPermission requestPermResult = LocationPermission.whileInUse;
  int requestPermissionCalls = 0;
  int openLocationSettingsCalls = 0;
  int openAppSettingsCalls = 0;
  VoidCallback? onOpenLocationSettings;
  VoidCallback? onOpenAppSettings;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => checkPermResult;

  @override
  Future<LocationPermission> requestPermission() async {
    requestPermissionCalls++;
    return requestPermResult;
  }

  @override
  Future<bool> openLocationSettings() async {
    openLocationSettingsCalls++;
    onOpenLocationSettings?.call();
    // Return false so widget tests proceed without needing OS app-backgrounding.
    return false;
  }

  @override
  Future<bool> openAppSettings() async {
    openAppSettingsCalls++;
    onOpenAppSettings?.call();
    return false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GeolocatorPlatform originalPlatform;
  late _FakeGeolocatorPlatform fakeGeo;

  setUp(() {
    LocationGuard.resetForTesting();
    originalPlatform = GeolocatorPlatform.instance;
    fakeGeo = _FakeGeolocatorPlatform();
    GeolocatorPlatform.instance = fakeGeo;
  });

  tearDown(() {
    GeolocatorPlatform.instance = originalPlatform;
  });

  test('GeolocatorLocationService.getCurrentLocation returns null when GPS is off', () async {
    fakeGeo.serviceEnabled = false;
    final loc = await GeolocatorLocationService.instance.getCurrentLocation();
    expect(loc, isNull);
  });

  testWidgets('Turn On Location popup appears every time GPS is off and succeeds once enabled', (tester) async {
    fakeGeo.serviceEnabled = false;
    fakeGeo.checkPermResult = LocationPermission.whileInUse;

    LocationPermissionState? lastResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                lastResult = await LocationGuard.ensureLocationReady(context);
              },
              child: const Text('Use Current GPS Location'),
            ),
          ),
        ),
      ),
    );

    // 1st tap while GPS is off -> shows Turn On Location popup
    await tester.tap(find.text('Use Current GPS Location'));
    await tester.pumpAndSettle();

    expect(find.text('Turn On Location'), findsNWidgets(2)); // title + button
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(lastResult, LocationPermissionState.serviceDisabled);

    // 2nd tap while GPS is still off -> re-asks every time
    await tester.tap(find.text('Use Current GPS Location'));
    await tester.pumpAndSettle();

    expect(find.text('Turn On Location'), findsNWidgets(2));
    fakeGeo.onOpenLocationSettings = () {
      fakeGeo.serviceEnabled = true;
    };
    await tester.tap(find.text('Turn On Location').last);
    await tester.pumpAndSettle();

    expect(fakeGeo.openLocationSettingsCalls, 1);
    expect(lastResult, LocationPermissionState.granted);
  });

  testWidgets('Permission popup re-prompts on denial and opens App Settings when permanently denied', (tester) async {
    fakeGeo.serviceEnabled = true;
    fakeGeo.checkPermResult = LocationPermission.denied;
    fakeGeo.requestPermResult = LocationPermission.denied;

    LocationPermissionState? lastResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                lastResult = await LocationGuard.ensureLocationReady(context);
              },
              child: const Text('Check Permission'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Check Permission'));
    await tester.pumpAndSettle();

    expect(find.text('Location Permission Needed'), findsOneWidget);
    expect(find.text('Allow Location'), findsOneWidget);

    // Grant when user taps Allow Location
    fakeGeo.requestPermResult = LocationPermission.whileInUse;
    await tester.tap(find.text('Allow Location'));
    await tester.pumpAndSettle();

    expect(fakeGeo.requestPermissionCalls, 2);
    expect(lastResult, LocationPermissionState.granted);

    // Permanently denied -> offers Open Settings and accepts granted after return
    fakeGeo.checkPermResult = LocationPermission.deniedForever;
    fakeGeo.onOpenAppSettings = () {
      fakeGeo.checkPermResult = LocationPermission.whileInUse;
    };

    await tester.tap(find.text('Check Permission'));
    await tester.pumpAndSettle();

    expect(find.text('Open Settings'), findsOneWidget);
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();

    expect(fakeGeo.openAppSettingsCalls, 1);
    expect(lastResult, LocationPermissionState.granted);
  });
}
