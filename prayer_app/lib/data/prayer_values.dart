/// Declaration order is the daily prayer sequence, including across midnight.
enum PrayerName {
  fajr('Fajr'),
  dhuhr('Dhuhr'),
  asr('Asr'),
  maghrib('Maghrib'),
  isha('Isha');

  const PrayerName(this.storedValue);
  final String storedValue;

  static PrayerName fromStored(Object? value) =>
      values.firstWhere((prayer) => prayer.storedValue == value);
}

enum PrayerStatus { pending, firing, confirmed, missed }

/// Storage labels carry meaning; Flutter colors belong in the presentation layer.
enum ResponseBucket {
  brightGreen('bright_green'),
  greenYellow('green_yellow'),
  yellowGreen('yellow_green'),
  yellow('yellow'),
  red('red'),

  /// The prayer passed with its alarm turned off, so nobody knows yet whether
  /// it was prayed. The user answers it in History.
  alarmOff('alarm_off'),

  /// The user answered an [alarmOff] prayer as prayed.
  selfReported('self_reported');

  const ResponseBucket(this.storedValue);
  final String storedValue;

  /// Only an answered alarm carries a confirmation time.
  bool get hasConfirmationTime => index <= yellow.index;

  static ResponseBucket fromStored(Object? value) =>
      values.firstWhere((bucket) => bucket.storedValue == value);
}
