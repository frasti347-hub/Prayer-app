import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/history_page_cache.dart';
import 'package:prayer_app/state/heatmap_controller.dart';

void main() {
  final today = DateTime(2026, 10, 16);

  test(
    'history includes the local signup day and excludes earlier records',
    () async {
      final joined = DateTime(2026, 10, 14);
      final controller = HeatmapController(
        clock: () => today,
        accountCreatedAt: () => DateTime(2026, 10, 14, 0, 15).toUtc(),
        loadPage: (from, through) async {
          expect(from, joined);
          expect(through, today);
          return PrayerHistoryPage(
            records: [
              for (final day in [DateTime(2026, 10, 13), joined])
                PrayerHistoryRecord(
                  date: day,
                  prayer: PrayerName.fajr,
                  bucket: ResponseBucket.red,
                ),
            ],
            hasMore: true,
          );
        },
      );
      addTearDown(controller.dispose);
      expect(controller.days, [today, DateTime(2026, 10, 15), joined]);
      await controller.refresh();
      expect(controller.bucketFor(joined, PrayerName.fajr), ResponseBucket.red);
      expect(
        controller.bucketFor(DateTime(2026, 10, 13), PrayerName.fajr),
        isNull,
      );
      expect(controller.loadedMissedCounts[PrayerName.fajr], 1);
      expect(controller.hasMore, isFalse);
    },
  );

  test('older pages stop exactly on the account creation day', () async {
    final joined = DateTime(2026, 10, 10);
    final requests = <(DateTime, DateTime)>[];
    final controller = HeatmapController(
      clock: () => today,
      accountCreatedAt: () => joined,
      pageSize: 3,
      loadPage: (from, through) async {
        requests.add((from, through));
        return PrayerHistoryPage(records: [], hasMore: true);
      },
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    await controller.loadOlder();
    await controller.loadOlder();
    await controller.loadOlder();
    expect(requests, [
      (DateTime(2026, 10, 14), today),
      (DateTime(2026, 10, 11), DateTime(2026, 10, 13)),
      (joined, joined),
    ]);
    expect(controller.days, [
      for (var i = 0; i < 7; i++) DateTime(2026, 10, 16 - i),
    ]);
    expect(controller.hasMore, isFalse);
  });

  test(
    'offline cache respects signup day and resets on account changes',
    () async {
      var user = 'account-a';
      var joined = DateTime(2026, 10, 14);
      var offline = false;
      final cache = HistoryPageCache(
        userId: () => user,
        loadPage: (_, _) async {
          if (offline) throw StateError('offline');
          return PrayerHistoryPage(
            records: [
              for (final day in [DateTime(2026, 10, 13), today])
                PrayerHistoryRecord(
                  date: day,
                  prayer: PrayerName.fajr,
                  bucket: ResponseBucket.red,
                ),
            ],
            hasMore: true,
          );
        },
      );
      addTearDown(cache.dispose);
      await cache.refresh(DateTime(2026, 9, 17), today);
      offline = true;
      final controller = HeatmapController(
        cache: cache,
        clock: () => today,
        accountCreatedAt: () => joined,
      );
      addTearDown(controller.dispose);
      expect(controller.days.last, joined);
      expect(controller.loadedMissedCounts[PrayerName.fajr], 1);
      expect(controller.hasMore, isFalse);
      await controller.refresh();
      expect(controller.loadError, isA<StateError>());
      expect(controller.days.last, joined);
      expect(controller.loadedMissedCounts[PrayerName.fajr], 1);
      user = 'account-b';
      joined = today;
      cache.sessionChanged();
      expect(controller.days, [today]);
      expect(controller.hasRecords, isFalse);
      expect(controller.hasMore, isFalse);
    },
  );

  test('a device date before signup produces no pre-account history', () async {
    final controller = HeatmapController(
      clock: () => today,
      accountCreatedAt: () => DateTime(2026, 10, 17),
      loadPage: (_, _) async =>
          throw StateError('Must not query before signup'),
    );
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(controller.days, isEmpty);
    expect(controller.loadError, isNull);
    expect(controller.hasMore, isFalse);
  });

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

  test('unanswered alarm off prayers come oldest first', () async {
    final controller = HeatmapController(
      clock: () => today,
      answerAlarmOff: (_, _, _) async {},
      loadPage: (_, _) async => PrayerHistoryPage(
        records: [
          PrayerHistoryRecord(
            date: today,
            prayer: PrayerName.fajr,
            bucket: ResponseBucket.alarmOff,
          ),
          PrayerHistoryRecord(
            date: DateTime(2026, 10, 15),
            prayer: PrayerName.isha,
            bucket: ResponseBucket.alarmOff,
          ),
          PrayerHistoryRecord(
            date: DateTime(2026, 10, 15),
            prayer: PrayerName.dhuhr,
            bucket: ResponseBucket.alarmOff,
          ),
          PrayerHistoryRecord(
            date: DateTime(2026, 10, 15),
            prayer: PrayerName.asr,
            bucket: ResponseBucket.selfReported,
          ),
        ],
        hasMore: false,
      ),
    );
    await controller.refresh();
    expect(controller.unanswered, [
      (DateTime(2026, 10, 15), PrayerName.dhuhr),
      (DateTime(2026, 10, 15), PrayerName.isha),
      (today, PrayerName.fajr),
    ]);
    controller.dispose();
  });

  test('nothing is unanswered when answers cannot be saved', () async {
    final controller = HeatmapController(
      clock: () => today,
      loadPage: (_, _) async => PrayerHistoryPage(
        records: [
          PrayerHistoryRecord(
            date: today,
            prayer: PrayerName.fajr,
            bucket: ResponseBucket.alarmOff,
          ),
        ],
        hasMore: false,
      ),
    );
    await controller.refresh();
    expect(controller.unanswered, isEmpty);
    controller.dispose();
  });
}
