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
  // Until Fajr is available, use 6 am as the morning boundary. Evening spans
  // Asr and Maghrib; Isha marks Maghrib's end and the switch to night.
  final morning = fajr ?? DateTime(now.year, now.month, now.day, 6);
  if (now.isBefore(morning) || (isha != null && !now.isBefore(isha))) {
    return HomeArtwork.night;
  }
  return asr != null && !now.isBefore(asr)
      ? HomeArtwork.evening
      : HomeArtwork.daytime;
}
