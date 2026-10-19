import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/alarm_test_screen.dart';
import 'package:prayer_app/services/alarm_test_service.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  final calls = <MethodCall>[];
  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, (call) async {
          calls.add(call);
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, null),
  );
  test('locked tools reject mutations and incorrect passwords', () async {
    final service = AlarmTestService();
    expect(
      service.record(
        DateTime(2026, 10, 19),
        PrayerName.fajr,
        ResponseBucket.red,
      ),
      throwsStateError,
    );
    expect(await service.unlock('wrong'), false);
    expect(calls, isEmpty);
    expect(await service.unlock(AlarmTestService.password), true);
    await service.record(
      DateTime(2026, 10, 19),
      PrayerName.fajr,
      ResponseBucket.red,
    );
    expect(calls.last.method, 'recordTest');
    await service.lock();
    expect(
      service.trigger(PrayerName.fajr, DateTime(2026, 10, 19)),
      throwsStateError,
    );
  });
  test(
    'test history reads its own table without mixing real prayer records',
    () async {
      final database = DatabaseHelper(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      final service = AlarmTestService(database: database);
      await service.unlock(AlarmTestService.password);
      await (await database.database).insert('prayer_test_records', {
        'date': '2026-10-19',
        'prayer_name': 'Fajr',
        'response_bucket': 'red',
      });
      final page = await service.loadPage(
        DateTime(2026, 10, 1),
        DateTime(2026, 10, 19),
      );
      expect(page.records.single.bucket, ResponseBucket.red);
      expect(await database.getPrayerInstances('2026-10-19'), isEmpty);
      expect((await service.missedCounts())[PrayerName.fajr], 1);
      await database.close();
    },
  );
  testWidgets('password errors are visible and actions stay locked', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: PrayerTheme.dark, home: const AlarmTestScreen()),
    );
    await tester.enterText(find.byKey(const Key('test-password')), 'wrong');
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect test password.'), findsOneWidget);
    expect(find.text('Ring test alarm in 10 seconds'), findsNothing);
    expect(calls, isEmpty);
  });
  for (final scenario in [
    (const Size(320, 568), 2.0),
    (const Size(844, 390), 1.5),
    (const Size(390, 844), 3.2),
  ]) {
    testWidgets(
      'unlocked test tools fit ${scenario.$1} at text ${scenario.$2}',
      (tester) async {
        tester.view.physicalSize = scenario.$1;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scenario.$2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          MaterialApp(theme: PrayerTheme.dark, home: const AlarmTestScreen()),
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('test-password')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const Key('test-password')),
          AlarmTestService.password,
        );
        await tester.ensureVisible(find.text('Unlock'));
        await tester.tap(find.text('Unlock'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Clear all test history'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.text('Clear all test history').hitTestable(),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
