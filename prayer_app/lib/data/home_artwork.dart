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
  DateTime? maghrib,
  DateTime? isha,
}) {
  // Use the actual prayer times, not a delayed alarm or manual alarm override.
  // Until Fajr is available, use 6 am as the morning boundary. Night starts at
  // saved Maghrib or Isha; neither prayer time is guessed when data is missing.
  final morning = fajr ?? DateTime(now.year, now.month, now.day, 6);
  if (now.isBefore(morning) ||
      (maghrib != null && !now.isBefore(maghrib)) ||
      (isha != null && !now.isBefore(isha))) {
    return HomeArtwork.night;
  }
  final evening = DateTime(now.year, now.month, now.day, 17);
  return now.isBefore(evening) ? HomeArtwork.daytime : HomeArtwork.evening;
}
