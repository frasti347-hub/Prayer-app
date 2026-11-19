import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_alarm.dart';
import 'package:prayer_app/data/home_artwork.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:prayer_app/services/prayer_schedule_service.dart';
import 'package:prayer_app/state/home_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timezone/timezone.dart' as tz;

class PausedScheduleService extends PrayerScheduleService {
  PausedScheduleService(DatabaseHelper database, this.result)
    : super(database: database);

  Future<PrayerCalculationSettings?> result;

  @override
  Future<PrayerCalculationSettings?> refresh(
    DateTime now, {
    bool updateLocation = false,
    bool requestPermission = false,
  }) => result;
}

class PausedInstanceReadDatabase extends DatabaseHelper {
  PausedInstanceReadDatabase()
    : super(factory: databaseFactoryFfi, path: inMemoryDatabasePath);

  final captured = Completer<void>();
  final release = Completer<void>();

  @override
  Future<List<Map<String, Object?>>> getPrayerInstances(String date) async {
    final rows = await super.getPrayerInstances(date);
    if (date == '2026-10-08' && !captured.isCompleted) {
      captured.complete();
      await release.future;
    }
    return rows;
  }
}

class CountingReadDatabase extends DatabaseHelper {
  CountingReadDatabase()
    : super(factory: databaseFactoryFfi, path: inMemoryDatabasePath);

  var scheduleReads = 0;

  @override
  Future<List<Map<String, Object?>>> getPrayerSchedule(String date) {
    scheduleReads++;
    return super.getPrayerSchedule(date);
  }
}

