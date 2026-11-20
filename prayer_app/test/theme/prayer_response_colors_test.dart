import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/theme/prayer_response_colors.dart';

void main() {
  double hue(Color color) => HSVColor.fromColor(color).hue;

  test('reminder results run from green to red as replies come later', () {
    const order = [
      ResponseBucket.brightGreen,
      ResponseBucket.greenYellow,
      ResponseBucket.yellowGreen,
      ResponseBucket.yellow,
      ResponseBucket.red,
    ];
    final hues = [
      for (final bucket in order) hue(PrayerResponseColors.forBucket(bucket)!),
    ];
    for (var i = 1; i < hues.length; i++) {
      expect(hues[i], lessThan(hues[i - 1]), reason: '${order[i]}');
    }
  });

  test('every bucket has its own colour and pending has none', () {
    final colors = {
      for (final bucket in ResponseBucket.values)
        PrayerResponseColors.forBucket(bucket),
    };
    expect(colors, hasLength(ResponseBucket.values.length));
    expect(colors, isNot(contains(null)));
    expect(PrayerResponseColors.forBucket(null), isNull);
  });

  test('the daily tally turns from green to red as prayers stay open', () {
    final hues = [
      for (var count = 0; count <= 5; count++)
        hue(PrayerResponseColors.forUncompleted(count)),
    ];
    for (var i = 1; i < hues.length; i++) {
      expect(hues[i], lessThan(hues[i - 1]), reason: '$i outstanding');
    }
    expect(
      PrayerResponseColors.forUncompleted(0),
      PrayerResponseColors.forBucket(ResponseBucket.brightGreen),
    );
    expect(
      PrayerResponseColors.forUncompleted(9),
      PrayerResponseColors.forBucket(ResponseBucket.red),
    );
  });
}
