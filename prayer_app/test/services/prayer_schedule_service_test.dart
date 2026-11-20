import 'dart:io';

import 'package:adhan_dart/adhan_dart.dart' as adhan;

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/prayer_location_service.dart';
import 'package:prayer_app/services/prayer_schedule_service.dart';
import 'package:prayer_app/state/home_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeLocation implements PrayerLocationService {
  PrayerCalculationSettings settings = PrayerCalculationSettings(
    latitude: 24.8607,
    longitude: 67.0011,
    timeZone: 'Asia/Karachi',
    method: PrayerCalculationMethod.karachi,
    madhab: PrayerMadhab.hanafi,
  );
  Object? error;
  final requests = <bool>[];

  @override
  Future<PrayerCalculationSettings> locate({
    required bool requestPermission,
  }) async {
    requests.add(requestPermission);
    if (error != null) throw error!;
    return settings;
  }
}

void main() {
  sqfliteFfiInit();
  late DatabaseHelper database;
  late FakeLocation location;
  late PrayerScheduleService service;
  final now = DateTime.utc(2026, 10, 18, 12);

  setUp(() {
    database = DatabaseHelper(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    location = FakeLocation();
    service = PrayerScheduleService(database: database, location: location);
  });
  tearDown(() => database.close());

  test(
    'fresh install before Fajr retains Isha across the local year boundary',
    () async {
      // Jan 1, 01:00 in Karachi, while the UTC date is still Dec 31.
      final overnight = DateTime.utc(2026, 12, 31, 20);
      await service.refresh(overnight, updateLocation: true);
      final previous = await database.getPrayerSchedule('2026-12-31');
      final current = await database.getPrayerSchedule('2027-01-01');
      final outcomes = await database.getPrayerInstances('2026-12-31');
      final isha = previous.singleWhere((r) => r['prayer_name'] == 'Isha');
      final fajr = current.singleWhere((r) => r['prayer_name'] == 'Fajr');
      expect(
        isha['calculated_time'] as int,
        lessThan(overnight.millisecondsSinceEpoch),
      );
      expect(
        fajr['calculated_time'] as int,
        greaterThan(overnight.millisecondsSinceEpoch),
      );
      expect(
        outcomes.singleWhere((r) => r['prayer_name'] == 'Isha')['status'],
        'pending',
      );
      expect(await database.getPrayerSchedule('2027-01-02'), hasLength(5));

      final db = await database.database;
      await db.update(
        DatabaseHelper.instancesTable,
        {'status': 'confirmed'},
        where: 'date = ? AND prayer_name = ?',
        whereArgs: ['2026-12-31', 'Isha'],
      );
      await service.refresh(overnight);
      expect(
        (await database.getPrayerInstances('2026-12-31'))
            .singleWhere((r) => r['prayer_name'] == 'Isha')['status'],
        'confirmed',
      );
    },
  );

  test(
    'existing schedules backfill yesterday without replacing saved outcomes',
    () async {
      await service.refresh(now, updateLocation: true);
      final db = await database.database;
      await db.delete(
        DatabaseHelper.instancesTable,
        where: 'date = ?',
        whereArgs: ['2026-10-17'],
      );
      await db.delete(
        DatabaseHelper.scheduleTable,
        where: 'date = ?',
        whereArgs: ['2026-10-17'],
      );
      final today = await database.getPrayerInstances('2026-10-18');
      await service.refresh(now);
      expect(await database.getPrayerSchedule('2026-10-17'), hasLength(5));
      expect(await database.getPrayerInstances('2026-10-17'), hasLength(5));
      expect(await database.getPrayerInstances('2026-10-18'), today);
    },
  );

  test(
    'a queued location request runs after a failed maintenance refresh',
    () async {
      var builds = 0;
      service.beforeScheduleChange = () async {
        if (++builds == 1) throw StateError('temporary maintenance failure');
      };
      final first = service.refresh(now);
      final failed = expectLater(first, throwsStateError);
      final requested = service.refresh(
        now,
        updateLocation: true,
        requestPermission: true,
      );
      await failed;
      expect(await requested, isNotNull);
      expect(location.requests, [false, true]);
      expect(await database.getPrayerSchedule('2026-10-18'), hasLength(5));
    },
  );

  test(
    'persisted complete schedules skip writes and still reconcile alarms',
    () async {
      await service.refresh(now, updateLocation: true);
      final db = await database.database;
      await db.execute(
        '''CREATE TRIGGER reject_cached_update BEFORE UPDATE ON prayer_schedule
      BEGIN SELECT RAISE(ABORT, 'complete schedules must not be rewritten'); END''',
      );
      await db.execute(
        '''CREATE TRIGGER reject_cached_settings BEFORE INSERT ON prayer_calculation_settings
      BEGIN SELECT RAISE(ABORT, 'unchanged settings must not be rewritten'); END''',
      );
      var flushed = 0;
      var reconciled = 0;
      final reopened =
          PrayerScheduleService(database: database, location: location)
            ..beforeScheduleChange = () async {
              flushed++;
            }
            ..onSchedulesChanged = () async {
              reconciled++;
            };
      await reopened.refresh(now);
      expect(flushed, 1);
      expect(reconciled, 1);
      expect(location.requests, hasLength(1));
    },
  );

  test(
    'rolling the window writes the missing day and preserves complete days',
    () async {
      await service.refresh(now, updateLocation: true);
      await (await database.database).execute(
        '''CREATE TRIGGER reject_existing_day BEFORE UPDATE ON prayer_schedule
      WHEN NEW.date = '2026-10-19'
      BEGIN SELECT RAISE(ABORT, 'the retained day must not be rewritten'); END''',
      );
      final retained = await database.getPrayerSchedule('2026-10-19');
      await service.refresh(now.add(const Duration(days: 1)));
      expect(await database.getPrayerSchedule('2026-10-19'), retained);
      expect(await database.getPrayerSchedule('2026-10-20'), hasLength(5));
      expect(await database.getPrayerInstances('2026-10-20'), hasLength(5));
    },
  );

  for (final missing in ['schedule', 'instance', 'sunrise']) {
    test(
      'refills missing $missing coverage despite matching saved settings',
      () async {
        await service.refresh(now, updateLocation: true);
        final db = await database.database;
        if (missing == 'sunrise') {
          await db.update(
            DatabaseHelper.scheduleTable,
            {'sunrise_time': null},
            where: 'date = ?',
            whereArgs: ['2026-10-18'],
          );
        } else {
          await db.delete(
            DatabaseHelper.instancesTable,
            where: 'date = ? AND prayer_name = ?',
            whereArgs: ['2026-10-18', 'Fajr'],
          );
          if (missing == 'schedule') {
            await db.delete(
              DatabaseHelper.scheduleTable,
              where: 'date = ? AND prayer_name = ?',
              whereArgs: ['2026-10-18', 'Fajr'],
            );
          }
        }
        await service.refresh(now);
        expect(
          await database.completeScheduleDates(['2026-10-18', '2026-10-19']),
          {'2026-10-18', '2026-10-19'},
        );
      },
    );
  }

  test('calculation matches the published Adhan reference fixture', () {
    // adhan_dart 2.0.1 test/prayer_times_test.dart, sourced from:
    // https://github.com/batoulapps/adhan-js/blob/master/test/adhan.test.ts
    final settings = PrayerCalculationSettings(
      latitude: 35.775,
      longitude: -78.6336,
      timeZone: 'America/New_York',
      method: PrayerCalculationMethod.northAmerica,
      madhab: PrayerMadhab.hanafi,
    );
    final times = PrayerScheduleService.calculate(
      DateTime.utc(2015, 7, 12),
      settings,
    );
    expect(
      times.values.map((instant) {
        final local = settings.atLocation(instant);
        return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
      }),
      ['04:42', '13:21', '18:22', '20:32', '21:57'],
    );
  });

  test('polar day and polar night still produce five ordered prayer times', () {
    // Tromsø has no sunset in late June and no sunrise in late December.
    final settings = PrayerCalculationSettings(
      latitude: 69.6492,
      longitude: 18.9553,
      timeZone: 'Europe/Oslo',
    );
    for (final date in [
      DateTime.utc(2026, 6, 21),
      DateTime.utc(2026, 12, 21),
    ]) {
      final times = PrayerScheduleService.calculate(
        date,
        settings,
      ).values.toList();
      for (var i = 1; i < times.length; i++) {
        expect(times[i].isAfter(times[i - 1]), isTrue, reason: '$date $i');
      }
      expect(
        () => PrayerScheduleService.daylightFor(date, settings),
        returnsNormally,
      );
    }
  });

  test('a day is well formed only when each time strictly follows the last', () {
    final start = DateTime.utc(2026, 6, 21, 2);
    List<DateTime> day(List<int> minutesAfterStart) => [
      for (final minutes in minutesAfterStart)
        start.add(Duration(minutes: minutes)),
    ];
    expect(
      PrayerScheduleService.wellFormedDay(day([0, 90, 480, 720, 1080, 1170])),
      isTrue,
    );
    // Two equal times mean the sun never crossed that angle.
    expect(
      PrayerScheduleService.wellFormedDay(day([0, 90, 480, 720, 720, 810])),
      isFalse,
    );
    expect(
      PrayerScheduleService.wellFormedDay(day([0, 90, 480, 470, 1080, 1170])),
      isFalse,
    );
    // A gap of a full day means the sunset belongs to another day.
    expect(
      PrayerScheduleService.wellFormedDay(day([0, 90, 480, 720, 2160, 2250])),
      isFalse,
    );
    expect(
      PrayerScheduleService.wellFormedDay(day([0, 90, 480, 720, 2159, 2250])),
      isTrue,
    );
  });

  test('the poles themselves produce five ordered prayer times', () {
    for (final latitude in [90.0, -90.0]) {
      final settings = PrayerCalculationSettings(
        latitude: latitude,
        longitude: 0,
        timeZone: 'UTC',
      );
      for (final date in [
        DateTime.utc(2026, 3, 20),
        DateTime.utc(2026, 6, 21),
        DateTime.utc(2026, 12, 21),
      ]) {
        final times = PrayerScheduleService.calculate(
          date,
          settings,
        ).values.toList();
        for (var i = 1; i < times.length; i++) {
          expect(
            times[i].isAfter(times[i - 1]),
            isTrue,
            reason: '$latitude $date $i',
          );
        }
        expect(
          () => PrayerScheduleService.daylightFor(date, settings),
          returnsNormally,
        );
      }
    }
  });

  test('short summer nights keep the location latitude', () {
    // Oslo's midsummer Isha falls a full day after Fajr; that is valid.
    final settings = PrayerCalculationSettings(
      latitude: 59.9139,
      longitude: 10.7522,
      timeZone: 'Europe/Oslo',
    );
    final date = DateTime.utc(2026, 6, 21);
    final parameters = adhan.CalculationMethodParameters.muslimWorldLeague()
      ..madhab = adhan.Madhab.shafi;
    final direct = adhan.PrayerTimes(
      coordinates: adhan.Coordinates(settings.latitude, settings.longitude),
      date: date,
      calculationParameters: parameters,
    );
    expect(PrayerScheduleService.calculate(date, settings), {
      PrayerName.fajr: direct.fajr.toUtc(),
      PrayerName.dhuhr: direct.dhuhr.toUtc(),
      PrayerName.asr: direct.asr.toUtc(),
      PrayerName.maghrib: direct.maghrib.toUtc(),
      PrayerName.isha: direct.isha.toUtc(),
    });
  });

  test(
    'phone location creates five ordered schedules and instances per day',
    () async {
      final settings = await service.refresh(
        now,
        updateLocation: true,
        requestPermission: true,
      );
      expect(settings!.timeZone, 'Asia/Karachi');
      expect(location.requests, [true]);
      for (final date in ['2026-10-18', '2026-10-19']) {
        final rows = await database.getPrayerSchedule(date);
        final instances = await database.getPrayerInstances(date);
        expect(
          rows.map((r) => r['prayer_name']),
          PrayerName.values.map((p) => p.storedValue),
        );
        expect(instances, hasLength(5));
        final sunrise = rows.first['sunrise_time'] as int;
        expect(sunrise, greaterThan(rows.first['calculated_time'] as int));
        expect(sunrise, lessThan(rows[1]['calculated_time'] as int));
        final times = rows.map((r) => r['calculated_time'] as int).toList();
        expect(times, orderedEquals([...times]..sort()));
        for (var i = 0; i < 5; i++) {
          expect(instances[i]['next_alarm_at'], times[i]);
          expect(instances[i]['status'], PrayerStatus.pending.name);
          final local = settings.atLocation(
            DateTime.fromMillisecondsSinceEpoch(times[i], isUtc: true),
          );
          expect(local.day.toString(), date.substring(8));
        }
        // Karachi Fajr and solar noon must be plausible local times, not UTC hours.
        expect(
          settings
              .atLocation(
                DateTime.fromMillisecondsSinceEpoch(times[0], isUtc: true),
              )
              .hour,
          inInclusiveRange(4, 6),
        );
        expect(
          settings
              .atLocation(
                DateTime.fromMillisecondsSinceEpoch(times[1], isUtc: true),
              )
              .hour,
          12,
        );
      }
    },
  );

  test('calculation changes replace custom times and preserve fired alarm outcomes', () async {
    await service.refresh(now, updateLocation: true);
    final override = DateTime.utc(2026, 10, 18, 1);
    await database.setOverride('2026-10-18', PrayerName.fajr, override);
    final db = await database.database;
    await db.update(
      DatabaseHelper.instancesTable,
      {'fire_count': 2, 'next_alarm_at': now.millisecondsSinceEpoch + 600000},
      where: 'date = ? AND prayer_name = ?',
      whereArgs: ['2026-10-18', 'Asr'],
    );
    await db.update(
      DatabaseHelper.instancesTable,
      {
        'status': 'confirmed',
        'response_bucket': 'bright_green',
        'confirmed_at': now.millisecondsSinceEpoch,
        'next_alarm_at': null,
      },
      where: 'date = ? AND prayer_name = ?',
      whereArgs: ['2026-10-18', 'Dhuhr'],
    );
    final before = await database.getPrayerInstances('2026-10-18');
    await service.saveCalculation(
      PrayerCalculationMethod.egyptian,
      PrayerMadhab.shafi,
      now,
    );
    final after = await database.getPrayerInstances('2026-10-18');
    expect(after.map((r) => r['id']), before.map((r) => r['id']));
    final updatedSettings = (await database.getCalculationSettings())!;
    final expectedFajr = PrayerScheduleService.calculate(
      DateTime.utc(2026, 10, 18),
      updatedSettings,
    )[PrayerName.fajr]!;
    expect(after[0]['effective_time'], expectedFajr.millisecondsSinceEpoch);
    expect(
      (await database.getPrayerSchedule('2026-10-18'))[0]['override_time'],
      isNull,
    );
    expect(after[1], before[1]);
    expect(after[2], before[2]);
    expect(await database.getPrayerInstances('2026-10-19'), hasLength(5));
    expect(location.requests, hasLength(1));
  });

  test(
    'ordinary refresh and unchanged calculation settings retain custom times',
    () async {
      await service.refresh(now, updateLocation: true);
      final override = DateTime.utc(2026, 10, 18, 1);
      await database.setOverride('2026-10-18', PrayerName.fajr, override);
      final original = (await database.getPrayerSchedule('2026-10-18'))[0];
      await service.refresh(now);
      await service.saveCalculation(
        location.settings.method,
        location.settings.madhab,
        now,
      );
      expect((await database.getPrayerSchedule('2026-10-18'))[0], original);
    },
  );

  test(
    'switching to Hanafi updates missed Asr time without rewriting its outcome',
    () async {
      location.settings = location.settings.withCalculation(
        PrayerCalculationMethod.karachi,
        PrayerMadhab.shafi,
      );
      await service.refresh(now, updateLocation: true);
      final db = await database.database;
      await db.update(
        DatabaseHelper.instancesTable,
        {
          'status': 'missed',
          'response_bucket': 'red',
          'fire_count': 0,
          'next_alarm_at': null,
        },
        where: 'date = ? AND prayer_name = ?',
        whereArgs: ['2026-10-18', 'Asr'],
      );
      final original = (await database.getPrayerInstances('2026-10-18'))[2];
      await service.saveCalculation(
        PrayerCalculationMethod.karachi,
        PrayerMadhab.hanafi,
        now,
      );
      final settings = (await database.getCalculationSettings())!;
      final expected = PrayerScheduleService.calculate(
        DateTime.utc(2026, 10, 18),
        settings,
      )[PrayerName.asr]!;
      expect(
        expected.millisecondsSinceEpoch,
        greaterThan(original['effective_time'] as int),
      );
      final schedule = (await database.getPrayerSchedule('2026-10-18'))[2];
      expect(schedule['calculated_time'], expected.millisecondsSinceEpoch);
      expect(schedule['effective_time'], expected.millisecondsSinceEpoch);
      expect((await database.getPrayerInstances('2026-10-18'))[2], original);
      final home = HomeController(
        database: database,
        scheduleService: service,
        clock: () => now,
      );
      try {
        await home.refresh();
        final asr = home.today[PrayerName.asr.index];
        expect(asr.displayedAlarmTime, expected.toLocal());
        expect(asr.status, PrayerStatus.missed);
        expect(asr.responseBucket, ResponseBucket.red);
        expect(asr.nextAlarmAt, isNull);
      } finally {
        home.dispose();
      }
    },
  );

  test('denied permission writes no invented schedule and prompts only on explicit retry', () async {
    location.error = const PrayerLocationException(
      PrayerLocationProblem.permissionDenied,
    );
    expect(
      await service.refresh(now, updateLocation: true, requestPermission: true),
      isNull,
    );
    await service.refresh(now);
    await service.refresh(now, updateLocation: true, requestPermission: true);
    expect(location.requests, [true, false]);
    expect(await database.getPrayerSchedule('2026-10-18'), isEmpty);
    location.error = null;
    expect(await service.retryLocation(now), isNotNull);
    expect(location.requests.last, isTrue);
    expect(service.locationError, isNull);
  });

  test(
    'home refresh does not request a location grant after onboarding',
    () async {
      location.error = const PrayerLocationException(
        PrayerLocationProblem.permissionDenied,
      );
      final home = HomeController(
        database: database,
        scheduleService: service,
        clock: () => now,
      );
      addTearDown(home.dispose);
      await home.refresh(updateLocation: true);
      expect(location.requests, [false]);
      expect(home.scheduleError, isA<PrayerLocationException>());
      location.error = null;
      await service.retryLocation(now);
      expect(location.requests.last, isTrue);
    },
  );

  test(
    'saved location generates new days offline and retains calculation choices',
    () async {
      await service.refresh(now, updateLocation: true);
      await service.saveCalculation(
        PrayerCalculationMethod.karachi,
        PrayerMadhab.hanafi,
        now,
      );
      location.error = const PrayerLocationException(
        PrayerLocationProblem.disabled,
      );
      final settings = await service.refresh(
        now.add(const Duration(days: 2)),
        updateLocation: true,
      );
      expect(settings!.method, PrayerCalculationMethod.karachi);
      expect(settings.madhab, PrayerMadhab.hanafi);
      expect(service.locationError, isA<PrayerLocationException>());
      expect(await database.getPrayerInstances('2026-10-20'), hasLength(5));
      expect(await database.getPrayerInstances('2026-10-21'), hasLength(5));
    },
  );

  test('home uses location date across midnight and rolls over without another GPS request', () async {
    var clock = DateTime.utc(2026, 10, 18, 18, 59);
    final controller = HomeController(
      database: database,
      scheduleService: service,
      clock: () => clock,
    );
    addTearDown(controller.dispose);
    await controller.refresh(updateLocation: true);
    expect(controller.now.day, 18);
    expect(controller.now.hour, 23);
    expect(controller.nextPrayer!.effectiveTime!.day, 19);
    expect(controller.nextPrayer!.effectiveTime!.hour, inInclusiveRange(4, 6));
    clock = DateTime.utc(2026, 10, 18, 19, 1);
    await controller.refresh();
    expect(controller.loadError, isNull);
    expect(controller.now.day, 19);
    expect(controller.today.every((p) => p.effectiveTime!.day == 19), isTrue);
    expect(await database.getPrayerInstances('2026-10-20'), hasLength(5));
    expect(location.requests, hasLength(1));
  });

  test(
    'DST days use separate local calendar dates and correct zone offsets',
    () async {
      final settings = PrayerCalculationSettings(
        latitude: 40.7128,
        longitude: -74.0060,
        timeZone: 'America/New_York',
      );
      await service.buildSchedules(DateTime.utc(2026, 3, 7, 17), settings);
      final before = (await database.getPrayerSchedule('2026-03-07'))[1];
      final after = (await database.getPrayerSchedule('2026-03-08'))[1];
      DateTime local(Map<String, Object?> row) => settings.atLocation(
        DateTime.fromMillisecondsSinceEpoch(
          row['calculated_time'] as int,
          isUtc: true,
        ),
      );
      expect(local(before).timeZoneOffset, const Duration(hours: -5));
      expect(local(after).timeZoneOffset, const Duration(hours: -4));
      expect(local(after).hour - local(before).hour, 1);
    },
  );

  test('location and choices persist through database reopen', () async {
    final temp = await Directory.systemTemp.createTemp('prayer-schedule-');
    final disk = DatabaseHelper(
      factory: databaseFactoryFfi,
      path: '${temp.path}/prayers.db',
    );
    try {
      final first = PrayerScheduleService(database: disk, location: location);
      await first.refresh(now, updateLocation: true);
      await first.saveCalculation(
        PrayerCalculationMethod.karachi,
        PrayerMadhab.hanafi,
        now,
      );
      final original = await disk.getPrayerInstances('2026-10-18');
      await disk.close();
      final reopened = PrayerScheduleService(
        database: disk,
        location: location,
      );
      await reopened.refresh(now);
      expect(
        (await disk.getCalculationSettings())!.madhab,
        PrayerMadhab.hanafi,
      );
      expect(await disk.getPrayerInstances('2026-10-18'), original);
      expect(location.requests, hasLength(1));
    } finally {
      await disk.close();
      await temp.delete(recursive: true);
    }
  });

  test(
    'invalid coordinates, timezone and incomplete days are rejected',
    () async {
      expect(
        () => PrayerCalculationSettings(
          latitude: double.nan,
          longitude: 0,
          timeZone: 'UTC',
        ),
        throwsArgumentError,
      );
      expect(
        () => PrayerCalculationSettings(
          latitude: 0,
          longitude: 181,
          timeZone: 'UTC',
        ),
        throwsArgumentError,
      );
      expect(
        () => PrayerCalculationSettings(
          latitude: 0,
          longitude: 0,
          timeZone: 'Invalid/Zone',
        ),
        throwsA(anything),
      );
      await expectLater(
        database.saveCalculatedSchedules({
          '2026-10-18': {PrayerName.fajr: now},
        }),
        throwsArgumentError,
      );
      expect(await database.getPrayerSchedule('2026-10-18'), isEmpty);
    },
  );

  test('a failed insert rolls back both days and all instances', () async {
    final db = await database.database;
    await db.execute(
      '''CREATE TRIGGER reject_schedule BEFORE INSERT ON prayer_schedule
      WHEN NEW.date = '2026-10-19' AND NEW.prayer_name = 'Maghrib'
      BEGIN SELECT RAISE(ABORT, 'simulated disk write failure'); END''',
    );
    await expectLater(
      service.buildSchedules(now, location.settings),
      throwsA(isA<DatabaseException>()),
    );
    for (final date in ['2026-10-18', '2026-10-19']) {
      expect(await database.getPrayerSchedule(date), isEmpty);
      expect(await database.getPrayerInstances(date), isEmpty);
    }
  });

  test(
    'a failed calculation save keeps the previous settings and timetable',
    () async {
      await service.refresh(now, updateLocation: true);
      final original = (await database.getCalculationSettings())!;
      final schedules = await database.getPrayerSchedule('2026-10-18');
      final instances = await database.getPrayerInstances('2026-10-18');
      final db = await database.database;
      await db.execute(
        '''CREATE TRIGGER reject_recalculation BEFORE UPDATE ON prayer_schedule
      WHEN NEW.prayer_name = 'Asr'
      BEGIN SELECT RAISE(ABORT, 'simulated full disk'); END''',
      );

      await expectLater(
        service.saveCalculation(
          PrayerCalculationMethod.egyptian,
          PrayerMadhab.shafi,
          now,
        ),
        throwsA(isA<DatabaseException>()),
      );
      final saved = (await database.getCalculationSettings())!;
      expect(saved.method, original.method);
      expect(saved.madhab, original.madhab);
      expect(await database.getPrayerSchedule('2026-10-18'), schedules);
      expect(await database.getPrayerInstances('2026-10-18'), instances);

      await db.execute('DROP TRIGGER reject_recalculation');
      await service.saveCalculation(
        PrayerCalculationMethod.egyptian,
        PrayerMadhab.shafi,
        now,
      );
      expect(
        (await database.getCalculationSettings())!.method,
        PrayerCalculationMethod.egyptian,
      );
      expect(await database.getPrayerSchedule('2026-10-18'), isNot(schedules));
    },
  );

  test(
    'a failed location save keeps the previous location and timetable',
    () async {
      await service.refresh(now, updateLocation: true);
      final schedules = await database.getPrayerSchedule('2026-10-18');
      final original = location.settings;
      location.settings = PrayerCalculationSettings(
        latitude: 34.0522,
        longitude: -118.2437,
        timeZone: 'America/Los_Angeles',
      );
      await (await database.database).execute(
        '''CREATE TRIGGER reject_relocation BEFORE UPDATE ON prayer_schedule
      BEGIN SELECT RAISE(ABORT, 'simulated full disk'); END''',
      );
      await expectLater(
        service.retryLocation(now),
        throwsA(isA<DatabaseException>()),
      );
      final saved = (await database.getCalculationSettings())!;
      expect(saved.timeZone, original.timeZone);
      expect(saved.latitude, original.latitude);
      expect(saved.longitude, original.longitude);
      expect(await database.getPrayerSchedule('2026-10-18'), schedules);
    },
  );

  test('travel across the date line retains responses and refreshes pending prayers offline', () async {
    final instant = DateTime.utc(2026, 10, 18, 10);
    location.settings = PrayerCalculationSettings(
      latitude: -36.8485,
      longitude: 174.7633,
      timeZone: 'Pacific/Auckland',
    );
    await service.refresh(instant, updateLocation: true);
    final rows = await database.getPrayerInstances('2026-10-18');
    final db = await database.database;
    await db.update(
      'prayer_instances',
      {
        'status': 'confirmed',
        'fire_count': 1,
        'confirmed_at': instant.millisecondsSinceEpoch,
        'response_bucket': ResponseBucket.brightGreen.storedValue,
        'next_alarm_at': null,
        'history_upload_failed': 1,
        'history_user_id': 'traveler',
      },
      where: 'id=?',
      whereArgs: [rows.first['id']],
    );
    final confirmed = (await database.getPrayerInstances('2026-10-18')).first;
    final override = DateTime.utc(2026, 10, 18, 23);
    expect(
      await database.setOverride('2026-10-18', PrayerName.asr, override),
      isTrue,
    );
    location.settings = PrayerCalculationSettings(
      latitude: 21.3099,
      longitude: -157.8581,
      timeZone: 'Pacific/Honolulu',
    );
    final settings = (await service.retryLocation(instant))!;
    expect(settings.atLocation(instant).hour, 0);
    expect(settings.timeZone, 'Pacific/Honolulu');
    final changed = await database.getPrayerSchedule('2026-10-18');
    expect(changed[2]['effective_time'], override.millisecondsSinceEpoch);
    final noon = DateTime.fromMillisecondsSinceEpoch(
      changed[1]['effective_time'] as int,
      isUtc: true,
    );
    expect(settings.atLocation(noon).hour, 12);
    expect((await database.getPrayerInstances('2026-10-18')).first, confirmed);
    expect(await database.getPrayerInstances('2026-10-19'), hasLength(5));

    location.error = const PrayerLocationException(
      PrayerLocationProblem.disabled,
    );
    await service.refresh(
      instant.add(const Duration(days: 1)),
      updateLocation: true,
    );
    expect(
      (await database.getCalculationSettings())!.timeZone,
      'Pacific/Honolulu',
    );
    expect(await database.getPrayerInstances('2026-10-20'), hasLength(5));
    expect((await database.getPrayerInstances('2026-10-18')).first, confirmed);
  });

  test(
    'version-one migration preserves existing schedule and prayer state',
    () async {
      final temp = await Directory.systemTemp.createTemp('prayer-migration-');
      final disk = DatabaseHelper(
        factory: databaseFactoryFfi,
        path: '${temp.path}/prayers.db',
      );
      try {
        await disk.upsertPrayerSchedule(
          date: '2026-10-18',
          prayer: PrayerName.fajr,
          calculatedTime: now,
        );
        await disk.createPrayerInstances('2026-10-18');
        final before = await disk.getPrayerInstances('2026-10-18');
        final db = await disk.database;
        await db.execute('DROP TABLE prayer_calculation_settings');
        await db.execute('DROP TABLE prayer_test_records');
        await db.execute(
          'ALTER TABLE prayer_schedule DROP COLUMN sunrise_time',
        );
        await db.execute(
          'ALTER TABLE prayer_instances DROP COLUMN history_user_id',
        );
        await db.execute(
          'ALTER TABLE prayer_instances DROP COLUMN follow_up_at',
        );
        await db.execute(
          'ALTER TABLE prayer_instances DROP COLUMN delay_count',
        );
        await db.setVersion(1);
        await disk.close();
        expect(await disk.getCalculationSettings(), isNull);
        expect(await disk.getPrayerInstances('2026-10-18'), before);
        expect(
          await (await disk.database).getVersion(),
          DatabaseHelper.schemaVersion,
        );
        await disk.saveCalculationSettings(location.settings);
        expect((await disk.getCalculationSettings())!.timeZone, 'Asia/Karachi');
      } finally {
        await disk.close();
        await temp.delete(recursive: true);
      }
    },
  );
}
