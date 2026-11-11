import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/config/home_artwork_settings.dart';
import 'package:prayer_app/data/home_artwork.dart';
import 'package:prayer_app/data/moon_phase.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/data/sky_cycle.dart';
import 'package:prayer_app/state/home_controller.dart';
import 'package:prayer_app/widgets/prayer_sky_hero.dart';

double distanceToRect(Offset point, Rect rect) {
  final dx = point.dx < rect.left
      ? rect.left - point.dx
      : point.dx > rect.right
      ? point.dx - rect.right
      : 0.0;
  final dy = point.dy < rect.top
      ? rect.top - point.dy
      : point.dy > rect.bottom
      ? point.dy - rect.bottom
      : 0.0;
  return Offset(dx, dy).distance;
}

void main() {
  group('sky arc', () {
    for (final size in const [
      Size(320, 520),
      Size(340, 520),
      Size(393, 540),
      Size(411, 544),
      Size(480, 520),
      Size(620, 620),
    ]) {
      for (final isNight in [false, true]) {
        test(
          '${isNight ? 'moon' : 'sun'} and its glow never cover the Kaaba at $size',
          () {
            const layout = HomeArtworkSettings.daytime;
            final kaaba = kaabaRect(size, layout);
            for (var step = 0; step <= 100; step++) {
              final painter = SkyPathPainter(
                progress: step / 100,
                isNight: isNight,
                moon: MoonPhase.forHijriDay(14),
                layout: layout,
              );
              final metric = painter.trajectory(size).computeMetrics().first;
              final center = metric
                  .getTangentForOffset(metric.length * step / 100)!
                  .position;
              // The marker's visible glow (sun halo or moon glow) plus a
              // margin, so nothing ever sits on top of the Kaaba.
              final glow = isNight
                  ? 17.0
                  : SkyPathPainter.sunHalo(1 - (step / 100 - .5).abs() * 2);
              expect(
                distanceToRect(center, kaaba),
                greaterThan(glow + 4),
                reason: 'progress ${step / 100}',
              );
            }
          },
        );
      }
    }

    test('the Kaaba box follows the artwork on a 340 x 520 hero', () {
      final kaaba = kaabaRect(
        const Size(340, 520),
        HomeArtworkSettings.daytime,
      );
      expect(kaaba.left, closeTo(103.4, .5));
      expect(kaaba.right, closeTo(236, .5));
      expect(kaaba.top, closeTo(291.7, .5));
    });
  });

  group('moon phase', () {
    test('grows from a thin crescent to full and back', () {
      expect(MoonPhase.forHijriDay(1).illumination, lessThan(.05));
      expect(MoonPhase.forHijriDay(1).waxing, isTrue);
      expect(MoonPhase.forHijriDay(7).illumination, closeTo(.4, .1));
      expect(MoonPhase.forHijriDay(15).illumination, greaterThan(.97));
      expect(MoonPhase.forHijriDay(19).illumination, closeTo(.81, .02));
      expect(MoonPhase.forHijriDay(19).waxing, isFalse);
      expect(MoonPhase.forHijriDay(28).illumination, lessThan(.1));
    });

    test('lit shape stays inside the disc and is lit on the correct side', () {
      for (final day in [3, 7, 11, 15, 19, 23, 27]) {
        final phase = MoonPhase.forHijriDay(day);
        final path = SkyPathPainter(
          progress: .5,
          isNight: true,
          moon: phase,
        ).litMoon(Offset.zero);
        final bounds = path.getBounds();
        expect(bounds.left, greaterThanOrEqualTo(-9.01), reason: 'day $day');
        expect(bounds.right, lessThanOrEqualTo(9.01), reason: 'day $day');
        if (phase.illumination < .5) {
          // A crescent hugs one limb.
          expect(
            phase.waxing ? bounds.left : -bounds.right,
            greaterThan(0),
            reason: 'day $day',
          );
        }
      }
    });
  });

  group('dawn artwork', () {
    final fajr = DateTime(2026, 11, 10, 5, 12);
    final sunrise = DateTime(2026, 11, 10, 6, 41);
    HomeArtwork at(DateTime now, {DateTime? rise}) => artworkForTime(
      now: now,
      fajr: fajr,
      sunrise: rise,
      asr: DateTime(2026, 11, 10, 15, 42),
      isha: DateTime(2026, 11, 10, 18, 31),
    );

    test('runs from Fajr to sunrise once sunrise is known', () {
      expect(
        at(DateTime(2026, 11, 10, 5, 11), rise: sunrise),
        HomeArtwork.night,
      );
      expect(
        at(DateTime(2026, 11, 10, 5, 12), rise: sunrise),
        HomeArtwork.dawn,
      );
      expect(
        at(DateTime(2026, 11, 10, 6, 40), rise: sunrise),
        HomeArtwork.dawn,
      );
      expect(
        at(DateTime(2026, 11, 10, 6, 41), rise: sunrise),
        HomeArtwork.daytime,
      );
    });

    test('is skipped without a location, keeping Fajr on the day artwork', () {
      expect(at(DateTime(2026, 11, 10, 5, 30)), HomeArtwork.daytime);
    });
  });

  group('countdown bar', () {
    PrayerSkyHero hero(DateTime now, {DateTime? previous}) => PrayerSkyHero(
      now: now,
      asset: HomeArtwork.daytime.asset,
      prayer: HomePrayer(
        name: PrayerName.asr,
        effectiveTime: DateTime(2026, 11, 10, 15, 42),
      ),
      previousPrayerAt: previous,
      cycle: SkyCycle.at(now),
    );

    test('fills from the previous prayer to the next one', () {
      final dhuhr = DateTime(2026, 11, 10, 12, 14);
      expect(hero(dhuhr, previous: dhuhr).progress, 0);
      expect(
        hero(DateTime(2026, 11, 10, 13, 58), previous: dhuhr).progress,
        closeTo(.5, .01),
      );
      expect(hero(DateTime(2026, 11, 10, 14, 18)).progress, isNull);
    });

    test('reads in lower case and names tomorrow', () {
      expect(hero(DateTime(2026, 11, 10, 14, 18)).countdown, 'in 1h 24m');
      final late = PrayerSkyHero(
        now: DateTime(2026, 11, 10, 21, 30),
        asset: HomeArtwork.night.asset,
        prayer: HomePrayer(
          name: PrayerName.fajr,
          effectiveTime: DateTime(2026, 11, 11, 5, 13),
        ),
        cycle: SkyCycle.at(DateTime(2026, 11, 10, 21, 30)),
      );
      expect(late.countdown, 'Tomorrow · in 7h 43m');
    });
  });
}
