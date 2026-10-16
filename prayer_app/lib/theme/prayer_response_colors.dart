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
  };

  static Color? forBucket(ResponseBucket? bucket) => _colors[bucket];
}
