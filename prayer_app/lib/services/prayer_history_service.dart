import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/prayer_history.dart';
import '../data/prayer_values.dart';

abstract interface class PrayerHistoryService {
  Future<PrayerHistoryPage> loadPage(DateTime from, DateTime through);
  Future<Map<PrayerName, int>> missedCounts();
}

class SupabasePrayerHistoryService implements PrayerHistoryService {
  SupabasePrayerHistoryService(this.client);
  final SupabaseClient client;
  static const table = 'prayer_records';
  static const _batchSize = 500;

  String _requireUser() {
    final id = client.auth.currentUser?.id;
    if (id == null) throw StateError('Sign in to access prayer history.');
    return id;
  }

  void _checkSession(String user) {
    if (client.auth.currentUser?.id != user) {
      throw StateError('The session changed.');
    }
  }

  @override
  Future<PrayerHistoryPage> loadPage(DateTime from, DateTime through) async {
    if (DateTime(
      from.year,
      from.month,
      from.day,
    ).isAfter(DateTime(through.year, through.month, through.day))) {
      throw ArgumentError('The history range must run from oldest to newest.');
    }
    final user = _requireUser();
    final first = historyDateKey(from);
    final last = historyDateKey(through);
    final records = <PrayerHistoryRecord>[];
    for (var offset = 0; ; offset += _batchSize) {
      final rows = await client
          .from(table)
          .select('date,prayer_name,response_bucket')
          .eq('user_id', user)
          .gte('date', first)
          .lte('date', last)
          .order('date')
          .order('prayer_name')
          .range(offset, offset + _batchSize - 1);
      _checkSession(user);
      records.addAll(rows.map(_record));
      if (rows.length < _batchSize) break;
    }
    final older = await client
        .from(table)
        .select('id')
        .eq('user_id', user)
        .lt('date', first)
        .limit(1);
    _checkSession(user);
    return PrayerHistoryPage(records: records, hasMore: older.isNotEmpty);
  }

  @override
  Future<Map<PrayerName, int>> missedCounts() async {
    final user = _requireUser();
    final counts = await Future.wait([
      for (final prayer in PrayerName.values)
        client
            .from(table)
            .count(CountOption.exact)
            .eq('user_id', user)
            .eq('prayer_name', prayer.storedValue)
            .eq('response_bucket', ResponseBucket.red.storedValue),
    ]);
    _checkSession(user);
    return {
      for (final prayer in PrayerName.values) prayer: counts[prayer.index],
    };
  }

  /// Called by outcome handlers after they persist the local result.
  /// No worker or automatic retry is performed.
  ///
  /// [userAnswer] marks the user's own answer in History, which replaces a
  /// saved record whatever its bucket.
  Future<void> upsertOutcome({
    required DateTime date,
    required PrayerName prayer,
    required ResponseBucket bucket,
    required DateTime? confirmedAt,
    bool userAnswer = false,
  }) async {
    if (bucket.hasConfirmationTime != (confirmedAt != null)) {
      throw ArgumentError(
        'Only an answered alarm has a confirmation timestamp.',
      );
    }
    if (date.year < 1 ||
        date.year > 9999 ||
        (confirmedAt != null &&
            (confirmedAt.year < 1 || confirmedAt.year > 9999))) {
      throw ArgumentError('Prayer dates must be between years 1 and 9999.');
    }
    final user = _requireUser();
    await client
        .from(table)
        .upsert(
          {
            'user_id': user,
            'date': historyDateKey(date),
            'prayer_name': prayer.storedValue,
            'response_bucket': bucket.storedValue,
            'confirmed_at': confirmedAt?.toUtc().toIso8601String(),
          },
          onConflict: 'user_id,date,prayer_name',
          // A phone marks a prayer missed or unanswered when its window passes
          // without an answer on that phone, including after a reinstall. That
          // never replaces a record, such as the prayer saved as prayed before the
          // reinstall or the user's own answer saved from History.
          ignoreDuplicates:
              !userAnswer &&
              (bucket == ResponseBucket.red ||
                  bucket == ResponseBucket.alarmOff),
        );
    _checkSession(user);
  }

  static PrayerHistoryRecord _record(Map<String, dynamic> row) {
    final text = row['date'] as String;
    final date = DateTime.parse(text);
    if (historyDateKey(date) != text) {
      throw const FormatException('Invalid history date.');
    }
    return PrayerHistoryRecord(
      date: date,
      prayer: PrayerName.fromStored(row['prayer_name']),
      bucket: ResponseBucket.fromStored(row['response_bucket']),
    );
  }
}
