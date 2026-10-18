import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:prayer_app/services/prayer_location_service.dart';

class FakeGeolocator extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.denied;
  LocationPermission requestedResult = LocationPermission.whileInUse;
  int permissionRequests = 0;
  int fixes = 0;
  Object? fixError;
  double latitude = 24.8607;
  double longitude = 67.0011;

  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return permission = requestedResult;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    fixes++;
    expect(locationSettings!.timeLimit, const Duration(seconds: 20));
    expect(locationSettings.accuracy, LocationAccuracy.high);
    if (fixError != null) throw fixError!;
    return Position(
      latitude: latitude,
      longitude: longitude,
      timestamp: DateTime.utc(2026, 10, 18),
      accuracy: 100,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

void main() {
  late GeolocatorPlatform original;
  late FakeGeolocator phone;
  late PhonePrayerLocationService service;
  setUp(() {
    original = GeolocatorPlatform.instance;
    phone = FakeGeolocator();
    GeolocatorPlatform.instance = phone;
    service = PhonePrayerLocationService();
  });
  tearDown(() => GeolocatorPlatform.instance = original);

  Matcher problem(PrayerLocationProblem value) => isA<PrayerLocationException>()
      .having((error) => error.problem, 'problem', value);

  test(
    'development override uses Karachi without replacing phone location',
    () async {
      final previewService = PhonePrayerLocationService(
        useDebugLocationOverride: true,
      );
      final settings = await previewService.locate(requestPermission: true);
      expect(settings.latitude, 24.8607);
      expect(settings.longitude, 67.0011);
      expect(settings.timeZone, 'Asia/Karachi');
      expect(phone.permissionRequests, 0);
      expect(phone.fixes, 0);
    },
  );

  test(
    'permission grant gets coordinates and resolves their timezone offline',
    () async {
      final settings = await service.locate(requestPermission: true);
      expect(phone.permissionRequests, 1);
      expect(phone.fixes, 1);
      expect(settings.latitude, phone.latitude);
      expect(settings.longitude, phone.longitude);
      expect(settings.timeZone, 'Asia/Karachi');
      phone.latitude = 40.7128;
      phone.longitude = -74.0060;
      expect(
        (await service.locate(requestPermission: false)).timeZone,
        'America/New_York',
      );
      expect(phone.permissionRequests, 1);
    },
  );

  test(
    'emulator default GPS coordinates resolve their timezone offline',
    () async {
      phone.permission = LocationPermission.whileInUse;
      phone.latitude = 37.421998;
      phone.longitude = -122.084;
      expect(
        (await service.locate(requestPermission: false)).timeZone,
        'America/Los_Angeles',
      );
    },
  );

  test('denial never reads GPS', () async {
    phone.requestedResult = LocationPermission.denied;
    await expectLater(
      service.locate(requestPermission: true),
      throwsA(problem(PrayerLocationProblem.permissionDenied)),
    );
    expect(phone.fixes, 0);
  });

  test('refresh cannot prompt without explicit permission request', () async {
    await expectLater(
      service.locate(requestPermission: false),
      throwsA(problem(PrayerLocationProblem.permissionDenied)),
    );
    expect(phone.permissionRequests, 0);
    expect(phone.fixes, 0);
  });

  test(
    'permanent denial directs recovery to settings without a new prompt',
    () async {
      phone.permission = LocationPermission.deniedForever;
      await expectLater(
        service.locate(requestPermission: true),
        throwsA(problem(PrayerLocationProblem.permissionDeniedForever)),
      );
      expect(phone.permissionRequests, 0);
      expect(phone.fixes, 0);
    },
  );

  test('disabled services do not request permission or a fix', () async {
    phone.enabled = false;
    await expectLater(
      service.locate(requestPermission: true),
      throwsA(problem(PrayerLocationProblem.disabled)),
    );
    expect(phone.permissionRequests, 0);
    expect(phone.fixes, 0);
  });

  test('GPS timeout offers retry instead of inventing a location', () async {
    phone.permission = LocationPermission.whileInUse;
    phone.fixError = TimeoutException('no fix');
    await expectLater(
      service.locate(requestPermission: false),
      throwsA(problem(PrayerLocationProblem.unavailable)),
    );
  });
}
