import 'package:adhan_dart/adhan_dart.dart' as adhan;
import 'package:flutter/foundation.dart';

import '../data/database_helper.dart';
import '../data/prayer_calculation_settings.dart';
import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import '../data/sky_cycle.dart';
import 'prayer_location_service.dart';

class PrayerScheduleService {
  PrayerScheduleService({
    required this.database,
    PrayerLocationService? location,
    this.scheduleDays = 2,
  }) : location = location ?? PhonePrayerLocationService();

  static final instance = PrayerScheduleService(
    database: DatabaseHelper.instance,
    scheduleDays: 7,
  );
  final int scheduleDays;
  final DatabaseHelper database;
  final PrayerLocationService location;
  Future<PrayerCalculationSettings?>? _refreshing;
  Future<void> _operations = Future.value();
  Object? locationError;
  bool _requestedPermission = false;

  /// Registered by the Android app, absent in isolated calculation tests.
  Future<void> Function()? beforeScheduleChange;
  Future<void> Function()? onSchedulesChanged;

  Future<PrayerCalculationSettings?> refresh(
    DateTime now, {
    bool updateLocation = false,
    bool requestPermission = false,
  }) {
    final active = _refreshing;
    if (active != null && (updateLocation || requestPermission)) {
      return active
          .then<void>((_) {}, onError: (Object error, StackTrace stack) {})
          .then(
            (_) => refresh(
              now,
              updateLocation: updateLocation,
              requestPermission: requestPermission,
            ),
          );
    }
    return _refreshing ??= _serialize(
      () => _refresh(now, updateLocation, requestPermission),
    ).whenComplete(() => _refreshing = null);
  }

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _operations.then((_) => operation());
    _operations = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return result;
  }

  Future<PrayerCalculationSettings?> _refresh(
    DateTime now,
    bool updateLocation,
    bool requestPermission,
  ) async {
    var settings = await database.getCalculationSettings();
    if (updateLocation || (settings == null && !_requestedPermission)) {
      try {
        final shouldRequest = requestPermission && !_requestedPermission;
        if (shouldRequest) _requestedPermission = true;
        final found = await location.locate(requestPermission: shouldRequest);
        settings = found.withCalculation(
          settings?.method ?? found.method,
          settings?.madhab ?? found.madhab,
        );
        locationError = null;
      } catch (error) {
        locationError = error;
      }
    }
    if (settings == null) return null;
    await buildSchedules(now, settings);
    return settings;
  }

  /// Uses the real instant and location calendar, never the debug preview clock.
  Future<void> buildSchedules(
    DateTime now,
    PrayerCalculationSettings settings, {
    int? daysAhead,
    bool forceRecalculation = false,
  }) async {
    await beforeScheduleChange?.call();
    final local = settings.atLocation(now);
    final dates = [
      // Before Fajr, the active window belongs to yesterday's Isha. Keep
      // yesterday's schedule and outcomes available even on a fresh install.
      for (var offset = -1; offset < (daysAhead ?? scheduleDays); offset++)
        DateTime.utc(local.year, local.month, local.day + offset),
    ];
    final unchanged = await database.getCalculationSettings() == settings;
    final complete = unchanged && !forceRecalculation
        ? await database.completeScheduleDates(
            dates.map(historyDateKey).toList(),
          )
        : <String>{};
    // Calculate the complete window before writing any rows.
    final days = <String, Map<PrayerName, DateTime>>{};
    final sunrises = <String, DateTime>{};
    for (final date in dates) {
      final key = historyDateKey(date);
      if (complete.contains(key)) continue;
      final times = _calculateTimes(date, settings);
      days[key] = _prayerTimes(times);
      sunrises[key] = times.sunrise.toUtc();
    }
    if (days.isNotEmpty || !unchanged) {
      await database.saveCalculatedSchedules(
        days,
        settings: settings,
        sunrises: sunrises,
        forceRecalculation: forceRecalculation,
      );
    }
    await onSchedulesChanged?.call();
  }

  static Map<PrayerName, DateTime> calculate(
    DateTime date,
    PrayerCalculationSettings settings,
  ) => _prayerTimes(_calculateTimes(date, settings));

  static Map<PrayerName, DateTime> _prayerTimes(adhan.PrayerTimes times) {
    return {
      PrayerName.fajr: times.fajr.toUtc(),
      PrayerName.dhuhr: times.dhuhr.toUtc(),
      PrayerName.asr: times.asr.toUtc(),
      PrayerName.maghrib: times.maghrib.toUtc(),
      PrayerName.isha: times.isha.toUtc(),
    };
  }

  static DaylightWindow daylightFor(
    DateTime date,
    PrayerCalculationSettings settings,
  ) {
    final day = DateTime.utc(date.year, date.month, date.day);
    final current = _calculateTimes(day, settings);
    final previous = _calculateTimes(
      DateTime.utc(date.year, date.month, date.day - 1),
      settings,
    );
    final next = _calculateTimes(
      DateTime.utc(date.year, date.month, date.day + 1),
      settings,
    );
    return DaylightWindow(
      sunrise: settings.atLocation(current.sunrise),
      sunset: settings.atLocation(current.sunset),
      previousSunset: settings.atLocation(previous.sunset),
      nextSunrise: settings.atLocation(next.sunrise),
    );
  }

  static adhan.PrayerTimes _calculateTimes(
    DateTime date,
    PrayerCalculationSettings settings,
  ) {
    final parameters = switch (settings.method) {
      PrayerCalculationMethod.muslimWorldLeague =>
        adhan.CalculationMethodParameters.muslimWorldLeague(),
      PrayerCalculationMethod.karachi =>
        adhan.CalculationMethodParameters.karachi(),
      PrayerCalculationMethod.egyptian =>
        adhan.CalculationMethodParameters.egyptian(),
      PrayerCalculationMethod.northAmerica =>
        adhan.CalculationMethodParameters.northAmerica(),
      PrayerCalculationMethod.ummAlQura =>
        adhan.CalculationMethodParameters.ummAlQura(),
    };
    parameters.madhab = settings.madhab == PrayerMadhab.hanafi
        ? adhan.Madhab.hanafi
        : adhan.Madhab.shafi;
    final day = DateTime.utc(date.year, date.month, date.day);
    adhan.PrayerTimes? at(double latitude) {
      try {
        return adhan.PrayerTimes(
          coordinates: adhan.Coordinates(latitude, settings.longitude),
          date: day,
          calculationParameters: parameters,
        );
      } on ArgumentError {
        // At exactly Â±90Â° the hour angle overflows and DateTime.utc rejects it.
        if (latitude.abs() <= _polarFallbackLimit) rethrow;
        return null;
      }
    }

    // Near and inside the polar circles the sun can stay up or down all day.
    // adhan_dart 2.0.1 then returns finite but out-of-order times instead of
    // NaN, so its own polar resolution never runs. Move toward the equator in
    // half-degree steps, keeping the longitude, until the day is well formed.
    var latitude = settings.latitude;
    var times = at(latitude);
    while ((times == null || !_inOrder(times)) &&
        latitude.abs() > _polarFallbackLimit) {
      latitude -= latitude.sign * 0.5;
      times = at(latitude);
    }
    return times!;
  }

  static const _polarFallbackLimit = 48.0;

  static bool _inOrder(adhan.PrayerTimes times) => wellFormedDay([
    times.fajr,
    times.sunrise,
    times.dhuhr,
    times.asr,
    times.maghrib,
    times.isha,
  ]);

  /// Whether Fajr, sunrise, Dhuhr, Asr, Maghrib and Isha strictly follow
  /// each other, each within a day of the one before.
  @visibleForTesting
  static bool wellFormedDay(List<DateTime> sequence) {
    // A sunset weeks away still sorts after Asr, so bound each gap too. Short
    // summer nights put Isha a full day after Fajr, which is still valid.
    for (var i = 1; i < sequence.length; i++) {
      final gap = sequence[i].difference(sequence[i - 1]);
      if (gap <= Duration.zero || gap >= const Duration(days: 1)) return false;
    }
    return true;
  }

  Future<void> saveCalculation(
    PrayerCalculationMethod method,
    PrayerMadhab madhab,
    DateTime now,
  ) => _serialize(() async {
    final settings = await database.getCalculationSettings();
    if (settings == null) {
      throw const PrayerLocationException(PrayerLocationProblem.unavailable);
    }
    final updated = settings.withCalculation(method, madhab);
    final calculationChanged =
        settings.method != method || settings.madhab != madhab;
    await buildSchedules(now, updated, forceRecalculation: calculationChanged);
  });

  Future<PrayerCalculationSettings?> retryLocation(DateTime now) =>
      _serialize(() async {
        _requestedPermission = false;
        return _refresh(now, true, true);
      });
}
