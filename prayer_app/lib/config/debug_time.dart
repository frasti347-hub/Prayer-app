import 'package:flutter/foundation.dart';

abstract final class DebugTime {
  // null = normal clock. Try 12 for daytime, 17 for evening, or 2 for night.
  // Getters allow edits to be read on the next refresh after hot reload.
  static int? get previewHour => 22;
  static int get previewMinute => 0;

  static DateTime apply(DateTime actualTime) {
    final hour = previewHour;
    // Manual preview time must never affect a release build.
    if (!kDebugMode || hour == null) return actualTime;
    final minute = previewMinute;
    assert(hour >= 0 && hour <= 23);
    assert(minute >= 0 && minute <= 59);
    return DateTime(
      actualTime.year,
      actualTime.month,
      actualTime.day,
      hour,
      minute,
    );
  }
}
