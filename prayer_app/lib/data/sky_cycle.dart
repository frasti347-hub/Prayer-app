import 'package:timezone/timezone.dart' as tz;

/// Solar boundaries from the same saved location used for prayer calculations.
class DaylightWindow {
  const DaylightWindow({
    required this.sunrise,
    required this.sunset,
    required this.previousSunset,
    required this.nextSunrise,
  });
  final DateTime sunrise;
  final DateTime sunset;
  final DateTime previousSunset;
  final DateTime nextSunrise;
}

/// A schematic passage through daylight or night, not a lunar ephemeris.
class SkyCycle {
  const SkyCycle({
    required this.isNight,
    required this.progress,
    required this.startsAt,
    required this.endsAt,
    required this.sunsetToday,
    required this.isEstimated,
  });
  final bool isNight;
  final double progress;
  final DateTime startsAt;
  final DateTime endsAt;
  final DateTime sunsetToday;
  final bool isEstimated;

  factory SkyCycle.at(DateTime now, {DaylightWindow? daylight}) {
    DateTime wallTime(int day, int hour) => now is tz.TZDateTime
        ? tz.TZDateTime(now.location, now.year, now.month, day, hour)
        : now.isUtc
        ? DateTime.utc(now.year, now.month, day, hour)
        : DateTime(now.year, now.month, day, hour);
    final sunrise = daylight?.sunrise ?? wallTime(now.day, 6);
    final sunset = daylight?.sunset ?? wallTime(now.day, 18);
    final beforeDawn = now.isBefore(sunrise);
    final isNight = beforeDawn || !now.isBefore(sunset);
    final start = beforeDawn
        ? daylight?.previousSunset ?? wallTime(now.day - 1, 18)
        : isNight
        ? sunset
        : sunrise;
    final end = beforeDawn
        ? sunrise
        : isNight
        ? daylight?.nextSunrise ?? wallTime(now.day + 1, 6)
        : sunset;
    final span = end.difference(start).inMilliseconds;
    final progress = span <= 0
        ? 0.0
        : (now.difference(start).inMilliseconds / span).clamp(0.0, 1.0);
    return SkyCycle(
      isNight: isNight,
      progress: progress,
      startsAt: start,
      endsAt: end,
      sunsetToday: sunset,
      isEstimated: daylight == null,
    );
  }
}
