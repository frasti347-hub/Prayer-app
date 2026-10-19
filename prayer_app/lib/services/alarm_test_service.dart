import 'package:flutter/foundation.dart';

import '../data/database_helper.dart';
import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import 'prayer_alarm_service.dart';
import 'prayer_history_service.dart';

/// A local debug convenience gate, never an administrator account or cloud role.
class AlarmTestService implements PrayerHistoryService {
  AlarmTestService({DatabaseHelper? database})
    : database = database ?? DatabaseHelper.instance;
  static const password = String.fromEnvironment(
    'PRAYER_TEST_PASSWORD',
    defaultValue: 'prayer-test-2026',
  );
  final DatabaseHelper database;
  bool _unlocked = false;
  Future<bool> unlock(String entered) async {
    if (!kDebugMode || entered != password) return false;
    await PrayerAlarmService.channel.invokeMethod<void>('unlockTests');
    _unlocked = true;
    return true;
  }

  Future<void> lock() async {
    _unlocked = false;
    if (PrayerAlarmService.supported) {
      await PrayerAlarmService.channel.invokeMethod<void>('lockTests');
    }
  }

  void _check() {
    if (!kDebugMode || !_unlocked) throw StateError('Unlock test tools first.');
  }

  Future<void> trigger(PrayerName prayer, DateTime date) async {
    _check();
    await PrayerAlarmService.channel.invokeMethod<void>('scheduleTest', {
      'prayer': prayer.storedValue,
      'date': historyDateKey(date),
      'seconds': 10,
    });
  }

  Future<void> cancel() async {
    _check();
    await PrayerAlarmService.channel.invokeMethod<void>('cancelTest');
  }

  Future<void> record(
    DateTime date,
    PrayerName prayer,
    ResponseBucket? bucket,
  ) async {
    _check();
    await PrayerAlarmService.channel.invokeMethod<void>('recordTest', {
      'date': historyDateKey(date),
      'prayer': prayer.storedValue,
      'bucket': bucket?.storedValue,
    });
  }

  Future<void> clear() async {
    _check();
    await PrayerAlarmService.channel.invokeMethod<void>('clearTests');
  }

  @override
  Future<PrayerHistoryPage> loadPage(DateTime from, DateTime through) async {
    _check();
    final db = await database.database;
    final rows = await db.query(
      'prayer_test_records',
      where: 'date>=? AND date<=?',
      whereArgs: [historyDateKey(from), historyDateKey(through)],
      orderBy: 'date',
    );
    final older = await db.query(
      'prayer_test_records',
      columns: ['date'],
      where: 'date<?',
      whereArgs: [historyDateKey(from)],
      limit: 1,
    );
    return PrayerHistoryPage(
      records: rows
          .map(
            (row) => PrayerHistoryRecord(
              date: DateTime.parse(row['date'] as String),
              prayer: PrayerName.values.firstWhere(
                (p) => p.storedValue == row['prayer_name'],
              ),
              bucket: ResponseBucket.values.firstWhere(
                (b) => b.storedValue == row['response_bucket'],
              ),
            ),
          )
          .toList(),
      hasMore: older.isNotEmpty,
    );
  }

  @override
  Future<Map<PrayerName, int>> missedCounts() async {
    _check();
    final rows = await (await database.database).rawQuery(
      "SELECT prayer_name, COUNT(*) AS count FROM prayer_test_records WHERE response_bucket='red' GROUP BY prayer_name",
    );
    return {
      for (final p in PrayerName.values)
        p:
            rows
                .where((r) => r['prayer_name'] == p.storedValue)
                .map((r) => r['count'] as int)
                .firstOrNull ??
            0,
    };
  }
}
