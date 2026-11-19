import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/prayer_history_service.dart';
import 'package:prayer_app/services/saved_outcomes.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _History implements PrayerHistoryService {
  _History(this.records);
  final List<PrayerHistoryRecord> records;
  final ranges = <(DateTime, DateTime)>[];
  bool fail = false;

  @override
  Future<PrayerHistoryPage> loadPage(DateTime from, DateTime through) async {
    ranges.add((from, through));
    if (fail) throw StateError('offline');
    return PrayerHistoryPage(records: records, hasMore: false);
  }

  @override
  Future<Map<PrayerName, int>> missedCounts() async => {};
}

void main() {
  sqfliteFfiInit();
  const day = '2026-11-19';
  final now = DateTime(2026, 11, 19, 16);
  late DatabaseHelper database;
  late _History history;
  String? user = 'owner-a';
  var flushes = 0;

  SavedOutcomes restorer() => SavedOutcomes(
    database: database,
    history: () => history,
    userId: () => user,
    flush: () async => flushes++,
  );

  setUp(() async {
    user = 'owner-a';
    flushes = 0;
    database = DatabaseHelper(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    await database.upsertPrayerSchedule(
      date: day,
      prayer: PrayerName.dhuhr,
      calculatedTime: DateTime.utc(2026, 11, 19, 7, 30),
    );
    await database.createPrayerInstances(day);
    history = _History([
      PrayerHistoryRecord(
        date: DateTime(2026, 11, 19),
        prayer: PrayerName.dhuhr,
        bucket: ResponseBucket.selfReported,
      ),
    ]);
  });
  tearDown(() => database.close());

  test(
    'a reinstalled phone shows the prayer the account already saved',
    () async {
      await restorer().restore(now);
      final row = (await database.getPrayerInstances(day)).single;
      expect(row, containsPair('status', 'confirmed'));
      expect(row, containsPair('response_bucket', 'self_reported'));
      // The alarm engine's copy is saved before the rows change under it.
      expect(flushes, 1);
      // Every day the alarm engine still decides, plus tomorrow.
      expect(history.ranges.single, (
        DateTime(2026, 11, 17),
        DateTime(2026, 11, 20),
      ));
    },
  );

  test('signed out reads nothing', () async {
    user = null;
    await restorer().restore(now);
    expect(history.ranges, isEmpty);
    expect(
      (await database.getPrayerInstances(day)).single,
      containsPair('status', 'pending'),
    );
  });

  test('an offline read leaves the rows as they were', () async {
    history.fail = true;
    await restorer().restore(now);
    expect(
      (await database.getPrayerInstances(day)).single,
      containsPair('status', 'pending'),
    );
  });

  test('a session change during the read writes nothing', () async {
    final pending = SavedOutcomes(
      database: database,
      history: () => history,
      userId: () {
        // The first call names the reader, every later one sees owner-b.
        final current = user;
        user = 'owner-b';
        return current;
      },
      flush: () async {},
    );
    await pending.restore(now);
    expect(
      (await database.getPrayerInstances(day)).single,
      containsPair('status', 'pending'),
    );
  });
}
