import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

enum PrayerCalculationMethod {
  muslimWorldLeague('Muslim World League'),
  karachi('Karachi'),
  egyptian('Egyptian'),
  northAmerica('North America (ISNA)'),
  ummAlQura('Umm al-Qura, Makkah');

  const PrayerCalculationMethod(this.label);
  final String label;
}

enum PrayerMadhab {
  shafi('Shafi, Maliki, Hanbali'),
  hanafi('Hanafi');

  const PrayerMadhab(this.label);
  final String label;
}

/// Location and calculation choices survive app restarts and work offline.
class PrayerCalculationSettings {
  PrayerCalculationSettings({
    required this.latitude,
    required this.longitude,
    required this.timeZone,
    this.method = PrayerCalculationMethod.muslimWorldLeague,
    this.madhab = PrayerMadhab.shafi,
  }) {
    if (!latitude.isFinite || latitude < -90 || latitude > 90) {
      throw ArgumentError.value(latitude, 'latitude');
    }
    if (!longitude.isFinite || longitude < -180 || longitude > 180) {
      throw ArgumentError.value(longitude, 'longitude');
    }
    PrayerTimeZones.location(timeZone);
  }

  final double latitude;
  final double longitude;
  final String timeZone;
  final PrayerCalculationMethod method;
  final PrayerMadhab madhab;

  PrayerCalculationSettings withCalculation(
    PrayerCalculationMethod method,
    PrayerMadhab madhab,
  ) => PrayerCalculationSettings(
    latitude: latitude,
    longitude: longitude,
    timeZone: timeZone,
    method: method,
    madhab: madhab,
  );

  DateTime atLocation(DateTime instant) =>
      tz.TZDateTime.from(instant, PrayerTimeZones.location(timeZone));

  @override
  bool operator ==(Object other) =>
      other is PrayerCalculationSettings &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.timeZone == timeZone &&
      other.method == method &&
      other.madhab == madhab;

  @override
  int get hashCode =>
      Object.hash(latitude, longitude, timeZone, method, madhab);
}

abstract final class PrayerTimeZones {
  static bool _initialized = false;

  static tz.Location location(String name) {
    initialize();
    return tz.getLocation(name);
  }

  static void initialize() {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    _initialized = true;
  }
}
