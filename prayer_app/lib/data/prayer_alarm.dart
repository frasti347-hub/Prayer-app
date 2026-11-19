import 'prayer_values.dart';

const maxAlarmOffsetMinutes = 120;

/// Resolve a clock selection to elapsed minutes in the prayer's timezone.
/// Searching instants handles midnight, skipped hours and repeated DST hours.
/// A repeated clock time keeps the existing offset when possible.
int? alarmOffsetMinutes(
  DateTime prayerTime,
  DateTime alarmTime, {
  int? preferredOffset,
}) {
  bool matches(int offset) {
    if (offset.abs() > maxAlarmOffsetMinutes) return false;
    final candidate = prayerTime.add(Duration(minutes: offset));
    return candidate.hour == alarmTime.hour &&
        candidate.minute == alarmTime.minute;
  }

  if (preferredOffset != null && matches(preferredOffset)) {
    return preferredOffset;
  }
  for (var minutes = 0; minutes <= maxAlarmOffsetMinutes; minutes++) {
    if (matches(minutes)) return minutes;
    if (minutes > 0 && matches(-minutes)) return -minutes;
  }
  // No supported offset reaches this clock time, including a skipped DST hour.
  return null;
}

class PrayerAlarmConfig {
  const PrayerAlarmConfig({
    required this.prayer,
    this.enabled = true,
    this.offset = 0,
    this.ringtone = '',
    this.ringtoneName = 'Default alarm sound',
  });
  factory PrayerAlarmConfig.fromMap(Map<Object?, Object?> map) =>
      PrayerAlarmConfig(
        prayer: PrayerName.fromStored(map['prayer']),
        enabled: map['enabled'] != false,
        offset: (map['offset'] as num?)?.toInt() ?? 0,
        ringtone: map['ringtone'] as String? ?? '',
        ringtoneName: map['ringtoneName'] as String? ?? 'Default alarm sound',
      );
  final PrayerName prayer;
  final bool enabled;
  final int offset;
  final String ringtone, ringtoneName;

  /// The daily configured time, independent of a delayed reminder's due time.
  /// Match the native scheduler's cap at one minute before the window ends.
  DateTime alarmTimeFor(UpcomingPrayerAlarm alarm) {
    final requested = alarm.prayerTime.add(Duration(minutes: offset));
    final end = alarm.end;
    if (end == null) return requested;
    final beforeEnd = end.subtract(const Duration(minutes: 1));
    final limit = beforeEnd.isBefore(alarm.prayerTime)
        ? alarm.prayerTime
        : beforeEnd;
    return requested.isAfter(limit) ? limit : requested;
  }

  String get timingLabel => offset == 0
      ? 'At prayer time'
      : '${offset.abs()} min ${offset < 0 ? 'before' : 'after'}';
  Map<String, Object> toMap() => {
    'prayer': prayer.storedValue,
    'enabled': enabled,
    'offset': offset,
    'ringtone': ringtone,
  };
  PrayerAlarmConfig copyWith({
    bool? enabled,
    int? offset,
    String? ringtone,
    String? ringtoneName,
  }) => PrayerAlarmConfig(
    prayer: prayer,
    enabled: enabled ?? this.enabled,
    offset: offset ?? this.offset,
    ringtone: ringtone ?? this.ringtone,
    ringtoneName: ringtoneName ?? this.ringtoneName,
  );
}

class UpcomingPrayerAlarm {
  const UpcomingPrayerAlarm({
    this.id,
    required this.prayer,
    required this.date,
    required this.due,
    required this.prayerTime,
    this.end,
    this.sunrise,
    this.snoozed = false,
    this.adjusted = false,
    this.scheduled = false,
    this.followup = false,
  });
  factory UpcomingPrayerAlarm.fromMap(Map<Object?, Object?> map) {
    DateTime? time(String key) => map[key] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            (map[key] as num).toInt(),
            isUtc: true,
          );
    return UpcomingPrayerAlarm(
      id: (map['id'] as num?)?.toInt(),
      prayer: PrayerName.fromStored(map['prayer']),
      date: map['date'] as String,
      due: time('due')!,
      prayerTime: time('prayerTime')!,
      end: time('end'),
      sunrise: time('sunrise'),
      snoozed: map['snoozed'] == true,
      adjusted: map['adjusted'] == true,
      scheduled: map['scheduled'] == true,
      followup: map['kind'] == 'followup',
    );
  }
  /// The prayer instance this alarm belongs to, used to log it early.
  final int? id;
  final PrayerName prayer;
  final String date;
  final DateTime due, prayerTime;
  final DateTime? end, sunrise;
  final bool snoozed, adjusted, scheduled, followup;
}

class AlarmOverview {
  const AlarmOverview({required this.preferences, required this.upcoming});
  factory AlarmOverview.fromMap(Map<Object?, Object?> map) => AlarmOverview(
    preferences: ((map['preferences'] as List?) ?? [])
        .map(
          (r) =>
              PrayerAlarmConfig.fromMap(Map<Object?, Object?>.from(r as Map)),
        )
        .toList(),
    upcoming: ((map['upcoming'] as List?) ?? [])
        .map(
          (r) =>
              UpcomingPrayerAlarm.fromMap(Map<Object?, Object?>.from(r as Map)),
        )
        .toList(),
  );
  final List<PrayerAlarmConfig> preferences;
  final List<UpcomingPrayerAlarm> upcoming;
}

class AlarmRingtone {
  const AlarmRingtone(this.uri, this.name);
  final String uri, name;
}
