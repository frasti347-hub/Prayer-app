import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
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
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE prayer_instances (id INTEGER PRIMARY KEY, status TEXT, fire_count INTEGER, next_alarm_at INTEGER, follow_up_at INTEGER, response_bucket TEXT)',
            );
            await db.execute(
              "INSERT INTO prayer_instances VALUES (1,'pending',2,123456,NULL,NULL),(2,'firing',3,234567,NULL,NULL),(3,'confirmed',4,NULL,345678,'yellow'),(4,'pending',0,456789,NULL,NULL)",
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
        expect(rows[2]['follow_up_at'], isNull);
      } finally {
        await upgraded.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'version 5 history survives the expanded delay color constraint',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'prayer_colors_upgrade_',
      );
      final path = '${directory.path}/old.db';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 5,
          onCreate: (db, _) async {
            await db.execute(
              "CREATE TABLE prayer_instances (id INTEGER PRIMARY KEY, response_bucket TEXT CHECK(response_bucket IN ('bright_green','green_yellow','yellow_green','yellow','red')), delay_count INTEGER)",
            );
            await db.execute(
              "INSERT INTO prayer_instances VALUES(42, 'yellow', 4)",
            );
            await db.execute(
              'CREATE INDEX saved_color_index ON prayer_instances(response_bucket)',
            );
          },
        ),
      );
      await old.close();
      final upgraded = DatabaseHelper(factory: databaseFactoryFfi, path: path);
      try {
        final db = await upgraded.database;
        expect(await db.query('prayer_instances'), [
          {'id': 42, 'response_bucket': 'yellow', 'delay_count': 4},
        ]);
        await db.insert('prayer_instances', {
          'id': 43,
          'response_bucket': 'lime_yellow',
          'delay_count': 3,
        });
        expect(
          await db.rawQuery(
            "SELECT name FROM sqlite_master WHERE name='saved_color_index'",
          ),
          hasLength(1),
        );
        await expectLater(
          db.insert('prayer_instances', {'id': 44, 'response_bucket': 'blue'}),
          throwsA(isA<DatabaseException>()),
        );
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
