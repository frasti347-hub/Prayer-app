import 'package:timezone/timezone.dart' as tz;

enum HomeArtwork {
  dawn('Images/homepage-dawn.png'),
  daytime('Images/homepage-daytime.png'),
  evening('Images/homepage-evening.png'),
  night('Images/homepage-night.png');

  const HomeArtwork(this.asset);
  final String asset;
}

HomeArtwork artworkForTime({
  required DateTime now,
  DateTime? fajr,
  DateTime? sunrise,
  DateTime? asr,
  DateTime? isha,
}) {
  // Use the actual prayer times, not a delayed alarm or manual alarm override.
  // Before a location is available, the artwork uses a schematic 6/16/20 cycle.
  // Actual prayer times replace those boundaries once calculated. Dawn needs
  // a real sunrise, so it only appears once the location is known.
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
  if (sunrise != null && now.isBefore(sunrise)) return HomeArtwork.dawn;
  return !now.isBefore(evening) ? HomeArtwork.evening : HomeArtwork.daytime;
}
