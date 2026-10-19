import 'prayer_values.dart';

class PrayerAlarmConfig {
  const PrayerAlarmConfig({
    required this.prayer,
    this.enabled = true,
    this.offset = 0,
    this.snooze = 10,
    this.ringtone = '',
    this.ringtoneName = 'Default alarm sound',
  });
  factory PrayerAlarmConfig.fromMap(Map<Object?, Object?> map) =>
      PrayerAlarmConfig(
        prayer: PrayerName.values.firstWhere(
          (p) => p.storedValue == map['prayer'],
        ),
        enabled: map['enabled'] != false,
        offset: (map['offset'] as num?)?.toInt() ?? 0,
        snooze: (map['snooze'] as num?)?.toInt() ?? 10,
        ringtone: map['ringtone'] as String? ?? '',
        ringtoneName: map['ringtoneName'] as String? ?? 'Default alarm sound',
      );
  final PrayerName prayer;
  final bool enabled;
  final int offset, snooze;
  final String ringtone, ringtoneName;
  String get timingLabel => offset == 0
      ? 'At prayer time'
      : '${offset.abs()} min ${offset < 0 ? 'before' : 'after'}';
  Map<String, Object> toMap() => {
    'prayer': prayer.storedValue,
    'enabled': enabled,
    'offset': offset,
    'snooze': snooze,
    'ringtone': ringtone,
  };
  PrayerAlarmConfig copyWith({
    bool? enabled,
    int? offset,
    int? snooze,
    String? ringtone,
    String? ringtoneName,
  }) => PrayerAlarmConfig(
    prayer: prayer,
    enabled: enabled ?? this.enabled,
    offset: offset ?? this.offset,
    snooze: snooze ?? this.snooze,
    ringtone: ringtone ?? this.ringtone,
    ringtoneName: ringtoneName ?? this.ringtoneName,
  );
}

class UpcomingPrayerAlarm {
  const UpcomingPrayerAlarm({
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
      prayer: PrayerName.values.firstWhere(
        (p) => p.storedValue == map['prayer'],
      ),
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
