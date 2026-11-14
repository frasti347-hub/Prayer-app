import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/services/backend_services.dart';
import 'package:prayer_app/services/prayer_history_service.dart';
import 'package:prayer_app/services/prayer_schedule_service.dart';
import 'package:prayer_app/state/home_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/home_fixture.dart';

class HeldSchedule extends PrayerScheduleService {
  HeldSchedule(DatabaseHelper database) : super(database: database);

  final gate = Completer<PrayerCalculationSettings?>();
  final started = Completer<void>();

  @override
  Future<PrayerCalculationSettings?> refresh(
    DateTime now, {
    bool updateLocation = false,
    bool requestPermission = false,
  }) {
    if (!started.isCompleted) started.complete();
    return gate.future;
  }
}

class HeldHistory implements PrayerHistoryService {
  final gate = Completer<PrayerHistoryPage>();
  var calls = 0;

  @override
  Future<PrayerHistoryPage> loadPage(DateTime from, DateTime through) {
    calls++;
    if (calls > 1) return gate.future;
    return Future.value(
      PrayerHistoryPage(
        records: [
          PrayerHistoryRecord(
            date: through,
            prayer: PrayerName.fajr,
            bucket: ResponseBucket.brightGreen,
          ),
        ],
        hasMore: false,
      ),
    );
  }

  @override
  Future<Map<PrayerName, int>> missedCounts() async => {};
}

class ScreenDatabase extends DatabaseHelper {
  @override
  Future<PrayerCalculationSettings?> getCalculationSettings() async => null;

  @override
  Future<List<Map<String, Object?>>> getPrayerSchedule(String date) async => [
    if (date == '2026-10-21')
      for (final prayer in PrayerName.values)
        {
          'date': date,
          'prayer_name': prayer.storedValue,
          'calculated_time': DateTime(
            2026,
            10,
            21,
            5 + prayer.index * 3,
          ).millisecondsSinceEpoch,
          'effective_time': DateTime(
            2026,
            10,
            21,
            5 + prayer.index * 3,
          ).millisecondsSinceEpoch,
        },
  ];

  @override
  Future<List<Map<String, Object?>>> getPrayerInstances(String date) async =>
      [];
}

void main() {
  sqfliteFfiInit();

  test('reopened schedules load before schedule refresh finishes', () async {
    final directory = await Directory.systemTemp.createTemp('prayer-loading-');
    final path = '${directory.path}/relaunch.db';
    final original = DatabaseHelper(
      factory: databaseFactoryFfiNoIsolate,
      path: path,
    );
    final now = DateTime(2026, 10, 21, 12);
    for (final prayer in PrayerName.values) {
      await original.upsertPrayerSchedule(
        date: '2026-10-21',
        prayer: prayer,
        calculatedTime: DateTime(2026, 10, 21, 5 + prayer.index * 3),
      );
    }
    await original.close();
    final database = DatabaseHelper(
      factory: databaseFactoryFfiNoIsolate,
      path: path,
    );
    final scheduler = HeldSchedule(database);
    final controller = HomeController(
      database: database,
      scheduleService: scheduler,
      clock: () => now,
    );
    addTearDown(() async {
      if (!scheduler.gate.isCompleted) scheduler.gate.complete(null);
      await controller.refresh();
      controller.dispose();
      await database.close();
      await directory.delete(recursive: true);
    });
    unawaited(controller.refresh(updateLocation: true));
    await scheduler.started.future.timeout(const Duration(seconds: 10));
    expect(scheduler.gate.isCompleted, isFalse);
    expect(
      controller.today.every((prayer) => prayer.effectiveTime != null),
      isTrue,
    );
  });

  testWidgets('saved prayer times render while schedule refresh is held', (
    tester,
  ) async {
    final database = ScreenDatabase();
    final scheduler = HeldSchedule(database);
    final controller = HomeController(
      database: database,
      scheduleService: scheduler,
      clock: () => DateTime(2026, 10, 21, 12),
    );
    addTearDown(() async {
      scheduler.gate.complete(null);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      controller.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(controller: controller),
      ),
    );
    await tester.pump();
    expect(scheduler.gate.isCompleted, isFalse);
    expect(
      controller.today.every((prayer) => prayer.effectiveTime != null),
      isTrue,
    );
    expect(find.text('Calculating prayer times...'), findsNothing);
    expect(find.textContaining('--:--'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'history reopening displays saved outcomes before cloud finishes',
    (tester) async {
      final history = HeldHistory();
      final home = HomeFixture();
      BackendServices.history = history;
      addTearDown(() {
        BackendServices.history = null;
        if (!history.gate.isCompleted) {
          history.gate.complete(
            const PrayerHistoryPage(records: [], hasMore: false),
          );
        }
        home.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PostLoginScreen(controller: home),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.grid_view_rounded));
      await tester.pumpAndSettle();
      expect(find.byTooltip(RegExp('First reminder')), findsOneWidget);
      await tester.tap(find.byIcon(Icons.home_outlined).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.grid_view_rounded));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );
      expect(history.gate.isCompleted, isFalse);
      expect(find.byTooltip(RegExp('First reminder')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