void main() {
  sqfliteFfiInit();
  late DatabaseHelper database;
  late HomeController controller;
  var now = DateTime(2026, 10, 8, 17);

  setUp(() {
    now = DateTime(2026, 10, 8, 17);
    database = DatabaseHelper(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    controller = HomeController(database: database, clock: () => now);
  });
  tearDown(() async {
    controller.dispose();
    await database.close();
  });

  test('startup load shows saved times and alarm offsets without the '
      'schedule service', () async {
    for (final prayer in PrayerName.values) {
      await database.upsertPrayerSchedule(
        date: '2026-10-08',
        prayer: prayer,
        calculatedTime: DateTime(2026, 10, 8, 5 + prayer.index * 3),
      );
    }
    final never = Completer<PrayerCalculationSettings?>();
    controller.dispose();
    controller = HomeController(
      database: database,
      scheduleService: PausedScheduleService(database, never.future),
      loadAlarmPreferences: () async => [
        const PrayerAlarmConfig(prayer: PrayerName.isha, offset: 10),
      ],
      clock: () => now,
    );
    var notified = 0;
    controller.addListener(() => notified++);

    await controller.loadSaved();

    expect(notified, 1);
    expect(controller.isLoading, isFalse);
    expect(controller.today.map((prayer) => prayer.effectiveTime), [
      for (final prayer in PrayerName.values)
        DateTime(2026, 10, 8, 5 + prayer.index * 3),
    ]);
    expect(controller.nextPrayer?.name, PrayerName.isha);
    expect(
      controller.nextPrayer?.displayedAlarmTime,
      DateTime(2026, 10, 8, 17, 10),
    );
  });

  Future<void> seed() async {
    final hours = [5, 14, 16, 18, 20];
    for (final prayer in PrayerName.values) {
      await database.upsertPrayerSchedule(
        date: '2026-10-08',
        prayer: prayer,
        calculatedTime: DateTime(2026, 10, 8, hours[prayer.index]),
      );
    }
    await database.createPrayerInstances('2026-10-08');
    await database.upsertPrayerSchedule(
      date: '2026-10-09',
      prayer: PrayerName.fajr,
      calculatedTime: DateTime(2026, 10, 9, 5),
    );
  }

  test(
    'daily progress reloads saved outcomes on startup and refresh',
    () async {
      await seed();
      final db = await database.database;
      Future<void> confirm(PrayerName name) => db
          .update(
            DatabaseHelper.instancesTable,
            {'status': 'confirmed'},
            where: 'date = ? AND prayer_name = ?',
            whereArgs: ['2026-10-08', name.storedValue],
          )
          .then((_) {});

      await confirm(PrayerName.fajr);
      await controller.loadSaved();
      expect(controller.todayProgress, (completed: 1, occurred: 3));
      await confirm(PrayerName.dhuhr);
      await controller.refresh();
      expect(controller.todayProgress, (completed: 2, occurred: 3));

      controller.dispose();
      controller = HomeController(database: database, clock: () => now);
      await controller.loadSaved();
      expect(controller.todayProgress, (completed: 2, occurred: 3));
      now = DateTime(2026, 10, 9);
      controller.tick();
      expect(controller.todayProgress, (completed: 0, occurred: 0));
    },
  );

  test(
    'progress counts arrived times, regardless of delayed alarms or status',
    () {
      final due = DateTime(2026, 10, 8, 17, 0, 30);
      controller.today = [
        HomePrayer(
          name: PrayerName.fajr,
          effectiveTime: due,
          nextAlarmAt: due.add(const Duration(minutes: 20)),
          status: PrayerStatus.confirmed,
        ),
        for (final status in [
          PrayerStatus.pending,
          PrayerStatus.firing,
          PrayerStatus.missed,
        ])
          HomePrayer(
            name: PrayerName.dhuhr,
            effectiveTime: due,
            status: status,
          ),
        const HomePrayer(name: PrayerName.isha, status: PrayerStatus.confirmed),
      ];
      expect(controller.todayProgress, (completed: 0, occurred: 0));
      controller.tick();
      var notifications = 0;
      controller.addListener(() => notifications++);
      now = due;
      controller.tick();
      expect(controller.todayProgress, (completed: 1, occurred: 4));
      expect(notifications, 1);
    },
  );

  test('home mute persists only enabled and rejects duplicate taps', () async {
    var configs = [
      for (final prayer in PrayerName.values)
        PrayerAlarmConfig(
          prayer: prayer,
          offset: 10,
          ringtone: 'content://custom',
          ringtoneName: 'Custom sound',
        ),
    ];
    final release = Completer<void>();
    var saves = 0;
    var fail = false;
    controller.dispose();
    controller = HomeController(
      database: database,
      clock: () => now,
      loadAlarmPreferences: () async => configs,
      saveAlarmPreference: (value) async {
        saves++;
        await release.future;
        if (fail) throw Exception('save failed');
        configs = [
          for (final c in configs) c.prayer == value.prayer ? value : c,
        ];
      },
    );
    await controller.refresh();
    final pending = controller.toggleAlarm(PrayerName.fajr);
    expect(controller.alarmSaving(PrayerName.fajr), isTrue);
    await controller.toggleAlarm(PrayerName.fajr);
    expect(saves, 1);
    release.complete();
    await pending;
    expect(controller.alarmEnabled(PrayerName.fajr), isFalse);
    expect(controller.alarmSaving(PrayerName.fajr), isFalse);
    expect(configs.first.offset, 10);
    expect(configs.first.ringtone, 'content://custom');
    expect(configs.first.ringtoneName, 'Custom sound');
    expect(configs.skip(1).every((c) => c.enabled), isTrue);
    await controller.toggleAlarm(PrayerName.fajr);
    expect(controller.alarmEnabled(PrayerName.fajr), isTrue);
    fail = true;
    await expectLater(controller.toggleAlarm(PrayerName.fajr), throwsException);
    expect(controller.alarmEnabled(PrayerName.fajr), isTrue);
    expect(controller.alarmSaving(PrayerName.fajr), isFalse);
  });

  test(
    'saved rows publish before a slow alarm preference bridge returns',
    () async {
      await seed();
      controller.dispose();
      final preferences = Completer<List<PrayerAlarmConfig>>();
      final visible = Completer<void>();
      controller = HomeController(
        database: database,
        clock: () => now,
        loadAlarmPreferences: () => preferences.future,
      );
      controller.addListener(() {
        if (controller.today.every((prayer) => prayer.effectiveTime != null) &&
            !visible.isCompleted) {
          visible.complete();
        }
      });
      final refresh = controller.refresh();
      await visible.future;
      expect(preferences.isCompleted, isFalse);
      expect(controller.today.first.effectiveTime, DateTime(2026, 10, 8, 5));
      preferences.complete([]);
      await refresh;
    },
  );

  test(
    'delaying a ringing prayer does not change its configured Home time',
    () async {
      await seed();
      controller.dispose();
      controller = HomeController(
        database: database,
        clock: () => now,
        loadAlarmPreferences: () async => [
          const PrayerAlarmConfig(prayer: PrayerName.fajr, offset: 4),
        ],
      );
      await (await database.database).update(
        DatabaseHelper.instancesTable,
        {
          'fire_count': 1,
          'next_alarm_at': DateTime(2026, 10, 8, 5, 40).millisecondsSinceEpoch,
        },
        where: 'prayer_name = ?',
        whereArgs: ['Fajr'],
      );
      now = DateTime(2026, 10, 8, 5, 10);
      await controller.refresh();
      expect(
        controller.today.first.displayedAlarmTime,
        DateTime(2026, 10, 8, 5, 4),
      );
      expect(controller.today.first.nextAlarmAt, DateTime(2026, 10, 8, 5, 40));
      expect(controller.nextPrayer!.name, PrayerName.dhuhr);
    },
  );

  test(
    'reads all five rows, overrides, delayed alarms and local outcomes',
    () async {
      await seed();
      await database.setOverride(
        '2026-10-08',
        PrayerName.maghrib,
        DateTime(2026, 10, 8, 18, 3),
      );
      final db = await database.database;
      await db.update(
        DatabaseHelper.instancesTable,
        {
          'status': 'confirmed',
          'response_bucket': 'bright_green',
          'next_alarm_at': null,
        },
        where: 'prayer_name = ?',
        whereArgs: ['Fajr'],
      );
      await db.update(
        DatabaseHelper.instancesTable,
        {'status': 'missed', 'response_bucket': 'red', 'next_alarm_at': null},
        where: 'prayer_name = ?',
        whereArgs: ['Dhuhr'],
      );
      await db.update(
        DatabaseHelper.instancesTable,
        {
          'fire_count': 2,
          'next_alarm_at': DateTime(2026, 10, 8, 17, 20).millisecondsSinceEpoch,
        },
        where: 'prayer_name = ?',
        whereArgs: ['Asr'],
      );

      await controller.refresh();
      expect(controller.loadError, isNull);
      expect(controller.today.map((p) => p.name), PrayerName.values);
      expect(controller.nextPrayer!.name, PrayerName.maghrib);
      expect(
        controller.nextPrayer!.displayedAlarmTime,
        DateTime(2026, 10, 8, 18, 3),
      );
      expect(controller.today[2].displayedAlarmTime, DateTime(2026, 10, 8, 16));
      expect(controller.today[0].bucketAt(now), ResponseBucket.brightGreen);
      expect(controller.today[1].bucketAt(now), ResponseBucket.red);
      expect(controller.today[2].bucketAt(now), isNull);
      expect(controller.today[3].bucketAt(now), isNull);
    },
  );

  test('outcomes recorded by another account on this phone stay hidden, '
      'and show again for the account that recorded them', () async {
    await seed();
    final db = await database.database;
    await db.update(
      DatabaseHelper.instancesTable,
      {'history_user_id': 'account-a'},
    );
    await db.update(
      DatabaseHelper.instancesTable,
      {
        'status': 'missed',
        'response_bucket': 'red',
        'fire_count': 3,
        'next_alarm_at': null,
      },
      where: 'prayer_name = ?',
      whereArgs: ['Fajr'],
    );
    await db.update(
      DatabaseHelper.instancesTable,
      {
        'status': 'confirmed',
        'response_bucket': 'bright_green',
        'fire_count': 1,
        'next_alarm_at': null,
      },
      where: 'prayer_name = ?',
      whereArgs: ['Dhuhr'],
    );
    var account = 'account-b';
    controller.dispose();
    controller = HomeController(
      database: database,
      clock: () => now,
      accountId: () => account,
    );

    await controller.refresh();
    expect(controller.today[0].status, PrayerStatus.pending);
    expect(controller.today[0].bucketAt(now), isNull);
    expect(controller.today[0].hasStarted, isFalse);
    expect(controller.today[1].status, PrayerStatus.pending);
    expect(controller.today[1].bucketAt(now), isNull);
    // An unfired alarm holds no outcome, so it still shows its next ring.
    expect(controller.today[4].nextAlarmAt, isNotNull);

    account = 'account-a';
    controller.applyAccount();
    expect(controller.today[0].status, PrayerStatus.missed);
    expect(controller.today[0].bucketAt(now), ResponseBucket.red);
    expect(controller.today[1].bucketAt(now), ResponseBucket.brightGreen);
  });

  test(
    'processed rows display current offsets without rewriting saved outcomes',
    () async {
      await seed();
      await database.upsertPrayerSchedule(
        date: '2026-10-08',
        prayer: PrayerName.fajr,
        calculatedTime: DateTime(2026, 10, 8, 5, 16),
      );
      final db = await database.database;
      for (final (prayer, status, bucket) in [
        ('Fajr', 'missed', 'red'),
        ('Dhuhr', 'confirmed', 'bright_green'),
      ]) {
        await db.update(
          DatabaseHelper.instancesTable,
          {'status': status, 'response_bucket': bucket, 'next_alarm_at': null},
          where: 'prayer_name = ?',
          whereArgs: [prayer],
        );
      }
      await db.update(
        DatabaseHelper.instancesTable,
        {
          'fire_count': 2,
          'next_alarm_at': DateTime(2026, 10, 8, 17, 20).millisecondsSinceEpoch,
        },
        where: 'prayer_name = ?',
        whereArgs: ['Asr'],
      );
      var offset = 4;
      controller.dispose();
      controller = HomeController(
        database: database,
        clock: () => now,
        loadAlarmPreferences: () async => [
          PrayerAlarmConfig(prayer: PrayerName.fajr, offset: offset),
          const PrayerAlarmConfig(prayer: PrayerName.dhuhr, offset: -15),
          const PrayerAlarmConfig(prayer: PrayerName.asr, offset: 23),
        ],
      );
      final schedules = await database.getPrayerSchedule('2026-10-08');
      final instances = await database.getPrayerInstances('2026-10-08');
      await controller.refresh();
      expect(
        controller.today.first.displayedAlarmTime,
        DateTime(2026, 10, 8, 5, 20),
      );
      expect(
        controller.today[1].displayedAlarmTime,
        DateTime(2026, 10, 8, 13, 45),
      );
      expect(controller.today.first.status, PrayerStatus.missed);
      expect(controller.today[1].status, PrayerStatus.confirmed);
      expect(
        controller.today[2].displayedAlarmTime,
        DateTime(2026, 10, 8, 16, 23),
      );
      expect(controller.today.first.nextAlarmAt, isNull);
      expect(controller.today.first.bucketAt(now), ResponseBucket.red);
      expect(controller.today[1].bucketAt(now), ResponseBucket.brightGreen);
      offset = 7;
      await controller.refresh();
      expect(
        controller.today.first.displayedAlarmTime,
        DateTime(2026, 10, 8, 5, 23),
      );
      offset = 0;
      await controller.refresh();
      expect(
        controller.today.first.displayedAlarmTime,
        DateTime(2026, 10, 8, 5, 16),
      );
      expect(await database.getPrayerSchedule('2026-10-08'), schedules);
      expect(await database.getPrayerInstances('2026-10-08'), instances);
    },
  );

  test(
    'configured display times respect sunrise and next-prayer limits',
    () async {
      await seed();
      await database.upsertPrayerSchedule(
        date: '2026-10-08',
        prayer: PrayerName.isha,
        calculatedTime: DateTime(2026, 10, 8, 23, 50),
      );
      await database.upsertPrayerSchedule(
        date: '2026-10-09',
        prayer: PrayerName.fajr,
        calculatedTime: DateTime(2026, 10, 9, 0, 20),
      );
      final db = await database.database;
      await db.update(
        DatabaseHelper.scheduleTable,
        {'sunrise_time': DateTime(2026, 10, 8, 6).millisecondsSinceEpoch},
        where: 'date = ? AND prayer_name = ?',
        whereArgs: ['2026-10-08', 'Fajr'],
      );
      await db.update(DatabaseHelper.instancesTable, {
        'status': 'missed',
        'next_alarm_at': null,
      });
      controller.dispose();
      controller = HomeController(
        database: database,
        clock: () => now,
        loadAlarmPreferences: () async => [
          for (final prayer in [
            PrayerName.fajr,
            PrayerName.dhuhr,
            PrayerName.isha,
          ])
            PrayerAlarmConfig(prayer: prayer, offset: 120),
        ],
      );
      await controller.refresh();
      expect(
        controller.today[0].displayedAlarmTime,
        DateTime(2026, 10, 8, 5, 59),
      );
      expect(
        controller.today[1].displayedAlarmTime,
        DateTime(2026, 10, 8, 15, 59),
      );
      expect(
        controller.today[4].displayedAlarmTime,
        DateTime(2026, 10, 9, 0, 19),
      );
      expect(controller.nextPrayer!.name, PrayerName.fajr);
    },
  );

  test(
    'a preferences read error preserves rows and the last saved offsets',
    () async {
      await seed();
      final db = await database.database;
      await db.update(
        DatabaseHelper.instancesTable,
        {'status': 'missed', 'next_alarm_at': null},
        where: 'prayer_name = ?',
        whereArgs: ['Fajr'],
      );
      var fail = false;
      controller.dispose();
      controller = HomeController(
        database: database,
        clock: () => now,
        loadAlarmPreferences: () async {
          if (fail) throw StateError('preferences unavailable');
          return [const PrayerAlarmConfig(prayer: PrayerName.fajr, offset: 4)];
        },
      );
      await controller.refresh();
      expect(
        controller.today.first.displayedAlarmTime,
        DateTime(2026, 10, 8, 5, 4),
      );
      fail = true;
      await controller.refresh();
      expect(controller.loadError, isA<StateError>());
      expect(
        controller.today.first.displayedAlarmTime,
        DateTime(2026, 10, 8, 5, 4),
      );
      expect(controller.today, hasLength(5));
      fail = false;
      await controller.refresh();
      expect(controller.loadError, isNull);
    },
  );

  test('Fajr remains next until its adjusted 5:20 alarm time', () async {
    await seed();
    final db = await database.database;
    await db.update(
      DatabaseHelper.instancesTable,
      {'next_alarm_at': DateTime(2026, 10, 8, 5, 20).millisecondsSinceEpoch},
      where: 'prayer_name = ?',
      whereArgs: ['Fajr'],
    );
    now = DateTime(2026, 10, 8, 5, 18);
    await controller.refresh();
    expect(controller.nextPrayer!.name, PrayerName.fajr);
    expect(
      controller.nextPrayer!.displayedAlarmTime,
      DateTime(2026, 10, 8, 5, 20),
    );
    now = DateTime(2026, 10, 8, 5, 20, 1);
    controller.tick();
    expect(controller.nextPrayer!.name, PrayerName.dhuhr);
  });

  test('next prayer ordering follows positive and negative offsets', () async {
    await seed();
    final db = await database.database;
    for (final (prayer, time) in [
      ('Dhuhr', DateTime(2026, 10, 8, 16)),
      ('Asr', DateTime(2026, 10, 8, 14)),
    ]) {
      await db.update(
        DatabaseHelper.instancesTable,
        {'next_alarm_at': time.millisecondsSinceEpoch},
        where: 'prayer_name = ?',
        whereArgs: [prayer],
      );
    }
    now = DateTime(2026, 10, 8, 13, 50);
    await controller.refresh();
    expect(controller.nextPrayer!.name, PrayerName.asr);
    now = DateTime(2026, 10, 8, 14, 1);
    controller.tick();
    expect(controller.nextPrayer!.name, PrayerName.dhuhr);
  });

  test(
    'refresh during an active read reloads the latest saved alarm',
    () async {
      controller.dispose();
      await database.close();
      final paused = PausedInstanceReadDatabase();
      database = paused;
      now = DateTime(2026, 10, 8, 4);
      controller = HomeController(database: database, clock: () => now);
      await seed();
      final initial = controller.refresh();
      await paused.captured.future;
      final db = await database.database;
      await db.update(
        DatabaseHelper.instancesTable,
        {'next_alarm_at': DateTime(2026, 10, 8, 5, 20).millisecondsSinceEpoch},
        where: 'prayer_name = ?',
        whereArgs: ['Fajr'],
      );
      final requested = controller.refresh();
      paused.release.complete();
      await Future.wait([initial, requested]);
      expect(
        controller.today.first.displayedAlarmTime,
        DateTime(2026, 10, 8, 5, 20),
      );
    },
  );

  test(
    'a previous-day Isha alarm stays next after midnight and restart',
    () async {
      await seed();
      final db = await database.database;
      await db.update(
        DatabaseHelper.instancesTable,
        {'next_alarm_at': DateTime(2026, 10, 9, 0, 10).millisecondsSinceEpoch},
        where: 'prayer_name = ?',
        whereArgs: ['Isha'],
      );
      now = DateTime(2026, 10, 8, 23, 55);
      await controller.refresh();
      expect(controller.nextPrayer!.name, PrayerName.isha);
      now = DateTime(2026, 10, 9, 0, 1);
      controller.tick();
      expect(controller.nextPrayer!.name, PrayerName.isha);
      expect(controller.today.first.effectiveTime, DateTime(2026, 10, 9, 5));
      controller.dispose();
      controller = HomeController(database: database, clock: () => now);
      await controller.refresh();
      expect(controller.nextPrayer!.name, PrayerName.isha);
      expect(controller.today.first.effectiveTime, DateTime(2026, 10, 9, 5));
      expect(controller.today.last.effectiveTime, isNull);
      now = DateTime(2026, 10, 9, 0, 10, 1);
      controller.tick();
      expect(controller.nextPrayer!.name, PrayerName.fajr);
    },
  );

  test(
    'next prayer crosses midnight while circles stay on the current date',
    () async {
      await seed();
      now = DateTime(2026, 10, 8, 23);
      await controller.refresh();
      expect(controller.nextPrayer!.effectiveTime, DateTime(2026, 10, 9, 5));
      expect(controller.today.last.name, PrayerName.isha);
      expect(controller.today.last.effectiveTime, DateTime(2026, 10, 8, 20));
      now = DateTime(2026, 10, 9, 0, 1);
      await controller.refresh();
      expect(controller.today.first.effectiveTime, DateTime(2026, 10, 9, 5));
      expect(controller.today.last.effectiveTime, isNull);
    },
  );

  test('empty database has blank times and no invented next prayer', () async {
    await controller.refresh();
    expect(controller.loadError, isNull);
    expect(controller.nextPrayer, isNull);
    expect(controller.today, hasLength(5));
    expect(controller.today.every((p) => p.displayedAlarmTime == null), isTrue);
  });

  test('Home uses the phone zone for the day and times, not the '
      "prayer location's zone", () async {
    final settings = PrayerCalculationSettings(
      latitude: 24.8607,
      longitude: 67.0011,
      timeZone: 'Asia/Karachi',
    );
    for (final prayer in PrayerName.values) {
      await database.upsertPrayerSchedule(
        date: '2026-10-08',
        prayer: prayer,
        calculatedTime: DateTime.utc(
          2026,
          10,
          8,
          [0, 7, 10, 13, 22][prayer.index],
        ),
      );
    }
    final london = tz.getLocation('Europe/London');
    controller.dispose();
    controller = HomeController(
      database: database,
      scheduleService: PausedScheduleService(database, Future.value(settings)),
      clock: () => now,
      displayTime: (instant) => tz.TZDateTime.from(instant, london),
    );
    // It is already 9 October in Karachi but still 8 October in London.
    now = DateTime.utc(2026, 10, 8, 20, 30);
    await controller.refresh();

    expect(controller.now, tz.TZDateTime.from(now, london));
    expect(controller.today.map((prayer) => prayer.effectiveTime), [
      for (final hour in [0, 7, 10, 13, 22])
        tz.TZDateTime.from(DateTime.utc(2026, 10, 8, hour), london),
    ]);
    expect(controller.nextPrayer!.name, PrayerName.isha);
  });

  test(
    'a slow refresh selects the next prayer using the completion time',
    () async {
      final settings = PrayerCalculationSettings(
        latitude: 24.8607,
        longitude: 67.0011,
        timeZone: 'Asia/Karachi',
      );
      for (final prayer in PrayerName.values) {
        await database.upsertPrayerSchedule(
          date: '2026-10-08',
          prayer: prayer,
          calculatedTime: DateTime.utc(
            2026,
            10,
            8,
            [0, 9, 11, 13, 15][prayer.index],
          ),
        );
      }
      controller.dispose();
      final result = Completer<PrayerCalculationSettings?>();
      controller = HomeController(
        database: database,
        scheduleService: PausedScheduleService(database, result.future),
        clock: () => now,
      );
      now = DateTime.utc(2026, 10, 8, 8, 59, 59);
      final refresh = controller.refresh();
      now = DateTime.utc(2026, 10, 8, 9, 0, 1);
      result.complete(settings);
      await refresh;
      expect(controller.now, now.toLocal());
      expect(controller.nextPrayer!.name, PrayerName.asr);
    },
  );

  test(
    'cached prayers and artwork advance across boundaries and midnight',
    () async {
      await seed();
      now = DateTime(2026, 10, 8, 15, 59, 59);
      await controller.refresh();
      expect(controller.nextPrayer!.name, PrayerName.asr);
      expect(controller.artwork, HomeArtwork.daytime);
      now = DateTime(2026, 10, 8, 16, 0, 1);
      controller.tick();
      expect(controller.nextPrayer!.name, PrayerName.maghrib);
      expect(controller.artwork, HomeArtwork.evening);
      now = DateTime(2026, 10, 9, 0, 0, 1);
      controller.tick();
      expect(controller.today.first.effectiveTime, DateTime(2026, 10, 9, 5));
      expect(controller.nextPrayer!.name, PrayerName.fajr);
      expect(controller.artwork, HomeArtwork.night);
      now = DateTime(2026, 10, 10, 0, 0, 1);
      controller.tick();
      expect(controller.nextPrayer, isNull);
      expect(controller.today, hasLength(5));
      expect(
        controller.today.every((prayer) => prayer.effectiveTime == null),
        isTrue,
      );
    },
  );

  test(
    'clock ticks keep the saved timezone during a blocked refresh',
    () async {
      final settings = PrayerCalculationSettings(
        latitude: 24.8607,
        longitude: 67.0011,
        timeZone: 'Asia/Karachi',
      );
      await database.upsertPrayerSchedule(
        date: '2026-10-08',
        prayer: PrayerName.dhuhr,
        calculatedTime: DateTime.utc(2026, 10, 8, 9),
      );
      await database.upsertPrayerSchedule(
        date: '2026-10-08',
        prayer: PrayerName.asr,
        calculatedTime: DateTime.utc(2026, 10, 8, 11),
      );
      controller.dispose();
      final scheduler = PausedScheduleService(database, Future.value(settings));
      controller = HomeController(
        database: database,
        scheduleService: scheduler,
        clock: () => now,
      );
      now = DateTime.utc(2026, 10, 8, 8, 59, 59);
      await controller.refresh();
      final result = Completer<PrayerCalculationSettings?>();
      scheduler.result = result.future;
      final refresh = controller.refresh();
      now = DateTime.utc(2026, 10, 8, 9, 0, 1);
      controller.tick();
      expect(controller.isLoading, isTrue);
      expect(controller.now.hour, 14);
      expect(controller.nextPrayer!.name, PrayerName.asr);
      result.complete(settings);
      await refresh;
    },
  );

  test('fallback artwork boundaries follow the saved location timezone', () {
    final settings = PrayerCalculationSettings(
      latitude: 37.422,
      longitude: -122.084,
      timeZone: 'America/Los_Angeles',
    );
    final morning = settings.atLocation(DateTime.utc(2026, 10, 8, 17));
    expect(morning.hour, 10);
    expect(artworkForTime(now: morning), HomeArtwork.daytime);
    expect(
      artworkForTime(now: DateTime.utc(2026, 10, 8, 17)),
      HomeArtwork.evening,
    );
  });

  test(
    'clock ticks notify only when displayed time or prayer changes',
    () async {
      await seed();
      now = DateTime(2026, 10, 8, 13, 30, 20);
      await controller.refresh();
      var notifications = 0;
      controller.addListener(() => notifications++);
      now = DateTime(2026, 10, 8, 13, 30, 21);
      controller.tick();
      expect(controller.now, now);
      expect(notifications, 0);
      now = DateTime(2026, 10, 8, 13, 31);
      controller.tick();
      expect(notifications, 1);
      now = DateTime(2026, 10, 8, 14, 0, 1);
      controller.tick();
      expect(controller.nextPrayer!.name, PrayerName.asr);
      expect(notifications, 2);
    },
  );

  test(
    'artwork is evening from Asr through Maghrib and night from Isha to Fajr',
    () async {
      await seed();
      await database.setOverride(
        '2026-10-08',
        PrayerName.asr,
        DateTime(2026, 10, 8, 17),
      );
      for (final scenario in {
        DateTime(2026, 10, 8, 4, 59): HomeArtwork.night,
        DateTime(2026, 10, 8, 5): HomeArtwork.daytime,
        DateTime(2026, 10, 8, 15, 59): HomeArtwork.daytime,
        DateTime(2026, 10, 8, 16): HomeArtwork.evening,
        DateTime(2026, 10, 8, 17): HomeArtwork.evening,
        DateTime(2026, 10, 8, 17, 59): HomeArtwork.evening,
        DateTime(2026, 10, 8, 18): HomeArtwork.evening,
        DateTime(2026, 10, 8, 19, 59): HomeArtwork.evening,
        DateTime(2026, 10, 8, 20): HomeArtwork.night,
        DateTime(2026, 10, 8, 23, 59): HomeArtwork.night,
        DateTime(2026, 10, 9, 0, 1): HomeArtwork.night,
        DateTime(2026, 10, 9, 5): HomeArtwork.daytime,
      }.entries) {
        now = scenario.key;
        await controller.refresh();
        expect(controller.artwork, scenario.value, reason: '$now');
      }
    },
  );

  test('saved Isha triggers night even when Maghrib is unavailable', () async {
    await database.upsertPrayerSchedule(
      date: '2026-10-08',
      prayer: PrayerName.isha,
      calculatedTime: DateTime(2026, 10, 8, 20),
    );
    await database.setOverride(
      '2026-10-08',
      PrayerName.isha,
      DateTime(2026, 10, 8, 21),
    );
    await database.upsertPrayerSchedule(
      date: '2026-10-08',
      prayer: PrayerName.asr,
      calculatedTime: DateTime(2026, 10, 8, 16),
    );
    now = DateTime(2026, 10, 8, 19, 59);
    await controller.refresh();
    expect(controller.artwork, HomeArtwork.evening);
    for (final hour in [20, 21, 23]) {
      now = DateTime(2026, 10, 8, hour);
      await controller.refresh();
      expect(controller.artwork, HomeArtwork.night, reason: '$now');
    }
  });

  test(
    'missing location uses a schematic day, evening and night artwork cycle',
    () {
      expect(
        artworkForTime(now: DateTime(2026, 10, 8, 5, 59)),
        HomeArtwork.night,
      );
      expect(
        artworkForTime(now: DateTime(2026, 10, 8, 6)),
        HomeArtwork.daytime,
      );
      expect(
        artworkForTime(now: DateTime(2026, 10, 8, 17)),
        HomeArtwork.evening,
      );
      expect(artworkForTime(now: DateTime(2026, 10, 8, 22)), HomeArtwork.night);
    },
  );

  test('alarm preferences apply to the rows already read', () async {
    final counting = CountingReadDatabase();
    database = counting;
    await seed();
    controller.dispose();
    controller = HomeController(
      database: counting,
      clock: () => now,
      loadAlarmPreferences: () async => [
        const PrayerAlarmConfig(prayer: PrayerName.fajr, offset: 4),
      ],
    );
    now = DateTime(2026, 10, 8, 4);
    await controller.refresh();
    expect(counting.scheduleReads, 3, reason: 'today, tomorrow, yesterday');
    expect(
      controller.today.first.configuredAlarmTime,
      DateTime(2026, 10, 8, 5, 4),
    );
  });

  test(
    'alarm preferences arriving after midnight apply to the new day',
    () async {
      await seed();
      controller.dispose();
      final preferences = Completer<List<PrayerAlarmConfig>>();
      final visible = Completer<void>();
      now = DateTime(2026, 10, 8, 23, 59);
      controller = HomeController(
        database: database,
        clock: () => now,
        loadAlarmPreferences: () => preferences.future,
      );
      controller.addListener(() {
        if (controller.today.first.effectiveTime != null &&
            !visible.isCompleted) {
          visible.complete();
        }
      });
      final refresh = controller.refresh();
      await visible.future;
      now = DateTime(2026, 10, 9, 0, 1);
      preferences.complete([
        const PrayerAlarmConfig(prayer: PrayerName.fajr, offset: 4),
      ]);
      await refresh;
      expect(controller.today.first.effectiveTime, DateTime(2026, 10, 9, 5));
      expect(
        controller.today.first.configuredAlarmTime,
        DateTime(2026, 10, 9, 5, 4),
      );
    },
  );

  test('daylight is recalculated only when the location day changes', () async {
    await database.saveCalculationSettings(
      PrayerCalculationSettings(
        latitude: 24.8607,
        longitude: 67.0011,
        timeZone: 'Asia/Karachi',
      ),
    );
    now = DateTime.utc(2026, 10, 8, 12);
    await controller.refresh();
    final first = controller.daylight;
    expect(first, isNotNull);
    await controller.refresh();
    expect(identical(controller.daylight, first), isTrue);
    now = DateTime.utc(2026, 10, 9, 12);
    await controller.refresh();
    expect(controller.daylight!.sunrise.day, 9);
  });

  group('alarm access', () {
    late Object status;
    var preferences = [const PrayerAlarmConfig(prayer: PrayerName.fajr)];

    HomeController withAccess({bool loadPreferences = true}) {
      controller.dispose();
      return controller = HomeController(
        database: database,
        clock: () => now,
        loadAlarmPreferences: loadPreferences ? () async => preferences : null,
        loadAlarmStatus: () async {
          final value = status;
          if (value is Exception) throw value;
          return AlarmDeliveryStatus.fromMap(value as Map<Object?, Object?>);
        },
      );
    }

    setUp(() {
      preferences = [const PrayerAlarmConfig(prayer: PrayerName.fajr)];
    });

    test('notifications off with Fajr on blocks notifications', () async {
      status = {'exact': true, 'notifications': false};
      await withAccess().refresh();
      expect(controller.blockedAlarmAccess, {AlarmAccess.notifications});
    });

    test('the notice clears once access returns', () async {
      status = {'exact': true, 'notifications': false};
      await withAccess().refresh();
      status = {'exact': true, 'notifications': true};
      await controller.refresh();
      expect(controller.blockedAlarmAccess, isEmpty);
    });

    test('a failed read keeps the last known state', () async {
      status = {'exact': false, 'notifications': true};
      await withAccess().refresh();
      status = Exception('channel closed');
      await controller.refresh();
      expect(controller.blockedAlarmAccess, {AlarmAccess.exactAlarms});
    });

    test('an incomplete read never shows a notice', () async {
      status = {'notifications': false};
      await withAccess().refresh();
      expect(controller.blockedAlarmAccess, isEmpty);
    });

    test('no enabled alarm means no notice', () async {
      status = {'exact': false, 'notifications': false};
      preferences = [
        for (final prayer in PrayerName.values)
          PrayerAlarmConfig(prayer: prayer, enabled: false),
      ];
      await withAccess().refresh();
      expect(controller.blockedAlarmAccess, isEmpty);
    });

    test('both off are both blocked', () async {
      status = {'exact': false, 'notifications': false};
      await withAccess().refresh();
      expect(controller.blockedAlarmAccess, {
        AlarmAccess.notifications,
        AlarmAccess.exactAlarms,
      });
    });

    test('a first read that throws shows no notice', () async {
      status = Exception('channel closed');
      await withAccess().refresh();
      expect(controller.blockedAlarmAccess, isEmpty);
    });

    test(
      'a recheck updates access while a slow refresh waits on location',
      () async {
        status = {'exact': false, 'notifications': true};
        final location = Completer<PrayerCalculationSettings?>();
        controller.dispose();
        controller = HomeController(
          database: database,
          clock: () => now,
          scheduleService: PausedScheduleService(database, location.future),
          loadAlarmPreferences: () async => preferences,
          loadAlarmStatus: () async =>
              AlarmDeliveryStatus.fromMap(status as Map<Object?, Object?>),
        );
        final slow = controller.refresh(updateLocation: true);
        // The database does real I/O before the refresh reads alarm access.
        for (var i = 0; i < 200 && controller.blockedAlarmAccess.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        expect(controller.blockedAlarmAccess, {AlarmAccess.exactAlarms});
        status = {'exact': true, 'notifications': true};
        var notified = 0;
        controller.addListener(() => notified++);
        await controller.recheckAlarmAccess();
        expect(controller.blockedAlarmAccess, isEmpty);
        expect(notified, greaterThan(0));
        location.complete(null);
        await slow;
      },
    );

    test('no preferences loader means no notice', () async {
      status = {'exact': false, 'notifications': false};
      await withAccess(loadPreferences: false).refresh();
      expect(controller.blockedAlarmAccess, isEmpty);
    });
  });
}
