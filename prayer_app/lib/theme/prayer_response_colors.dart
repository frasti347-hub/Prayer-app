import 'package:flutter/material.dart';

import '../data/prayer_values.dart';
import 'prayer_theme.dart';

abstract final class PrayerResponseColors {
  static const _colors = {
    ResponseBucket.brightGreen: PrayerColors.green,
    ResponseBucket.greenYellow: Color(0xFF8BCF75),
    ResponseBucket.yellowGreen: Color(0xFFBED064),
    ResponseBucket.yellow: PrayerColors.gold,
    ResponseBucket.red: Color(0xFFD56B6B),
    // Unknown, not a result: a muted blue that reads as "waiting".
    ResponseBucket.alarmOff: Color(0xFF7D93B2),
    // Prayed without an alarm: teal, apart from the reminder greens.
    ResponseBucket.selfReported: Color(0xFF4FB3A9),
  };

  static Color? forBucket(ResponseBucket? bucket) => _colors[bucket];

  /// The daily tally shares the history grid's palette. Three outstanding
  /// prayers use the shade halfway to yellow, keeping four fully yellow.
  static Color forUncompleted(int count) => switch (count.clamp(0, 5)) {
    0 => _colors[ResponseBucket.brightGreen]!,
    1 => _colors[ResponseBucket.greenYellow]!,
    2 => _colors[ResponseBucket.yellowGreen]!,
    3 => Color.lerp(
      _colors[ResponseBucket.yellowGreen],
      _colors[ResponseBucket.yellow],
      .5,
    )!,
    4 => _colors[ResponseBucket.yellow]!,
    _ => _colors[ResponseBucket.red]!,
  };
}
