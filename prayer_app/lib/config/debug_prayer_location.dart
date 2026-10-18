/// Development-only location preview. Release builds always use the phone GPS.
abstract final class DebugPrayerLocation {
  static const bool enabled = true;
  static const double latitude = 24.8607;
  static const double longitude = 67.0011;
}
