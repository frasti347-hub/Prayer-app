import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/history_page_cache.dart';
import 'package:prayer_app/state/heatmap_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final through = DateTime(2026, 10, 21);
  final from = DateTime(2026, 9, 22);
  PrayerHistoryPage page({bool empty = false}) => PrayerHistoryPage(
    records: [
      if (!empty)
        PrayerHistoryRecord(
          date: through,
          prayer: PrayerName.fajr,
          bucket: ResponseBucket.brightGreen,
        ),
    ],
    hasMore: true,
  );

  test(
    'saved pages reopen offline and include successful empty pages',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final cache = HistoryPageCache(
        loadPage: (_, _) async => page(),
        userId: () => 'account-a',
        preferences: preferences,
      );
      await cache.refresh(from, through);
      final reopened = HistoryPageCache(
        loadPage: (_, _) async => throw StateError('offline'),
        userId: () => 'account-a',
        preferences: preferences,
      );
      final controller = HeatmapController(
        cache: reopened,
        clock: () => through,
      );
      expect(
        controller.bucketFor(through, PrayerName.fajr),
        ResponseBucket.brightGreen,
      );
      await controller.refresh();
      expect(controller.loadError, isA<StateError>());
      expect(
        controller.bucketFor(through, PrayerName.fajr),
        ResponseBucket.brightGreen,
      );
      expect(
        reopened.snapshot(from.subtract(const Duration(days: 1)), through),
        isNotNull,
      );
      controller.dispose();

      final empty = HistoryPageCache(
        loadPage: (_, _) async => page(empty: true),
        userId: () => 'account-a',
        preferences: preferences,
      );
      await empty.refresh(from, through);
      final emptyReopened = HistoryPageCache(
        loadPage: (_, _) async => throw StateError('offline'),
        userId: () => 'account-a',
        preferences: preferences,
      );
      expect(emptyReopened.snapshot(from, through)!.records, isEmpty);
    },
  );

  test(
    'account changes clear live outcomes and reject earlier responses',
    () async {
      var user = 'account-a';
      final pending = Completer<PrayerHistoryPage>();
      var hold = false;
      final cache = HistoryPageCache(
        loadPage: (_, _) => hold ? pending.future : Future.value(page()),
        userId: () => user,
      );
      await cache.refresh(from, through);
      final controller = HeatmapController(cache: cache, clock: () => through);
      expect(controller.hasRecords, isTrue);
      hold = true;
      final refresh = controller.refresh();
      user = 'account-b';
      cache.sessionChanged();
      expect(controller.hasRecords, isFalse);
      expect(cache.snapshot(from, through), isNull);
      pending.complete(page());
      await refresh;
      expect(controller.hasRecords, isFalse);
      expect(cache.snapshot(from, through), isNull);
      controller.dispose();
    },
  );

  test(
    'an old account page cannot return while its totals finish later',
    () async {
      var user = 'account-a';
      final totals = Completer<Map<PrayerName, int>>();
      final cache = HistoryPageCache(
        loadPage: (_, _) async => page(),
        userId: () => user,
      );
      final controller = HeatmapController(
        cache: cache,
        loadMissedCounts: () => totals.future,
        clock: () => through,
      );
      final refresh = controller.refresh();
      await cache.refresh(from, through);
      user = 'account-b';
      cache.sessionChanged();
      totals.complete({PrayerName.fajr: 7});
      await refresh;
      expect(controller.hasRecords, isFalse);
      expect(controller.missedCounts.values, everyElement(0));
      expect(controller.hasSnapshot, isFalse);
      expect(controller.loadError, isNull);
      controller.dispose();
    },
  );

  test(
    'new controllers restore pages while sharing an unfinished refresh',
    () async {
      final pending = Completer<PrayerHistoryPage>();
      var calls = 0;
      final cache = HistoryPageCache(
        loadPage: (_, _) {
          calls++;
          return calls == 1 ? Future.value(page()) : pending.future;
        },
        userId: () => 'account-a',
      );
      await cache.warm(through);
      final first = HeatmapController(cache: cache, clock: () => through);
      final second = HeatmapController(cache: cache, clock: () => through);
      final requests = [first.refresh(), second.refresh()];
      expect(first.hasRecords, isTrue);
      expect(second.hasRecords, isTrue);
      expect(calls, 2);
      pending.complete(page(empty: true));
      await Future.wait(requests);
      expect(first.hasRecords, isFalse);
      expect(second.hasRecords, isFalse);
      expect(cache.snapshot(from, through)!.records, isEmpty);
      first.dispose();
      second.dispose();
    },
  );

  test('next-day relaunch restores overlapping saved history before cloud finishes', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final original = HistoryPageCache(
      loadPage: (_, _) async => page(),
      userId: () => 'account-a',
      preferences: preferences,
    );
    await original.refresh(from, through);
    final tomorrow = through.add(const Duration(days: 1));
    final pending = Completer<PrayerHistoryPage>();
    final reopened = HistoryPageCache(
      loadPage: (_, _) => pending.future,
      userId: () => 'account-a',
      preferences: preferences,
    );
    final controller = HeatmapController(
      cache: reopened,
      clock: () => tomorrow,
    );
    final refresh = controller.refresh();
    expect(controller.days.first, tomorrow);
    expect(
      controller.bucketFor(through, PrayerName.fajr),
      ResponseBucket.brightGreen,
    );
    expect(controller.bucketFor(tomorrow, PrayerName.fajr), isNull);
    expect(controller.hasSnapshot, isTrue);
    final otherAccount = HistoryPageCache(
      loadPage: (_, _) async => throw StateError('offline'),
      userId: () => 'account-b',
      preferences: preferences,
    );
    expect(
      otherAccount.snapshot(from.add(const Duration(days: 1)), tomorrow),
      isNull,
    );
    pending.complete(const PrayerHistoryPage(records: [], hasMore: false));
    await refresh;
    expect(controller.hasRecords, isFalse);
    controller.dispose();

    final nextLaunch = HistoryPageCache(
      loadPage: (_, _) async => throw StateError('offline'),
      userId: () => 'account-a',
      preferences: preferences,
    );
    final nextController = HeatmapController(
      cache: nextLaunch,
      clock: () => tomorrow.add(const Duration(days: 1)),
    );
    expect(nextController.hasSnapshot, isTrue);
    expect(nextController.bucketFor(through, PrayerName.fajr), isNull);
    await nextController.refresh();
    expect(nextController.hasRecords, isFalse);
    nextController.dispose();
  });

  test('offline refresh retains already loaded older history', () async {
    var offline = false;
    final cache = HistoryPageCache(
      loadPage: (_, end) async {
        if (offline) throw StateError('offline');
        return PrayerHistoryPage(
          records: [
            PrayerHistoryRecord(
              date: end,
              prayer: PrayerName.fajr,
              bucket: ResponseBucket.red,
            ),
          ],
          hasMore: true,
        );
      },
      userId: () => 'account-a',
    );
    final controller = HeatmapController(cache: cache, clock: () => through);
    await controller.refresh();
    await controller.loadOlder();
    final older = DateTime(2026, 9, 21);
    expect(controller.days, hasLength(60));
    expect(controller.bucketFor(older, PrayerName.fajr), ResponseBucket.red);
    offline = true;
    await controller.refresh();
    expect(controller.days, hasLength(60));
    expect(controller.bucketFor(older, PrayerName.fajr), ResponseBucket.red);
    expect(controller.loadError, isA<StateError>());
    controller.dispose();
  });

  test(
    'day rollover shows the new window while its request is pending',
    () async {
      var now = through;
      final pending = Completer<PrayerHistoryPage>();
      var calls = 0;
      final cache = HistoryPageCache(
        loadPage: (_, _) =>
            ++calls == 1 ? Future.value(page()) : pending.future,
        userId: () => 'account-a',
      );
      final controller = HeatmapController(cache: cache, clock: () => now);
      await controller.refresh();
      now = through.add(const Duration(days: 1));
      final refresh = controller.refresh();
      expect(controller.days.first, now);
      expect(controller.bucketFor(now, PrayerName.fajr), isNull);
      expect(
        controller.bucketFor(through, PrayerName.fajr),
        ResponseBucket.brightGreen,
      );
      pending.complete(page());
      await refresh;
      expect(controller.days.first, now);
      controller.dispose();
    },
  );
}
