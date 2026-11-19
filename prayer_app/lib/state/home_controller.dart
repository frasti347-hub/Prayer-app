import 'package:flutter/foundation.dart';

import '../config/debug_time.dart';
import '../data/database_helper.dart';
import '../data/prayer_alarm.dart';
import '../data/prayer_calculation_settings.dart';
import '../data/prayer_history.dart';
import '../data/home_artwork.dart';
import '../data/prayer_values.dart';
import '../data/sky_cycle.dart';
import '../services/app_clock.dart';
import '../services/backend_services.dart';
import '../services/prayer_alarm_service.dart';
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
    // A missed row may instead be unanswered (alarm off) or answered later.
    if (status == PrayerStatus.missed) {
      return responseBucket ?? ResponseBucket.red;
    }
    return status == PrayerStatus.confirmed ? responseBucket : null;
  }
}

typedef DailyPrayerProgress = ({int completed, int occurred});

/// Builds schedules when connected, then reads the saved times and outcomes.
class HomeController extends ChangeNotifier {
  HomeController({
    this.database,
    this.scheduleService,
    this.loadAlarmPreferences,
    this.loadAlarmStatus,
    this.saveAlarmPreference,
    String? Function()? accountId,
    DateTime Function()? clock,
    DateTime Function(DateTime instant)? displayTime,
  }) : _accountId = accountId ?? _signedInAccount,
       _clock = clock ?? _appTime,
       _display = displayTime ?? _phoneTime,
       _usesAppClock = clock == null {
    now = _clock();
  }

  final DatabaseHelper? database;
  final PrayerScheduleService? scheduleService;
  final Future<List<PrayerAlarmConfig>> Function()? loadAlarmPreferences;
  final Future<AlarmDeliveryStatus> Function()? loadAlarmStatus;
  final Future<void> Function(PrayerAlarmConfig)? saveAlarmPreference;
  final DateTime Function() _clock;

  /// The signed-in account. Its outcomes are the only ones Home shows.
  final String? Function() _accountId;
  static String? _signedInAccount() => BackendServices.auth?.userId;

  /// Home shows times and decides "today" in the phone's time zone. The saved
  /// location's zone only decides which prayer calendar day a schedule is.
  final DateTime Function(DateTime instant) _display;
  final bool _usesAppClock;
  static DateTime _appTime() => AppClock.instance.now();
  static DateTime _phoneTime(DateTime instant) => instant.toLocal();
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
  // From the last complete Android read; a failed read keeps it.
  Set<AlarmAccess> _missingAccess = const {};
  int _accessReads = 0;

  /// Alarm-critical access that is off while a prayer alarm is on.
  Set<AlarmAccess> get blockedAlarmAccess =>
      _alarmPreferences.values.any((config) => config.enabled)
      ? _missingAccess
      : const {};
  // The rows today, _tomorrow, and _previous were built from; null once a
  // day rollover shifts those lists away from them.
  List<List<Map<String, Object?>>>? _savedRows;
  (String, PrayerCalculationSettings)? _daylightKey;
  bool _loading = false;
  Future<void>? _refreshing;
  bool get isLoading => _loading;

