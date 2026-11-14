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
  limeYellow('lime_yellow'),
  yellow('yellow'),
  red('red');

  const ResponseBucket(this.storedValue);
  final String storedValue;

  static ResponseBucket fromStored(Object? value) =>
      values.firstWhere((bucket) => bucket.storedValue == value);
}
