import 'package:flutter/material.dart';

import '../data/prayer_values.dart';

abstract final class PrayerResponseColors {
  static const _colors = {
    ResponseBucket.brightGreen: Color(0xFF00FF00),
    ResponseBucket.greenYellow: Color(0xFF40FF00),
    ResponseBucket.yellowGreen: Color(0xFF80FF00),
    ResponseBucket.limeYellow: Color(0xFFBFFF00),
    ResponseBucket.yellow: Color(0xFFFFFF00),
    ResponseBucket.red: Color(0xFFFF0000),
  };

  static Color? forBucket(ResponseBucket? bucket) => _colors[bucket];
}
