import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_alarm.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
import 'package:prayer_app/data/prayer_values.dart';

void main() {
  test(
    'legacy snooze defaults are ignored and never saved in alarm settings',
    () {
      final config = PrayerAlarmConfig.fromMap({
        'prayer': 'Fajr',
        'offset': 4,
        'snooze': 37,
      });
      expect(config.offset, 4);
      expect(config.toMap(), isNot(contains('snooze')));
    },
  );

  test('clock selections produce signed offsets at minute precision', () {
    final prayer = DateTime(2026, 10, 19, 18, 2);
    for (final (hour, minute, expected) in [
      (18, 12, 10),
      (17, 47, -15),
      (18, 25, 23),
      (18, 2, 0),
    ]) {
      expect(
        alarmOffsetMinutes(prayer, DateTime(2026, 10, 19, hour, minute)),
        expected,
      );
    }
  });

  test('clock offsets cross midnight in either direction', () {
    expect(
      alarmOffsetMinutes(
        DateTime(2026, 10, 19, 23, 55),
        DateTime(2026, 10, 19, 0, 5),
      ),
      10,
    );
    expect(
      alarmOffsetMinutes(
        DateTime(2026, 10, 19, 0, 5),
        DateTime(2026, 10, 19, 23, 50),
      ),
      -15,
    );
  });

  test('the signed offset is saved with its own prayer configuration', () {
    final maghrib = PrayerAlarmConfig(prayer: PrayerName.maghrib, offset: 23);
    final saved = PrayerAlarmConfig.fromMap(maghrib.toMap());
    expect(saved.prayer, PrayerName.maghrib);
    expect(saved.offset, 23);
    expect(const PrayerAlarmConfig(prayer: PrayerName.asr).offset, 0);
  });

  test(
    'clock selections use elapsed minutes across daylight-saving changes',
    () {
      final helsinki = PrayerCalculationSettings(
        latitude: 60.1699,
        longitude: 24.9384,
        timeZone: 'Europe/Helsinki',
      );
      final prayer = helsinki.atLocation(DateTime.utc(2026, 3, 29, 1, 30));
      expect((prayer.hour, prayer.minute), (4, 30));
      expect(alarmOffsetMinutes(prayer, DateTime(2026, 3, 29, 1, 30)), -120);
      expect(alarmOffsetMinutes(prayer, DateTime(2026, 3, 29, 2, 30)), -60);
      expect(alarmOffsetMinutes(prayer, DateTime(2026, 3, 29, 3, 30)), isNull);
    },
  );

  test('repeated daylight-saving hours preserve the saved offset', () {
    final newYork = PrayerCalculationSettings(
      latitude: 40.7128,
      longitude: -74.006,
      timeZone: 'America/New_York',
    );
    final prayer = newYork.atLocation(DateTime.utc(2026, 11, 1, 5, 15));
    final repeatedTime = DateTime(2026, 11, 1, 1, 15);
    expect(alarmOffsetMinutes(prayer, repeatedTime), 0);
    expect(alarmOffsetMinutes(prayer, repeatedTime, preferredOffset: 60), 60);
  });

  test('unreachable clock selections exceed the supported offset range', () {
    expect(
      alarmOffsetMinutes(
        DateTime(2026, 10, 19, 18, 2),
        DateTime(2026, 10, 19, 20, 3),
      ),
      isNull,
    );
  });
}
