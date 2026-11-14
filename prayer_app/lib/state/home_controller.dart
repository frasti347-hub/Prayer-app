import 'package:flutter/foundation.dart';

import '../config/debug_time.dart';
import '../data/database_helper.dart';
import '../data/prayer_alarm.dart';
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
    this.configuredAlarmTime,
    this.hasStarted = false,
    this.status = PrayerStatus.pending,
    this.responseBucket,
  });

  final PrayerName name;
  final DateTime? calculatedTime;
  final DateTime? effectiveTime;
  final DateTime? nextAlarmAt;
  final DateTime? configuredAlarmTime;
  final bool hasStarted;
  final PrayerStatus status;
  final ResponseBucket? responseBucket;

  DateTime? get displayedAlarmTime => hasStarted
      ? configuredAlarmTime ?? effectiveTime
      : nextAlarmAt ?? configuredAlarmTime ?? effectiveTime;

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
    this.loadAlarmPreferences,
    this.saveAlarmPreference,
    DateTime Function()? clock,
  }) : _clock = clock ?? _appTime,
       _usesAppClock = clock == null {
    now = _clock();
  }

  final DatabaseHelper? database;
  final PrayerScheduleService? scheduleService;
  final Future<List<PrayerAlarmConfig>> Function()? loadAlarmPreferences;
  final Future<void> Function(PrayerAlarmConfig)? saveAlarmPreference;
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
  List<HomePrayer> _previous = [];
  List<HomePrayer> _tomorrow = [];
  Map<PrayerName, PrayerAlarmConfig> _alarmPreferences = {};
  bool _loading = false;
  Future<void>? _refreshing;
  bool get isLoading => _loading;
  bool _disposed = false;
  final Set<PrayerName> _savingAlarms = {};

  bool alarmEnabled(PrayerName prayer) =>
      _alarmPreferences[prayer]?.enabled ?? true;

  bool alarmSaving(PrayerName prayer) => _savingAlarms.contains(prayer);

  bool canToggleAlarm(PrayerName prayer) =>
      saveAlarmPreference != null &&
      _alarmPreferences.containsKey(prayer) &&
      !alarmSaving(prayer);

  Future<void> toggleAlarm(PrayerName prayer) async {
    if (!canToggleAlarm(prayer)) return;
    final value = _alarmPreferences[prayer]!;
    _savingAlarms.add(prayer);
    notifyListeners();
    try {
      final updated = value.copyWith(enabled: !value.enabled);
      await saveAlarmPreference!(updated);
      _alarmPreferences[prayer] = updated;
      if (!_disposed) notifyListeners();
      await refresh();
    } finally {
      _savingAlarms.remove(prayer);
      if (!_disposed) notifyListeners();
    }
  }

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
    final seconds = nextPrayer?.displayedAlarmTime?.difference(now).inSeconds;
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
      _previous = _date(day) == _date(nextDay) ? today : [];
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
    final upcoming =
        [..._previous, ...today, ..._tomorrow].where((prayer) {
          final due = prayer.displayedAlarmTime;
          return due != null &&
              !due.isBefore(now) &&
              prayer.status != PrayerStatus.confirmed &&
              prayer.status != PrayerStatus.missed;
        }).toList()..sort(
          (a, b) => a.displayedAlarmTime!.compareTo(b.displayedAlarmTime!),
        );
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

  Future<void> refresh({bool updateLocation = false}) {
    if (_disposed) return Future.value();
    final active = _refreshing;
    if (active != null) {
      // A save can finish after an active read took its snapshot. Reload once
      // that read finishes so returning home never drops the newer request.
      return active.then((_) => refresh(updateLocation: updateLocation));
    }
    return _refreshing = _refresh(updateLocation: updateLocation)
        .whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh({required bool updateLocation}) async {
    _loading = true;
    _updateTime();
    notifyListeners();
    final scheduler = scheduleService;
    final source = database ?? scheduler?.database ?? DatabaseHelper.instance;
    try {
      final savedSettings = await source.getCalculationSettings();
      await _readSaved(source, savedSettings);
      if (_disposed) return;
      _updateTime();
      notifyListeners();

      Object? preferencesError;
      final loadPreferences = loadAlarmPreferences;
      if (loadPreferences != null) {
        try {
          final preferences = await loadPreferences();
          _alarmPreferences = {
            for (final value in preferences) value.prayer: value,
          };
          await _readSaved(source, savedSettings);
          if (_disposed) return;
          _updateTime();
          notifyListeners();
        } catch (error) {
          preferencesError = error;
        }
      }
      var settings = savedSettings;
      if (scheduler != null) {
        try {
          settings =
              await scheduler.refresh(
                _usesAppClock ? AppClock.instance.now() : _clock(),
                updateLocation: updateLocation,
                requestPermission: false, // Permission setup and explicit Settings actions own prompts.
              ) ??
              savedSettings;
          scheduleError = scheduler.locationError;
        } catch (error) {
          scheduleError = error;
          settings = await source.getCalculationSettings() ?? savedSettings;
        }
        await _readSaved(source, settings);
      }
      loadError = preferencesError;
    } catch (error) {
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

  Future<void> _readSaved(
    DatabaseHelper source,
    PrayerCalculationSettings? settings,
  ) async {
    final instant = _clock();
    final time = settings?.atLocation(instant) ?? instant;
    final day = DateTime(time.year, time.month, time.day);
    final tomorrow = DateTime(day.year, day.month, day.day + 1);
    final previous = DateTime(day.year, day.month, day.day - 1);
    final rows = await Future.wait([
      source.getPrayerSchedule(_date(day)),
      source.getPrayerInstances(_date(day)),
      source.getPrayerSchedule(_date(tomorrow)),
      source.getPrayerInstances(_date(tomorrow)),
      source.getPrayerSchedule(_date(previous)),
      source.getPrayerInstances(_date(previous)),
    ]);
    if (_disposed) return;
    _locationSettings = settings;
    final prayerTimes = {
      for (final day in [rows[0], rows[2], rows[4]])
        for (final row in day)
          '${row['date']}/${row['prayer_name']}': _time(
            row['effective_time'],
            settings,
          ),
    };
    today = _prayers(
      rows[0],
      rows[1],
      settings,
      _alarmPreferences,
      prayerTimes,
    );
    _tomorrow = _prayers(
      rows[2],
      rows[3],
      settings,
      _alarmPreferences,
      prayerTimes,
    );
    _previous = _prayers(
      rows[4],
      rows[5],
      settings,
      _alarmPreferences,
      prayerTimes,
    );
    _lastLoadedDay = day;
    try {
      daylight = settings == null
          ? null
          : PrayerScheduleService.daylightFor(time, settings);
    } catch (_) {
      daylight = null;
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
    Map<PrayerName, PrayerAlarmConfig> preferences,
    Map<String, DateTime?> prayerTimes,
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
          hasStarted:
              ((outcomes[name.storedValue]?['fire_count'] as num?)?.toInt() ??
                  0) >
              0,
          configuredAlarmTime: _configuredTime(
            times[name.storedValue],
            name,
            preferences[name],
            prayerTimes,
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

  /// A processed instance has no pending alarm, but today's row still reflects
  /// the current setting. This display value never rewrites the saved outcome.
  static DateTime? _configuredTime(
    Map<String, Object?>? row,
    PrayerName prayer,
    PrayerAlarmConfig? config,
    Map<String, DateTime?> prayerTimes,
    PrayerCalculationSettings? settings,
  ) {
    if (row == null || config == null) return null;
    final base = _time(row['effective_time'], settings);
    if (base == null) return null;
    final date = DateTime.parse(row['date'] as String);
    final nextDate = prayer == PrayerName.isha
        ? _date(DateTime.utc(date.year, date.month, date.day + 1))
        : row['date'];
    final nextPrayer =
        PrayerName.values[(prayer.index + 1) % PrayerName.values.length];
    var end = prayerTimes['$nextDate/${nextPrayer.storedValue}'];
    if (prayer == PrayerName.fajr) {
      final sunrise = _time(row['sunrise_time'], settings);
      if (sunrise != null && (end == null || sunrise.isBefore(end))) {
        end = sunrise;
      }
    }
    final requested = base.add(Duration(minutes: config.offset));
    if (end == null) return requested;
    final beforeEnd = end.subtract(const Duration(minutes: 1));
    final limit = beforeEnd.isBefore(base) ? base : beforeEnd;
    return requested.isAfter(limit) ? limit : requested;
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