  /// Today's completed prayers out of those whose scheduled time has arrived.
  /// Derived from the existing saved snapshot and clock, so it cannot become
  /// stale after a refresh, time change, or day rollover. No storage reads.
  DailyPrayerProgress get todayProgress {
    var completed = 0;
    var occurred = 0;
    for (final prayer in today) {
      final due = prayer.effectiveTime;
      if (due == null || due.isAfter(now)) continue;
      occurred++;
      if (prayer.status == PrayerStatus.confirmed) completed++;
    }
    return (completed: completed, occurred: occurred);
  }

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
    final previousProgress = todayProgress;
    _updateTime();
    if (previousMinute != now.millisecondsSinceEpoch ~/ 60000 ||
        previousPrayer != nextPrayer ||
        previousCountdown != _countdownMinutes ||
        previousArtwork != artwork ||
        previousToday != today ||
        previousProgress != todayProgress) {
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
    now = _display(instant);
    final loadedDay = _lastLoadedDay;
    final day = DateTime(now.year, now.month, now.day);
    final dayKey = historyDateKey(day);
    if (loadedDay != null && dayKey != historyDateKey(loadedDay)) {
      final rolledForward =
          dayKey ==
          historyDateKey(
            DateTime(loadedDay.year, loadedDay.month, loadedDay.day + 1),
          );
      _previous = rolledForward ? today : [];
      today = rolledForward && _tomorrow.isNotEmpty
          ? _tomorrow
          : [for (final prayer in PrayerName.values) HomePrayer(name: prayer)];
      _tomorrow = [];
      _savedRows = null;
      _lastLoadedDay = day;
      _updateDaylight(now);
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

  /// When the stretch leading to [nextPrayer] began: the latest prayer time
  /// already passed, reaching back to yesterday just after midnight.
  DateTime? get previousPrayerAt {
    DateTime? latest;
    for (final prayer in [..._previous, ...today, ..._tomorrow]) {
      final time = prayer.effectiveTime;
      if (time == null || time.isAfter(now)) continue;
      if (latest == null || time.isAfter(latest)) latest = time;
    }
    return latest;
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
      sunrise: daylight?.sunrise,
      asr:
          prayerTime(PrayerName.asr) ??
          previewBoundary(DebugTime.previewAsrHour),
      isha:
          prayerTime(PrayerName.isha) ??
          previewBoundary(DebugTime.previewIshaHour),
    );
  }

  /// Reads only what is already saved, so startup can draw Home in its first
  /// frame. [refresh] still follows to update the location and schedules.
  Future<void> loadSaved() async {
    if (_disposed) return;
    final source =
        database ?? scheduleService?.database ?? DatabaseHelper.instance;
    try {
      final preferences = loadAlarmPreferences
          ?.call()
          .then<List<PrayerAlarmConfig>?>(
            (value) => value,
            onError: (Object _) => null,
          );
      final settings = await source.getCalculationSettings();
      final saved = _readSaved(source, settings);
      final configs = await preferences;
      if (configs != null) {
        _alarmPreferences = {for (final value in configs) value.prayer: value};
      }
      await saved;
      if (_disposed) return;
      _applySaved();
      _updateTime();
      notifyListeners();
    } catch (_) {
      // The refresh that follows reports storage problems.
    }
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
          if (_disposed) return;
          // A day rollover while preferences loaded discards the old rows.
          _updateTime();
          if (_savedRows == null) {
            await _readSaved(source, savedSettings);
            if (_disposed) return;
          } else {
            _applySaved();
          }
          _updateTime();
          notifyListeners();
        } catch (error) {
          preferencesError = error;
        }
      }
      // Before the schedule refresh, which can wait on location.
      await _readAlarmAccess();
      if (_disposed) return;
      notifyListeners();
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

  /// Rereads alarm access alone, so returning from Android settings never
  /// waits behind a refresh that is still waiting on location.
  Future<void> recheckAlarmAccess() async {
    if (_disposed) return;
    await _readAlarmAccess();
    if (!_disposed) notifyListeners();
  }

  Future<void> _readAlarmAccess() async {
    final load = loadAlarmStatus;
    if (load == null) return;
    final read = ++_accessReads;
    try {
      final status = await load();
      // A recheck can overlap a refresh; only the newest read counts.
      if (read == _accessReads && status.checked) {
        _missingAccess = status.missing;
      }
    } catch (_) {
      // Unknown is not granted and not missing: keep the last answer.
    }
  }

  Future<void> _readSaved(
    DatabaseHelper source,
    PrayerCalculationSettings? settings,
  ) async {
    final instant = _clock();
    final time = _display(instant);
    final day = DateTime(time.year, time.month, time.day);
    final tomorrow = DateTime(day.year, day.month, day.day + 1);
    final previous = DateTime(day.year, day.month, day.day - 1);
    final rows = await Future.wait([
      source.getPrayerSchedule(historyDateKey(day)),
      source.getPrayerInstances(historyDateKey(day)),
      source.getPrayerSchedule(historyDateKey(tomorrow)),
      source.getPrayerInstances(historyDateKey(tomorrow)),
      source.getPrayerSchedule(historyDateKey(previous)),
      source.getPrayerInstances(historyDateKey(previous)),
    ]);
    if (_disposed) return;
    _savedRows = rows;
    _locationSettings = settings;
    _lastLoadedDay = day;
    _applySaved();
    _updateDaylight(time);
  }

