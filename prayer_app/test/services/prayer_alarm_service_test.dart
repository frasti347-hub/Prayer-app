import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late DatabaseHelper database;
  late int id;
  final confirmed = DateTime.utc(2026, 10, 19, 0, 12);
  setUp(() async {
    database = DatabaseHelper(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await database.upsertPrayerSchedule(
      date: '2026-10-19',
      prayer: PrayerName.fajr,
      calculatedTime: confirmed,
    );
    await database.createPrayerInstances('2026-10-19');
    id = (await database.getPrayerInstances('2026-10-19')).single['id'] as int;
    await (await database.database).update('prayer_instances', {
      'status': 'confirmed',
      'confirmed_at': confirmed.millisecondsSinceEpoch,
      'response_bucket': 'green_yellow',
      'history_upload_failed': 1,
      'history_user_id': 'owner-a',
      'next_alarm_at': null,
      'fire_count': 2,
    });
  });
  tearDown(() => database.close());
  group('alarm-critical access', () {
    test('notifications off is missing', () {
      final status = AlarmDeliveryStatus.fromMap({
        'exact': true,
        'notifications': false,
      });
      expect(status.checked, isTrue);
      expect(status.missing, {AlarmAccess.notifications});
    });
    test('exact alarms off is missing', () {
      final status = AlarmDeliveryStatus.fromMap({
        'exact': false,
        'notifications': true,
      });
      expect(status.missing, {AlarmAccess.exactAlarms});
    });
    test('both off are missing and softer access is ignored', () {
      final status = AlarmDeliveryStatus.fromMap({
        'exact': false,
        'notifications': false,
        'fullScreen': false,
        'overlay': false,
      });
      expect(status.missing, {
        AlarmAccess.notifications,
        AlarmAccess.exactAlarms,
      });
    });
    test('full-screen off alone is not missing', () {
      final status = AlarmDeliveryStatus.fromMap({
        'exact': true,
        'notifications': true,
        'fullScreen': false,
      });
      expect(status.missing, isEmpty);
    });
    test('an incomplete read is unchecked and reports nothing', () {
      final status = AlarmDeliveryStatus.fromMap({'notifications': false});
      expect(status.checked, isFalse);
      expect(status.missing, isEmpty);
    });
    test('the unsupported default is unchecked and reports nothing', () {
      const status = AlarmDeliveryStatus();
      expect(status.checked, isFalse);
      expect(status.missing, isEmpty);
    });
  });
  test('a failed upload preserves the response and a manual retry uses the original timestamp', () async {
    var fail = true;
    var calls = 0;
    final uploader = OutcomeUploader(
      database: database,
      userId: () => 'owner-a',
      platformUser: () async => 'owner-a',
      writer:
          ({
            required date,
            required prayer,
            required bucket,
            required confirmedAt,
          }) async {
            calls++;
            expect(prayer, PrayerName.fajr);
            expect(bucket, ResponseBucket.greenYellow);
            expect(confirmedAt, confirmed);
            if (fail) throw StateError('offline');
          },
    );
    final original = (await database.getPrayerInstances('2026-10-19')).single;
    await uploader.upload([id]);
    expect(await uploader.failedCount(), 1);
    expect((await database.getPrayerInstances('2026-10-19')).single, original);
    fail = false;
    await uploader.retry();
    expect(calls, 2);
    expect(await uploader.failedCount(), 0);
    final saved = (await database.getPrayerInstances('2026-10-19')).single;
    expect(saved['confirmed_at'], original['confirmed_at']);
    expect(saved['fire_count'], 2);
    expect(saved['next_alarm_at'], isNull);
    expect(saved['follow_up_at'], isNull);
  });
  test('duplicate IDs do not duplicate writes', () async {
    var calls = 0;
    final uploader = OutcomeUploader(
      database: database,
      userId: () => 'owner-a',
      platformUser: () async => 'owner-a',
      writer:
          ({
            required date,
            required prayer,
            required bucket,
            required confirmedAt,
          }) async {
            calls++;
          },
    );
    await uploader.upload([id, id]);
    await uploader.upload([id]);
    expect(calls, 1);
  });

  test(
    'offline response survives account switches until its owner retries',
    () async {
      var account = 'owner-a';
      var online = false;
      final writes = <DateTime?>[];
      final uploader = OutcomeUploader(
        database: database,
        userId: () => account,
        platformUser: () async => account,
        writer:
            ({
              required date,
              required prayer,
              required bucket,
              required confirmedAt,
            }) async {
              if (!online) throw StateError('offline');
              writes.add(confirmedAt);
            },
      );
      await uploader.upload([id]);
      final original = (await database.getPrayerInstances('2026-10-19')).single;
      expect(await uploader.failedCount(), 1);
      account = 'owner-b';
      online = true;
      await uploader.retry();
      expect(await uploader.failedCount(), 0);
      expect(writes, isEmpty);
      expect(
        (await database.getPrayerInstances('2026-10-19')).single,
        original,
      );
      account = 'owner-a';
      await uploader.retry();
      await uploader.retry();
      expect(writes, [confirmed]);
      final saved = (await database.getPrayerInstances('2026-10-19')).single;
      expect(saved['history_upload_failed'], 0);
      expect(saved['confirmed_at'], original['confirmed_at']);
      expect(saved['fire_count'], original['fire_count']);
      expect(saved['next_alarm_at'], isNull);
    },
  );
  test(
    'a stale background session is rejected after foreground logout',
    () async {
      var calls = 0;
      final uploader = OutcomeUploader(
        database: database,
        userId: () => 'owner-a',
        platformUser: () async => null,
        writer:
            ({
              required date,
              required prayer,
              required bucket,
              required confirmedAt,
            }) async {
              calls++;
            },
      );
      await uploader.upload([id]);
      expect(calls, 0);
    },
  );
}
