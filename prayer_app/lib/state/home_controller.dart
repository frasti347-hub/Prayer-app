import 'package:flutter/foundation.dart';

import '../config/debug_time.dart';
import '../data/database_helper.dart';
import '../data/home_artwork.dart';
import '../data/prayer_values.dart';
import '../services/app_clock.dart';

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

/// Reads local scheduling data without creating schedules or changing outcomes.
class HomeController extends ChangeNotifier {
  HomeController({this.database, DateTime Function()? clock})
    : _clock = clock ?? _appTime,
      _usesAppClock = clock == null {
    now = _clock();
  }

  final DatabaseHelper? database;
  final DateTime Function() _clock;
  final bool _usesAppClock;
  static DateTime _appTime() => DebugTime.apply(AppClock.instance.now());
  late DateTime now;
  List<HomePrayer> today = [
    for (final prayer in PrayerName.values) HomePrayer(name: prayer),
  ];
  HomePrayer? nextPrayer;
  Object? loadError;
  DateTime? _lastLoadedDay;
  bool _loading = false;
  bool _disposed = false;

  HomeArtwork get artwork {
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
      now: now,
      fajr: prayerTime(PrayerName.fajr),
      asr:
          prayerTime(PrayerName.asr) ??
          previewBoundary(DebugTime.previewAsrHour),
      isha:
          prayerTime(PrayerName.isha) ??
          previewBoundary(DebugTime.previewIshaHour),
    );
  }

  Future<void> refresh() async {
    if (_loading || _disposed) return;
    _loading = true;
    final time = _clock();
    final day = DateTime(time.year, time.month, time.day);
    final tomorrow = DateTime(time.year, time.month, time.day + 1);
    try {
      final source = database ?? DatabaseHelper.instance;
      final rows = await Future.wait([
        source.getPrayerSchedule(_date(day)),
        source.getPrayerInstances(_date(day)),
        source.getPrayerSchedule(_date(tomorrow)),
        source.getPrayerInstances(_date(tomorrow)),
      ]);
      if (_disposed) return;
      now = time;
      today = _prayers(rows[0], rows[1]);
      final upcoming = [...today, ..._prayers(rows[2], rows[3])].where((
        prayer,
      ) {
        final due = prayer.effectiveTime;
        return due != null &&
            !due.isBefore(time) &&
            prayer.status != PrayerStatus.confirmed &&
            prayer.status != PrayerStatus.missed;
      }).toList()..sort((a, b) => a.effectiveTime!.compareTo(b.effectiveTime!));
      nextPrayer = upcoming.isEmpty ? null : upcoming.first;
      loadError = null;
    } catch (error) {
      // Retain the last readable data; the home design has no error-message UI.
      if (_disposed) return;
      now = time;
      loadError = error;
      if (_date(day) != _date(_lastLoadedDay ?? day)) {
        today = [for (final p in PrayerName.values) HomePrayer(name: p)];
        nextPrayer = null;
      }
    } finally {
      _loading = false;
      if (!_disposed) {
        if (loadError == null) _lastLoadedDay = day;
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
  ) {
    final times = {for (final row in schedule) row['prayer_name']: row};
    final outcomes = {for (final row in instances) row['prayer_name']: row};
    return [
      for (final name in PrayerName.values)
        HomePrayer(
          name: name,
          calculatedTime: _time(times[name.storedValue]?['calculated_time']),
          effectiveTime: _time(times[name.storedValue]?['effective_time']),
          nextAlarmAt: _time(outcomes[name.storedValue]?['next_alarm_at']),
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

  static DateTime? _time(Object? value) => value is int
      ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true).toLocal()
      : null;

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
