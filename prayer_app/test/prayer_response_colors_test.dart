import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/theme/prayer_response_colors.dart';

void main() {
  test('delay colors progress from saturated green to yellow without blue', () {
    final hues = <double>[];
    for (final bucket in ResponseBucket.values.where(
      (b) => b != ResponseBucket.red,
    )) {
      final color = HSVColor.fromColor(PrayerResponseColors.forBucket(bucket)!);
      expect(color.saturation, 1);
      expect(color.value, 1);
      hues.add(color.hue);
    }
    expect(hues.length, 5);
    expect(hues.first, 120);
    expect(hues.last, 60);
    for (var i = 1; i < hues.length; i++) {
      expect(hues[i], lessThan(hues[i - 1]));
    }
    expect(
      PrayerResponseColors.forBucket(ResponseBucket.red),
      const Color(0xFFFF0000),
    );
    expect(PrayerResponseColors.forBucket(null), isNull);
  });
}
