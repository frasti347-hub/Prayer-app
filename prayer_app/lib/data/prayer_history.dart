import 'prayer_values.dart';

/// An outcome from prayer_records; a missing record is never treated as missed.
class PrayerHistoryRecord {
  const PrayerHistoryRecord({
    required this.date,
    required this.prayer,
    required this.bucket,
  });

  final DateTime date;
  final PrayerName prayer;
  final ResponseBucket bucket;
}

class PrayerHistoryPage {
  const PrayerHistoryPage({required this.records, required this.hasMore});

  final List<PrayerHistoryRecord> records;
  final bool hasMore;
}

typedef PrayerHistoryLoader = Future<PrayerHistoryPage> Function(
  DateTime from,
  DateTime through,
);

typedef MissedPrayerCountsLoader = Future<Map<PrayerName, int>> Function();

String historyDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
