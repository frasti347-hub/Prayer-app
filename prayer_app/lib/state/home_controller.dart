import 'package:flutter/foundation.dart';

import '../config/debug_time.dart';
import '../data/database_helper.dart';
import '../data/prayer_calculation_settings.dart';
import '../data/home_artwork.dart';
import '../data/prayer_values.dart';
import '../data/sky_cycle.dart';
import '../services/app_clock.dart';
import '../services/prayer_schedule_service.dart';

class HomePrayer {
  const HomePrayer({
    required this.name,
    this.calculatedTime,
    this.effectiveTime,
    this.nextAlarmAt,
    this.status = PrayerStatus.pending,
    this.responseBucket,
  });

  final PrayerName name;
  final DateTime? calculatedTime;
  final DateTime? effectiveTime;
  final DateTime? nextAlarmAt;
  final PrayerStatus status;
  final ResponseBucket? responseBucket;

  DateTime? get displayedAlarmTime => nextAlarmAt ?? effectiveTime;

  ResponseBucket? bucketAt(DateTime now) {
    if (effectiveTime == null || effectiveTime!.isAfter(now)) return null;
    if (status == PrayerStatus.missed) return ResponseBucket.red;
    return status == PrayerStatus.confirmed ? responseBucket : null;
  }
}

/// Builds schedules when connected, then reads the saved times and outcomes.
class HomeController extends ChangeNotifier {
  HomeController({
    this.database,
    this.scheduleService,
    DateTime Function()? clock,
  }) : _clock = clock ?? _appTime,
       _usesAppClock = clock == null {
    now = _clock();
  }

  final DatabaseHelper? database;
  final PrayerScheduleService? scheduleService;
  final DateTime Function() _clock;
  final bool _usesAppClock;
  static DateTime _appTime() => AppClock.instance.now();
  late DateTime now;
  List<HomePrayer> today = [
    for (final prayer in PrayerName.values) HomePrayer(name: prayer),
  ];
  HomePrayer? nextPrayer;
  DaylightWindow? daylight;
  Object? loadError;
  Object? scheduleError;
  DateTime? _lastLoadedDay;
  PrayerCalculationSettings? _locationSettings;
  List<HomePrayer> _tomorrow = [];
  bool _loading = false;
  bool get isLoading => _loading;
  bool _disposed = false;

  /// Keep the displayed clock and next prayer live without waiting for GPS,
  /// database writes, or alarm reconciliation to finish.
  void tick() {
    if (_disposed) return;
    final previousMinute = now.millisecondsSinceEpoch ~/ 60000;
    final previousPrayer = nextPrayer;
    final previousCountdown = _countdownMinutes;
    final previousArtwork = artwork;
    final previousToday = today;
    _updateTime();
    if (previousMinute != now.millisecondsSinceEpoch ~/ 60000 ||
        previousPrayer != nextPrayer ||
        previousCountdown != _countdownMinutes ||
        previousArtwork != artwork ||
        previousToday != today) {
      notifyListeners();
    }
  }

  int? get _countdownMinutes {
    final seconds = nextPrayer?.effectiveTime?.difference(now).inSeconds;
    return seconds == null
        ? null
        : seconds <= 0
        ? 0
        : (seconds / 60).ceil();
  }

  void _updateTime() {
    final instant = _clock();
    now = _locationSettings?.atLocation(instant) ?? instant;
    final loadedDay = _lastLoadedDay;
    final day = DateTime(now.year, now.month, now.day);
    if (loadedDay != null && _date(day) != _date(loadedDay)) {
      final nextDay = DateTime(
        loadedDay.year,
        loadedDay.month,
        loadedDay.day + 1,
      );
      today = _date(day) == _date(nextDay) && _tomorrow.isNotEmpty
          ? _tomorrow
          : [for (final prayer in PrayerName.values) HomePrayer(name: prayer)];
      _tomorrow = [];
      _lastLoadedDay = day;
      try {
        daylight = _locationSettings == null
            ? null
            : PrayerScheduleService.daylightFor(now, _locationSettings!);
      } catch (_) {
        daylight = null;
      }
    }
    final upcoming = [...today, ..._tomorrow].where((prayer) {
      final due = prayer.effectiveTime;
      return due != null &&
          !due.isBefore(now) &&
          prayer.status != PrayerStatus.confirmed &&
          prayer.status != PrayerStatus.missed;
    }).toList()..sort((a, b) => a.effectiveTime!.compareTo(b.effectiveTime!));
    nextPrayer = upcoming.isEmpty ? null : upcoming.first;
  }

