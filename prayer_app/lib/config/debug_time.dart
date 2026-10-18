import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;

abstract final class DebugTime {
  // null = normal clock. Try 12 for daytime, 17 for evening, or 2 for night.
  // Getters allow edits to be read on the next refresh after hot reload.
  static int? get previewHour => null;
  static int get previewMinute => 0;

  // Only for a manual image preview with no saved prayer schedule. These are
  // sample boundaries, not real prayer times, and are never used in release.
  static int get previewAsrHour => 16;
  static int get previewIshaHour => 20;

  static DateTime apply(DateTime actualTime) {
    final hour = previewHour;
    // Manual preview time must never affect a release build.
    if (!kDebugMode || hour == null) return actualTime;
    final minute = previewMinute;
    assert(hour >= 0 && hour <= 23);
    assert(minute >= 0 && minute <= 59);
    if (actualTime is tz.TZDateTime) {
      return tz.TZDateTime(
        actualTime.location,
        actualTime.year,
        actualTime.month,
        actualTime.day,
        hour,
        minute,
      );
    }
    return DateTime(
      actualTime.year,
      actualTime.month,
      actualTime.day,
      hour,
      minute,
    );
  }
}
