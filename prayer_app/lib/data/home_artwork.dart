import 'package:timezone/timezone.dart' as tz;

enum HomeArtwork {
  daytime('Images/kaaba_palms-daytime.png'),
  evening('Images/kaaba_palms-evening.png'),
  night('Images/kaaba_palms-night.png');

  const HomeArtwork(this.asset);
  final String asset;
}

HomeArtwork artworkForTime({
  required DateTime now,
  DateTime? fajr,
  DateTime? asr,
  DateTime? isha,
}) {
  // Use the actual prayer times, not a delayed alarm or manual alarm override.
  // Before a location is available, the artwork uses a schematic 6/16/20 cycle.
  // Actual prayer times replace those boundaries once calculated.
  DateTime wallTime(int hour) => now is tz.TZDateTime
      ? tz.TZDateTime(now.location, now.year, now.month, now.day, hour)
      : now.isUtc
      ? DateTime.utc(now.year, now.month, now.day, hour)
      : DateTime(now.year, now.month, now.day, hour);
  final morning = fajr ?? wallTime(6);
  final evening = asr ?? wallTime(16);
  final night = isha ?? wallTime(20);
  if (now.isBefore(morning) || !now.isBefore(night)) {
    return HomeArtwork.night;
  }
  return !now.isBefore(evening) ? HomeArtwork.evening : HomeArtwork.daytime;
}
