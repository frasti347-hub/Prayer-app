/// Offline tabular Islamic civil calendar, with a sunset day boundary.
/// Epoch and leap-year arithmetic follow the Islamic civil calendar in ICU:
/// https://github.com/unicode-org/icu/blob/main/icu4c/source/i18n/islamcal.cpp
/// Local crescent-sighting dates may differ from this calculated calendar.
class HijriDate {
  const HijriDate({required this.year, required this.month, required this.day});
  final int year;
  final int month;
  final int day;

  static const monthNames = [
    'Muharram',
    'Safar',
    'Rabi al-Awwal',
    'Rabi al-Thani',
    'Jumada al-Awwal',
    'Jumada al-Thani',
    'Rajab',
    "Sha'ban",
    'Ramadan',
    'Shawwal',
    'Dhul Qadah',
    'Dhul Hijjah',
  ];

  factory HijriDate.fromLocalDate(DateTime now, {DateTime? sunset}) {
    final afterSunset = sunset != null && !now.isBefore(sunset);
    // Use location calendar components, not a UTC conversion of the instant.
    final date = DateTime.utc(
      now.year,
      now.month,
      now.day + (afterSunset ? 1 : 0),
    );
    final days = date.difference(DateTime.utc(622, 7, 19)).inDays;
    if (days < 0) throw ArgumentError('Date precedes the Hijri epoch');
    final year = (30 * days + 10646) ~/ 10631;
    var remaining = days - (354 * (year - 1) + (3 + 11 * year) ~/ 30);
    var month = 1;
    while (month < 12) {
      final length = month.isOdd ? 30 : 29;
      if (remaining < length) break;
      remaining -= length;
      month++;
    }
    return HijriDate(year: year, month: month, day: remaining + 1);
  }

  String get label => '$day ${monthNames[month - 1]} $year AH';

  /// The home header already reads as a date, so it drops the era.
  String get shortLabel => '$day ${monthNames[month - 1]} $year';
}