  HomeArtwork get artwork {
    final artworkNow = _usesAppClock ? DebugTime.apply(now) : now;
    final manualPreview =
        _usesAppClock && kDebugMode && DebugTime.previewHour != null;
    DateTime? previewBoundary(int hour) =>
        manualPreview ? DateTime(now.year, now.month, now.day, hour) : null;

    DateTime? prayerTime(PrayerName name) {
      for (final prayer in today) {
        if (prayer.name == name) {
          return prayer.calculatedTime ?? prayer.effectiveTime;
        }
      }
      return null;
    }

    return artworkForTime(
      now: artworkNow,
      fajr: prayerTime(PrayerName.fajr),
      asr:
          prayerTime(PrayerName.asr) ??
          previewBoundary(DebugTime.previewAsrHour),
      isha:
          prayerTime(PrayerName.isha) ??
          previewBoundary(DebugTime.previewIshaHour),
    );
  }

  Future<void> refresh({bool updateLocation = false}) async {
    if (_loading || _disposed) return;
    _loading = true;
    _updateTime();
    notifyListeners();
    var time = _clock();
    var day = DateTime(time.year, time.month, time.day);
    PrayerCalculationSettings? locationSettings;
    try {
      final scheduler = scheduleService;
      if (scheduler != null) {
        try {
          final settings = await scheduler.refresh(
            _usesAppClock ? AppClock.instance.now() : time,
            updateLocation: updateLocation,
            requestPermission: updateLocation,
          );
          scheduleError = scheduler.locationError;
          if (settings != null) {
            locationSettings = settings;
            time = settings.atLocation(time);
            day = DateTime(time.year, time.month, time.day);
          }
        } catch (error) {
          scheduleError = error;
          final settings = await scheduler.database.getCalculationSettings();
          if (settings != null) {
            locationSettings = settings;
            time = settings.atLocation(time);
            day = DateTime(time.year, time.month, time.day);
          }
        }
      }
      try {
        daylight = locationSettings == null
            ? null
            : PrayerScheduleService.daylightFor(time, locationSettings);
      } catch (_) {
        // Decorative sky calculation must never block the prayer schedule.
        daylight = null;
      }
      final tomorrow = DateTime(day.year, day.month, day.day + 1);
      final source = database ?? scheduler?.database ?? DatabaseHelper.instance;
      final rows = await Future.wait([
        source.getPrayerSchedule(_date(day)),
        source.getPrayerInstances(_date(day)),
        source.getPrayerSchedule(_date(tomorrow)),
        source.getPrayerInstances(_date(tomorrow)),
      ]);
      if (_disposed) return;
      _locationSettings = locationSettings;
      today = _prayers(rows[0], rows[1], locationSettings);
      _tomorrow = _prayers(rows[2], rows[3], locationSettings);
      _lastLoadedDay = day;
      loadError = null;
    } catch (error) {
      // Retain the last readable data; the home design has no error-message UI.
      if (_disposed) return;
      loadError = error;
    } finally {
      _loading = false;
      if (!_disposed) {
        _updateTime();
        notifyListeners();
      }
    }
  }

  static String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static List<HomePrayer> _prayers(
    List<Map<String, Object?>> schedule,
    List<Map<String, Object?>> instances,
    PrayerCalculationSettings? locationSettings,
  ) {
    final times = {for (final row in schedule) row['prayer_name']: row};
    final outcomes = {for (final row in instances) row['prayer_name']: row};
    return [
      for (final name in PrayerName.values)
        HomePrayer(
          name: name,
          calculatedTime: _time(
            times[name.storedValue]?['calculated_time'],
            locationSettings,
          ),
          effectiveTime: _time(
            times[name.storedValue]?['effective_time'],
            locationSettings,
          ),
          nextAlarmAt: _time(
            outcomes[name.storedValue]?['next_alarm_at'],
            locationSettings,
          ),
          status: PrayerStatus.values.firstWhere(
            (status) => status.name == outcomes[name.storedValue]?['status'],
            orElse: () => PrayerStatus.pending,
          ),
          responseBucket: _bucket(
            outcomes[name.storedValue]?['response_bucket'],
          ),
        ),
    ];
  }

  static DateTime? _time(Object? value, PrayerCalculationSettings? settings) {
    if (value is! int) return null;
    final instant = DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
    return settings?.atLocation(instant) ?? instant.toLocal();
  }

  static ResponseBucket? _bucket(Object? value) {
    for (final bucket in ResponseBucket.values) {
      if (bucket.storedValue == value) return bucket;
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
