import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/alarm_off_answers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  const day = '2026-10-18';
  late DatabaseHelper database;

  setUp(() async {
    database = DatabaseHelper(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await database.upsertPrayerSchedule(
      date: day,
      prayer: PrayerName.asr,
      calculatedTime: DateTime.utc(2026, 10, 18, 11),
    );
    await database.createPrayerInstances(day);
    await (await database.database).update('prayer_instances', {
      'status': 'missed',
      'response_bucket': 'alarm_off',
    });
  });
  tearDown(() => database.close());

  Future<Map<String, Object?>> row() async =>
      (await database.getPrayerInstances(day)).single;

  test('the answer is saved online before this phone records it', () async {
    final uploads = <(ResponseBucket, DateTime?)>[];
    final answers = AlarmOffAnswers(
      database: database,
      writer:
          ({
            required DateTime date,
            required PrayerName prayer,
            required ResponseBucket bucket,
            required DateTime? confirmedAt,
          }) async {
            expect((await row())['response_bucket'], 'alarm_off');
            uploads.add((bucket, confirmedAt));
          },
    );
    await answers.answer(DateTime(2026, 10, 18), PrayerName.asr, prayed: true);
    expect(uploads, [(ResponseBucket.selfReported, null)]);
    expect(await row(), containsPair('response_bucket', 'self_reported'));
  });

  test('a failed upload leaves the prayer unanswered', () async {
    final answers = AlarmOffAnswers(
      database: database,
      writer: ({
        required DateTime date,
        required PrayerName prayer,
        required ResponseBucket bucket,
        required DateTime? confirmedAt,
      }) async => throw StateError('offline'),
    );
    await expectLater(
      answers.answer(DateTime(2026, 10, 18), PrayerName.asr, prayed: false),
      throwsStateError,
    );
    expect(await row(), containsPair('response_bucket', 'alarm_off'));
  });
}
