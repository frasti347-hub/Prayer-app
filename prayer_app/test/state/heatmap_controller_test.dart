import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/state/heatmap_controller.dart';

void main() {
  final today = DateTime(2026, 10, 16);

  test(
    'unconnected history has empty cells rather than invented outcomes',
    () async {
      final controller = HeatmapController(clock: () => today);
      await controller.refresh();
      expect(controller.days.first, today);
      expect(controller.days.length, 30);
      expect(controller.bucketFor(today, PrayerName.fajr), isNull);
      expect(controller.missedCounts.values, everyElement(0));
      expect(controller.hasMore, isFalse);
      controller.dispose();
    },
  );

  test(
    'loads older pages without replacing recent days or double-counting',
    () async {
      final requests = <DateTime>[];
      final controller = HeatmapController(
        clock: () => today,
        pageSize: 3,
        loadPage: (from, through) async {
          requests.add(through);
          return PrayerHistoryPage(
            records: [
              PrayerHistoryRecord(
                date: through,
                prayer: PrayerName.fajr,
                bucket: ResponseBucket.red,
              ),
              PrayerHistoryRecord(
                date: through,
                prayer: PrayerName.fajr,
                bucket: ResponseBucket.red,
              ),
              PrayerHistoryRecord(
                date: through,
                prayer: PrayerName.isha,
                bucket: ResponseBucket.yellow,
              ),
            ],
            hasMore: requests.length == 1,
          );
        },
      );
      await controller.refresh();
      expect(controller.missedCounts[PrayerName.fajr], 1);
      expect(controller.missedCounts[PrayerName.isha], 0);
      await controller.loadOlder();
      expect(requests, [today, DateTime(2026, 10, 13)]);
      expect(controller.days, [
        for (var i = 0; i < 6; i++) DateTime(2026, 10, 16 - i),
      ]);
      expect(controller.bucketFor(today, PrayerName.fajr), ResponseBucket.red);
      expect(controller.missedCounts[PrayerName.fajr], 2);
      expect(controller.hasMore, isFalse);
      await controller.loadOlder();
      expect(requests.length, 2);
      controller.dispose();
    },
  );

  test(
    'all-history missed totals do not depend on which pages are visible',
    () async {
      final controller = HeatmapController(
        clock: () => today,
        loadPage: (_, through) async => PrayerHistoryPage(
          records: [
            PrayerHistoryRecord(
              date: through,
              prayer: PrayerName.fajr,
              bucket: ResponseBucket.red,
            ),
          ],
          hasMore: true,
        ),
        loadMissedCounts: () async => {PrayerName.fajr: 12, PrayerName.isha: 4},
      );
      await controller.refresh();
      expect(controller.loadedMissedCounts[PrayerName.fajr], 1);
      expect(controller.loadedMissedCounts[PrayerName.isha], 0);
      await controller.loadOlder();
      expect(controller.missedCounts[PrayerName.fajr], 12);
      expect(controller.missedCounts[PrayerName.isha], 4);
      expect(controller.missedCounts[PrayerName.asr], 0);
      expect(controller.loadedMissedCounts[PrayerName.fajr], 2);
      expect(controller.loadedMissedCounts[PrayerName.isha], 0);
      controller.dispose();
    },
  );

  test(
    'a failed older-page request preserves loaded history and can retry',
    () async {
      var fail = false;
      final controller = HeatmapController(
        clock: () => today,
        loadPage: (_, through) async {
          if (fail) throw StateError('offline');
          return PrayerHistoryPage(records: [], hasMore: true);
        },
      );
      await controller.refresh();
      fail = true;
      await controller.loadOlder();
      expect(controller.days.length, 30);
      expect(controller.loadError, isA<StateError>());
      fail = false;
      await controller.loadOlder();
      expect(controller.days.length, 60);
      expect(controller.loadError, isNull);
      controller.dispose();
    },
  );
}
