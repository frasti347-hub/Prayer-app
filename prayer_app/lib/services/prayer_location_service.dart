import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:timezone_finder/timezone_finder.dart' as finder;

import '../config/debug_prayer_location.dart';
import '../data/prayer_calculation_settings.dart';

enum PrayerLocationProblem {
  permissionDenied,
  permissionDeniedForever,
  disabled,
  unavailable,
}

class PrayerLocationException implements Exception {
  const PrayerLocationException(this.problem);
  final PrayerLocationProblem problem;

  String get message => switch (problem) {
    PrayerLocationProblem.permissionDenied =>
      'Allow location access to calculate prayer times.',
    PrayerLocationProblem.permissionDeniedForever =>
      'Allow location access in app settings to calculate prayer times.',
    PrayerLocationProblem.disabled =>
      'Turn on location services to update prayer times.',
    PrayerLocationProblem.unavailable =>
      'Could not find your location. Please try again.',
  };
}

abstract interface class PrayerLocationService {
  Future<PrayerCalculationSettings> locate({required bool requestPermission});
}

class PhonePrayerLocationService implements PrayerLocationService {
  PhonePrayerLocationService({this.useDebugLocationOverride = false});

  final bool useDebugLocationOverride;

  @override
  Future<PrayerCalculationSettings> locate({
    required bool requestPermission,
  }) async {
    if (useDebugLocationOverride) {
      PrayerTimeZones.initialize();
      final zone = finder.findLocation(
        DebugPrayerLocation.longitude,
        DebugPrayerLocation.latitude,
      );
      if (zone == null) {
        throw const PrayerLocationException(PrayerLocationProblem.unavailable);
      }
      return PrayerCalculationSettings(
        latitude: DebugPrayerLocation.latitude,
        longitude: DebugPrayerLocation.longitude,
        timeZone: zone.name,
      );
    }

    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const PrayerLocationException(PrayerLocationProblem.disabled);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && requestPermission) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const PrayerLocationException(
        PrayerLocationProblem.permissionDeniedForever,
      );
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw const PrayerLocationException(
        PrayerLocationProblem.permissionDenied,
      );
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          // Balanced accuracy can wait for an unavailable network fix on an
          // emulator. High accuracy also activates its GPS provider.
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      PrayerTimeZones.initialize();
      final zone = finder.findLocation(position.longitude, position.latitude);
      if (zone == null) {
        throw const PrayerLocationException(PrayerLocationProblem.unavailable);
      }
      return PrayerCalculationSettings(
        latitude: position.latitude,
        longitude: position.longitude,
        timeZone: zone.name,
      );
    } on TimeoutException {
      throw const PrayerLocationException(PrayerLocationProblem.unavailable);
    } on LocationServiceDisabledException {
      throw const PrayerLocationException(PrayerLocationProblem.disabled);
    }
  }
}
