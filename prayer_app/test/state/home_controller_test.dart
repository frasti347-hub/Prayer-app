import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/home_artwork.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/prayer_schedule_service.dart';
import 'package:prayer_app/state/home_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
        controller.nextPrayer!.effectiveTime,
        DateTime(2026, 10, 8, 18, 3),
      );
      expect(
        controller.today[2].displayedAlarmTime,
        DateTime(2026, 10, 8, 17, 20),
      );
      expect(controller.today[0].bucketAt(now), ResponseBucket.brightGreen);
      expect(controller.today[1].bucketAt(now), ResponseBucket.red);
      expect(controller.today[2].bucketAt(now), isNull);
      expect(controller.today[3].bucketAt(now), isNull);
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
      expect(controller.now, settings.atLocation(now));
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
}
