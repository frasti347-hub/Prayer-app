/// Declaration order is the daily prayer sequence, including across midnight.
enum PrayerName {
  fajr('Fajr'),
  dhuhr('Dhuhr'),
  asr('Asr'),
  maghrib('Maghrib'),
  isha('Isha');

  const PrayerName(this.storedValue);
  final String storedValue;
}

enum PrayerStatus { pending, firing, confirmed, missed }

/// Storage labels carry meaning; Flutter colors belong in the presentation layer.
enum ResponseBucket {
  brightGreen('bright_green'),
  greenYellow('green_yellow'),
  yellowGreen('yellow_green'),
  yellow('yellow'),
  red('red');

  const ResponseBucket(this.storedValue);
  final String storedValue;
}