  /// Shows the saved rows for the account signed in now, without a new read.
  /// Startup reads rows before the backend knows who is signed in.
  void applyAccount() {
    if (_disposed || _savedRows == null) return;
    _applySaved();
    _updateTime();
    notifyListeners();
  }

  /// The phone keeps one row per prayer, shared by every account that signs
  /// in on it. A row that rang or was answered for another account keeps that
  /// account's outcome, so Home leaves it out. An unfired row holds no outcome
  /// and is handed to whoever is signed in when it rings.
  static List<Map<String, Object?>> _ownedBy(
    String? account,
    List<Map<String, Object?>> instances,
  ) => [
    for (final row in instances)
      if (row['history_user_id'] == account ||
          (row['status'] == PrayerStatus.pending.name &&
              ((row['fire_count'] as num?)?.toInt() ?? 0) == 0))
        row,
  ];

  void _applySaved() {
    final saved = _savedRows!;
    final account = _accountId();
    final rows = [
      for (var i = 0; i < saved.length; i++)
        i.isOdd ? _ownedBy(account, saved[i]) : saved[i],
    ];
    final display = _display;
    final prayerTimes = {
      for (final day in [rows[0], rows[2], rows[4]])
        for (final row in day)
          '${row['date']}/${row['prayer_name']}': _time(
            row['effective_time'],
            display,
          ),
    };
    today = _prayers(rows[0], rows[1], display, _alarmPreferences, prayerTimes);
    _tomorrow = _prayers(
      rows[2],
      rows[3],
      display,
      _alarmPreferences,
      prayerTimes,
    );
    _previous = _prayers(
      rows[4],
      rows[5],
      display,
      _alarmPreferences,
      prayerTimes,
    );
  }

  /// Sunrise and sunset only change with the location day and settings.
  void _updateDaylight(DateTime time) {
    final settings = _locationSettings;
    final key = settings == null ? null : (historyDateKey(time), settings);
    if (key == _daylightKey) return;
    _daylightKey = key;
    try {
      final window = settings == null
          ? null
          : PrayerScheduleService.daylightFor(time, settings);
      daylight = window == null
          ? null
          : DaylightWindow(
              sunrise: _display(window.sunrise),
              sunset: _display(window.sunset),
              previousSunset: _display(window.previousSunset),
              nextSunrise: _display(window.nextSunrise),
            );
    } catch (_) {
      daylight = null;
    }
  }

  static List<HomePrayer> _prayers(
    List<Map<String, Object?>> schedule,
    List<Map<String, Object?>> instances,
    DateTime Function(DateTime) display,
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
            display,
          ),
          effectiveTime: _time(
            times[name.storedValue]?['effective_time'],
            display,
          ),
          nextAlarmAt: _time(
            outcomes[name.storedValue]?['next_alarm_at'],
            display,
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
            display,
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
    DateTime Function(DateTime) display,
  ) {
    if (row == null || config == null) return null;
    final base = _time(row['effective_time'], display);
    if (base == null) return null;
    final date = DateTime.parse(row['date'] as String);
    final nextDate = prayer == PrayerName.isha
        ? historyDateKey(DateTime.utc(date.year, date.month, date.day + 1))
        : row['date'];
    final nextPrayer =
        PrayerName.values[(prayer.index + 1) % PrayerName.values.length];
    var end = prayerTimes['$nextDate/${nextPrayer.storedValue}'];
    if (prayer == PrayerName.fajr) {
      final sunrise = _time(row['sunrise_time'], display);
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

  static DateTime? _time(Object? value, DateTime Function(DateTime) display) {
    if (value is! int) return null;
    return display(DateTime.fromMillisecondsSinceEpoch(value, isUtc: true));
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
