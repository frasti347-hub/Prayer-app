import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  const day = '2026-09-11';
  final fajr = DateTime.utc(2026, 9, 11, 0, 15);
  late DatabaseHelper helper;

  setUp(() {
    helper = DatabaseHelper(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
  });
  tearDown(() => helper.close());

  Future<int> seed() => helper.upsertPrayerSchedule(
    date: day,
    prayer: PrayerName.fajr,
    calculatedTime: fajr,
  );

  test(
    'daily instances default to pending with a saved initial alarm',
    () async {
      final scheduleId = await seed();
      await helper.createPrayerInstances(day);
      final row = (await helper.getPrayerInstances(day)).single;
      expect(row, containsPair('schedule_id', scheduleId));
      expect(row, containsPair('status', 'pending'));
      expect(row, containsPair('fire_count', 0));
      expect(row, containsPair('delay_count', 0));
      expect(row, containsPair('next_alarm_at', 1789085700000));
      expect(row, containsPair('history_upload_failed', 0));
      expect(row['first_fired_at'], isNull);
      expect(row['confirmed_at'], isNull);
      expect(row['response_bucket'], isNull);
    },
  );

  test('a prayer passed with its alarm off can be answered once', () async {
    await seed();
    await helper.createPrayerInstances(day);
    final db = await helper.database;
    // Native code writes this bucket when the per-prayer switch was off.
    await db.update('prayer_instances', {
      'status': 'missed',
      'response_bucket': 'alarm_off',
      'history_upload_failed': 1,
    });

    expect(
      await helper.answerAlarmOff(day, PrayerName.dhuhr, prayed: true),
      isFalse,
    );
    expect(
      await helper.answerAlarmOff(day, PrayerName.fajr, prayed: true),
      isTrue,
    );
    final row = (await helper.getPrayerInstances(day)).single;
    expect(row, containsPair('status', 'confirmed'));
    expect(row, containsPair('response_bucket', 'self_reported'));
    expect(row, containsPair('history_upload_failed', 0));
    expect(row['confirmed_at'], isNull);
    // An answered prayer is no longer waiting for the user.
    expect(
      await helper.answerAlarmOff(day, PrayerName.fajr, prayed: false),
      isFalse,
    );
    expect(
      (await helper.getPrayerInstances(day)).single['response_bucket'],
      'self_reported',
    );
  });

  test('a missed answer for an alarm off prayer is stored as red', () async {
    await seed();
    await helper.createPrayerInstances(day);
    await (await helper.database).update('prayer_instances', {
      'status': 'missed',
      'response_bucket': 'alarm_off',
    });
    await helper.answerAlarmOff(day, PrayerName.fajr, prayed: false);
    final row = (await helper.getPrayerInstances(day)).single;
    expect(row, containsPair('status', 'missed'));
    expect(row, containsPair('response_bucket', 'red'));
  });

  group('saved outcomes from the account', () {
    Future<void> setRow(Map<String, Object?> values) async =>
        (await helper.database).update('prayer_instances', values);
    Future<Map<String, Object?>> row() async =>
        (await helper.getPrayerInstances(day)).single;
    Future<int> apply(ResponseBucket bucket) =>
        helper.applySavedOutcomes('owner-a', [
          PrayerHistoryRecord(
            date: DateTime(2026, 9, 11),
            prayer: PrayerName.fajr,
            bucket: bucket,
          ),
        ]);

    setUp(() async {
      await seed();
      await helper.createPrayerInstances(day);
    });

    test('a fresh row takes the saved answer and stops its alarm', () async {
      expect(await apply(ResponseBucket.selfReported), 1);
      final saved = await row();
      expect(saved, containsPair('status', 'confirmed'));
      expect(saved, containsPair('response_bucket', 'self_reported'));
      expect(saved, containsPair('history_user_id', 'owner-a'));
      expect(saved, containsPair('history_upload_failed', 0));
      expect(saved['next_alarm_at'], isNull);
    });

    test('a saved miss is stored as missed', () async {
      await apply(ResponseBucket.red);
      expect(await row(), containsPair('status', 'missed'));
    });

    test(
      'a saved answer replaces an automatic miss waiting to upload',
      () async {
        await setRow({
          'status': 'missed',
          'response_bucket': 'red',
          'history_user_id': 'owner-a',
          'history_upload_failed': 1,
          'next_alarm_at': null,
        });
        expect(await apply(ResponseBucket.brightGreen), 1);
        final saved = await row();
        expect(saved, containsPair('status', 'confirmed'));
        expect(saved, containsPair('response_bucket', 'bright_green'));
        expect(saved, containsPair('history_upload_failed', 0));
      },
    );

    test('this phone\'s own confirmation is kept', () async {
      await setRow({
        'status': 'confirmed',
        'response_bucket': 'yellow',
        'history_user_id': 'owner-a',
        'history_upload_failed': 1,
      });
      expect(await apply(ResponseBucket.red), 0);
      expect(await row(), containsPair('response_bucket', 'yellow'));
    });

    test('a ringing alarm is left to finish', () async {
      await setRow({
        'status': 'firing',
        'fire_count': 1,
        'history_user_id': 'owner-a',
      });
      expect(await apply(ResponseBucket.selfReported), 0);
      expect(await row(), containsPair('status', 'firing'));
    });

    test('another account\'s answered row is left alone', () async {
      await setRow({
        'status': 'missed',
        'response_bucket': 'red',
        'history_user_id': 'owner-b',
        'history_upload_failed': 1,
        'fire_count': 1,
      });
      expect(await apply(ResponseBucket.selfReported), 0);
      expect(await row(), containsPair('history_user_id', 'owner-b'));
    });
  });

  test('the instance table still rejects unknown buckets', () async {
    await seed();
    await helper.createPrayerInstances(day);
    await expectLater(
      (await helper.database).update('prayer_instances', {
        'response_bucket': 'purple',
      }),
      throwsA(isA<DatabaseException>()),
    );
  });

  test(
    'upgrading preserves old reminders and backfills accepted delay counts',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'prayer_upgrade_',
      );
      final path = '${directory.path}/old.db';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 4,
          // The version 4 tables this upgrade touches, as earlier versions
          // created them.
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE prayer_schedule (id INTEGER PRIMARY KEY, date TEXT, prayer_name TEXT, effective_time INTEGER, sunrise_time INTEGER, UNIQUE (id, date, prayer_name))',
            );
            await db.execute(
              'CREATE TABLE prayer_instances (id INTEGER PRIMARY KEY, schedule_id INTEGER NOT NULL, date TEXT NOT NULL, prayer_name TEXT NOT NULL, effective_time INTEGER NOT NULL, next_alarm_at INTEGER, history_upload_failed INTEGER NOT NULL DEFAULT 0, status TEXT, fire_count INTEGER, first_fired_at INTEGER, confirmed_at INTEGER, response_bucket TEXT, history_user_id TEXT, follow_up_at INTEGER)',
            );
            await db.execute(
              "INSERT INTO prayer_schedule VALUES (1,'2026-10-18','Fajr',100,90),(2,'2026-10-18','Dhuhr',200,NULL),(3,'2026-10-18','Asr',300,NULL),(4,'2026-10-18','Maghrib',400,NULL)",
            );
            await db.execute(
              "INSERT INTO prayer_instances (id, schedule_id, date, prayer_name, effective_time, status, fire_count, next_alarm_at, confirmed_at, follow_up_at, response_bucket, history_user_id) VALUES (1,1,'2026-10-18','Fajr',100,'pending',2,123456,NULL,NULL,NULL,'user-1'),(2,2,'2026-10-18','Dhuhr',200,'firing',3,234567,NULL,NULL,NULL,NULL),(3,3,'2026-10-18','Asr',300,'confirmed',4,NULL,999,345678,'yellow',NULL),(4,4,'2026-10-18','Maghrib',400,'pending',0,456789,NULL,NULL,NULL,NULL)",
            );
          },
        ),
      );
      await old.close();
      final upgraded = DatabaseHelper(factory: databaseFactoryFfi, path: path);
      try {
        final rows = await (await upgraded.database).query(
          'prayer_instances',
          orderBy: 'id',
        );
        expect(rows.map((r) => r['delay_count']), [2, 2, 3, 0]);
        expect(rows.first['next_alarm_at'], 123456);
        expect(rows[2]['response_bucket'], 'yellow');
        expect(rows[2]['confirmed_at'], 999);
        expect(rows[2]['follow_up_at'], isNull);
        expect(rows.first['history_user_id'], 'user-1');
        expect(rows.map((r) => r['prayer_name']), [
          'Fajr',
          'Dhuhr',
          'Asr',
          'Maghrib',
        ]);
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test('rebuilding preserves IDs and creates no duplicate instances', () async {
    final scheduleId = await seed();
    await helper.createPrayerInstances(day);
    final original = (await helper.getPrayerInstances(day)).single;
    expect(await seed(), scheduleId);
    await helper.createPrayerInstances(day);
    expect((await helper.getPrayerInstances(day)).single, original);
  });

  test(
    'refresh preserves an override and updates both effective times',
    () async {
      await seed();
      await helper.createPrayerInstances(day);
      final override = fajr.add(const Duration(minutes: 20));
      expect(await helper.setOverride(day, PrayerName.fajr, override), isTrue);
      await helper.upsertPrayerSchedule(
        date: day,
        prayer: PrayerName.fajr,
        calculatedTime: fajr.add(const Duration(minutes: 5)),
      );
      final schedule = (await helper.getPrayerSchedule(day)).single;
      expect(schedule['calculated_time'], fajr.millisecondsSinceEpoch + 300000);
      expect(schedule['effective_time'], override.millisecondsSinceEpoch);
      final row = (await helper.getPrayerInstances(day)).single;
      expect(row['effective_time'], override.millisecondsSinceEpoch);
      expect(row['next_alarm_at'], override.millisecondsSinceEpoch);
      expect(await helper.setOverride(day, PrayerName.fajr, null), isTrue);
      final cleared = (await helper.getPrayerSchedule(day)).single;
      expect(cleared['override_time'], isNull);
      expect(cleared['effective_time'], fajr.millisecondsSinceEpoch + 300000);
    },
  );

  test('refresh without override updates an unfired instance', () async {
    await seed();
    await helper.createPrayerInstances(day);
    await helper.upsertPrayerSchedule(
      date: day,
      prayer: PrayerName.fajr,
      calculatedTime: fajr.add(const Duration(minutes: 5)),
    );
    final row = (await helper.getPrayerInstances(day)).single;
    expect(row['next_alarm_at'], fajr.millisecondsSinceEpoch + 300000);
    expect(row['effective_time'], row['next_alarm_at']);
  });

  for (final status in ['pending', 'firing', 'confirmed', 'missed']) {
    test(
      'only an explicit calculation change updates a $status prayer that has rung',
      () async {
        await seed();
        await helper.createPrayerInstances(day);
        await helper.setOverride(
          day,
          PrayerName.fajr,
          fajr.add(const Duration(minutes: 20)),
        );
        final db = await helper.database;
        // Alarm handlers are a later phase; seed their stored result directly.
        await db.update('prayer_instances', {
          'status': status,
          'fire_count': 1,
          'first_fired_at': fajr.millisecondsSinceEpoch,
          'next_alarm_at': status == 'pending' || status == 'firing'
              ? fajr.millisecondsSinceEpoch + 2400000
              : null,
        });
        final before = (await helper.getPrayerInstances(day)).single;
        final scheduleBefore = (await helper.getPrayerSchedule(day)).single;
        expect(
          await helper.setOverride(
            day,
            PrayerName.fajr,
            fajr.add(const Duration(hours: 1)),
          ),
          isFalse,
        );
        await helper.upsertPrayerSchedule(
          date: day,
          prayer: PrayerName.fajr,
          calculatedTime: fajr.add(const Duration(hours: 2)),
        );
        await helper.createPrayerInstances(day);
        expect((await helper.getPrayerInstances(day)).single, before);
        expect((await helper.getPrayerSchedule(day)).single, scheduleBefore);
        await helper.upsertPrayerSchedule(
          date: day,
          prayer: PrayerName.fajr,
          calculatedTime: fajr.add(const Duration(hours: 2)),
          forceRecalculation: true,
        );
        expect((await helper.getPrayerInstances(day)).single, before);
        final scheduleAfter = (await helper.getPrayerSchedule(day)).single;
        expect(scheduleAfter['id'], scheduleBefore['id']);
        expect(scheduleAfter['override_time'], isNull);
        expect(
          scheduleAfter['calculated_time'],
          fajr.add(const Duration(hours: 2)).millisecondsSinceEpoch,
        );
        expect(
          scheduleAfter['effective_time'],
          fajr.add(const Duration(hours: 2)).millisecondsSinceEpoch,
        );
      },
    );
  }

  test('explicit calculation changes replace manual overrides', () async {
    await seed();
    await helper.createPrayerInstances(day);
    expect(
      await helper.setOverride(
        day,
        PrayerName.fajr,
        fajr.add(const Duration(hours: 1)),
      ),
      isTrue,
    );
    final recalculated = fajr.add(const Duration(minutes: 5));
    await helper.upsertPrayerSchedule(
      date: day,
      prayer: PrayerName.fajr,
      calculatedTime: recalculated,
      forceRecalculation: true,
    );
    final schedule = (await helper.getPrayerSchedule(day)).single;
    expect(schedule['override_time'], isNull);
    expect(schedule['effective_time'], recalculated.millisecondsSinceEpoch);
    final instance = (await helper.getPrayerInstances(day)).single;
    expect(instance['effective_time'], recalculated.millisecondsSinceEpoch);
    expect(instance['next_alarm_at'], recalculated.millisecondsSinceEpoch);
  });

  test('invalid calendar dates are rejected before writing', () async {
    for (final date in [
      '2026-02-30',
      '2026-9-11',
      '',
      "2026-09-11'",
      '0000-01-01',
    ]) {
      await expectLater(
        helper.upsertPrayerSchedule(
          date: date,
          prayer: PrayerName.fajr,
          calculatedTime: fajr,
        ),
        throwsArgumentError,
      );
    }
    expect(await helper.getPrayerSchedule(day), isEmpty);
  });

  test(
    'database rejects duplicates, invalid values and mismatched links',
    () async {
      await seed();
      await helper.createPrayerInstances(day);
      final db = await helper.database;
      final schedule = Map<String, Object?>.from(
        (await helper.getPrayerSchedule(day)).single,
      )..remove('id');
      await expectLater(
        db.insert('prayer_schedule', schedule),
        throwsA(isA<DatabaseException>()),
      );
      final instance = Map<String, Object?>.from(
        (await helper.getPrayerInstances(day)).single,
      )..remove('id');
      await expectLater(
        db.insert('prayer_instances', instance),
        throwsA(isA<DatabaseException>()),
      );
      for (final patch in <Map<String, Object?>>[
        {'schedule_id': 999},
        {'prayer_name': 'Asr'},
        {'status': 'unknown'},
        {'fire_count': -1},
        {'response_bucket': 'orange'},
        {'history_upload_failed': 2},
      ]) {
        await expectLater(
          db.update('prayer_instances', patch),
          throwsA(isA<DatabaseException>()),
        );
      }
      await expectLater(
        db.delete('prayer_schedule'),
        throwsA(isA<DatabaseException>()),
      );
    },
  );

  test(
    'reads isolate dates and return prayers in their defined order',
    () async {
      for (final prayer in PrayerName.values.reversed) {
        await helper.upsertPrayerSchedule(
          date: day,
          prayer: prayer,
          calculatedTime: fajr,
        );
      }
      await helper.upsertPrayerSchedule(
        date: '2026-09-12',
        prayer: PrayerName.fajr,
        calculatedTime: fajr,
      );
      await helper.createPrayerInstances(day);
      expect(
        (await helper.getPrayerSchedule(day)).map((r) => r['prayer_name']),
        ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'],
      );
      expect(await helper.getPrayerInstances('2026-09-12'), isEmpty);
      expect(await helper.setOverride(day, PrayerName.fajr, fajr), isTrue);
      expect(
        await helper.setOverride('2026-09-12', PrayerName.isha, fajr),
        isFalse,
      );
    },
  );

  test(
    'reopening retains delays and failed outcomes without recreating rows',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'prayer_database_test_',
      );
      final disk = DatabaseHelper(
        factory: databaseFactoryFfi,
        path: '${directory.path}/prayers.db',
      );
      try {
        await disk.upsertPrayerSchedule(
          date: day,
          prayer: PrayerName.isha,
          calculatedTime: fajr,
        );
        await disk.createPrayerInstances(day);
        final db = await disk.database;
        await db.update('prayer_instances', {
          'fire_count': 2,
          'next_alarm_at': fajr.millisecondsSinceEpoch + 2400000,
          'history_upload_failed': 1,
        });
        final before = (await disk.getPrayerInstances(day)).single;
        await disk.close();
        await disk.createPrayerInstances(day);
        expect((await disk.getPrayerInstances(day)).single, before);
        expect(
          await (await disk.database).getVersion(),
          DatabaseHelper.schemaVersion,
        );
      } finally {
        await disk.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
