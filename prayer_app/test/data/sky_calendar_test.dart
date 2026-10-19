import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/hijri_date.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
import 'package:prayer_app/data/sky_cycle.dart';
import 'package:prayer_app/services/prayer_schedule_service.dart';

void main() {
  test('Hijri dates match independent ICU islamic-civil reference dates', () {
    // Checked with Intl.DateTimeFormat('en-u-ca-islamic-civil', {timeZone:'UTC'}).
    for (final (date, year, month, day) in [
      (DateTime.utc(622, 7, 19), 1, 1, 1),
      (DateTime.utc(2024, 3, 11), 1445, 9, 1),
      (DateTime.utc(2025, 6, 26), 1446, 12, 29),
      (DateTime.utc(2025, 6, 27), 1447, 1, 1),
      (DateTime.utc(2026, 2, 18), 1447, 9, 1),
      (DateTime.utc(2026, 10, 8), 1448, 4, 25),
    ]) {
      final hijri = HijriDate.fromLocalDate(date);
      expect(
        (hijri.year, hijri.month, hijri.day),
        (year, month, day),
        reason: '$date',
      );
    }
  });

  test(
    'Hijri date advances at sunset and stays on that date after midnight',
    () {
      final sunset = DateTime(2026, 10, 8, 18, 3);
      final before = HijriDate.fromLocalDate(
        sunset.subtract(const Duration(seconds: 1)),
        sunset: sunset,
      );
      final at = HijriDate.fromLocalDate(sunset, sunset: sunset);
      final afterMidnight = HijriDate.fromLocalDate(
        DateTime(2026, 10, 9, 0, 1),
        sunset: DateTime(2026, 10, 9, 18, 2),
      );
      expect(before.label, '25 Rabi al-Thani 1448 AH');
      expect(at.label, '26 Rabi al-Thani 1448 AH');
      expect(afterMidnight.label, at.label);
    },
  );

  final window = DaylightWindow(
    sunrise: DateTime.utc(2026, 10, 8, 6),
    sunset: DateTime.utc(2026, 10, 8, 18),
    previousSunset: DateTime.utc(2026, 10, 7, 18),
    nextSunrise: DateTime.utc(2026, 10, 9, 6),
  );
  test('sun traverses daylight and moon traverses both sides of midnight', () {
    for (final (now, night, progress) in [
      (DateTime.utc(2026, 10, 8, 0), true, .5),
      (DateTime.utc(2026, 10, 8, 6), false, 0.0),
      (DateTime.utc(2026, 10, 8, 12), false, .5),
      (DateTime.utc(2026, 10, 8, 17, 59), false, 719 / 720),
      (DateTime.utc(2026, 10, 8, 18), true, 0.0),
      (DateTime.utc(2026, 10, 8, 21), true, .25),
    ]) {
      final cycle = SkyCycle.at(now, daylight: window);
      expect(cycle.isNight, night, reason: '$now');
      expect(cycle.progress, closeTo(progress, .00001));
      expect(cycle.isEstimated, isFalse);
    }
  });

  test(
    'solar boundaries use location timezone and the Adhan solar fixture',
    () {
      final settings = PrayerCalculationSettings(
        latitude: 35.775,
        longitude: -78.6336,
        timeZone: 'America/New_York',
        method: PrayerCalculationMethod.northAmerica,
      );
      final solar = PrayerScheduleService.daylightFor(
        DateTime(2015, 7, 12),
        settings,
      );
      expect((solar.sunrise.hour, solar.sunrise.minute), (6, 8));
      expect((solar.sunset.hour, solar.sunset.minute), (20, 32));
      expect(
        (solar.sunrise.year, solar.sunrise.month, solar.sunrise.day),
        (2015, 7, 12),
      );
      expect(solar.previousSunset.isBefore(solar.sunrise), isTrue);
      expect(solar.nextSunrise.isAfter(solar.sunset), isTrue);
    },
  );

  test('date uses the saved location day rather than the UTC day', () {
    final settings = PrayerCalculationSettings(
      latitude: 24.8607,
      longitude: 67.0011,
      timeZone: 'Asia/Karachi',
    );
    final now = settings.atLocation(DateTime.utc(2026, 10, 8, 20));
    final date = HijriDate.fromLocalDate(now);
    expect(date.label, '26 Rabi al-Thani 1448 AH');
  });

  test('without location the sky is explicitly approximate and bounded', () {
    final noon = SkyCycle.at(DateTime(2026, 10, 8, 12));
    final night = SkyCycle.at(DateTime(2026, 10, 8, 21));
    expect(noon.isEstimated, isTrue);
    expect(noon.progress, .5);
    expect(night.isNight, isTrue);
    expect(night.progress, .25);
  });

  test('estimated solar boundaries preserve the current location timezone', () {
    final settings = PrayerCalculationSettings(
      latitude: 37.422,
      longitude: -122.084,
      timeZone: 'America/Los_Angeles',
    );
    final noon = settings.atLocation(DateTime.utc(2026, 10, 8, 19));
    final sky = SkyCycle.at(noon);
    expect(sky.isNight, isFalse);
    expect(sky.progress, .5);
    expect(sky.startsAt.timeZoneOffset, noon.timeZoneOffset);
  });
}
