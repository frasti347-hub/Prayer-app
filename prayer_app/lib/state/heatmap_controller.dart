import 'package:flutter/foundation.dart';

import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import '../services/app_clock.dart';

/// The future Supabase service supplies the loaders. No local/cloud merge or
/// invented history is used while that service is not connected.
class HeatmapController extends ChangeNotifier {
  HeatmapController({
    this.loadPage,
    this.loadMissedCounts,
    this.pageSize = 30,
    DateTime Function()? clock,
  }) : assert(pageSize > 0),
       _clock = clock ?? AppClock.instance.now {
    _days = _window(_clock());
  }

  final PrayerHistoryLoader? loadPage;
  final MissedPrayerCountsLoader? loadMissedCounts;
  final int pageSize;
  final DateTime Function() _clock;
  late List<DateTime> _days;
  final Map<String, PrayerHistoryRecord> _records = {};
  Map<PrayerName, int>? _allMissedCounts;
  bool _loading = false;
  bool get isLoading => _loading;
  bool get hasRecords => _records.isNotEmpty;
  bool _disposed = false;
  bool hasMore = false;
  Object? loadError;

  List<DateTime> get days => List.unmodifiable(_days);

  ResponseBucket? bucketFor(DateTime date, PrayerName prayer) =>
      _records[_key(date, prayer)]?.bucket;

  Map<PrayerName, int> get missedCounts {
    final counts = {for (final prayer in PrayerName.values) prayer: 0};
    if (_allMissedCounts != null) {
      for (final prayer in PrayerName.values) {
        counts[prayer] = _allMissedCounts![prayer] ?? 0;
      }
    } else {
      return loadedMissedCounts;
    }
    return Map.unmodifiable(counts);
  }

  /// Counts only the days currently loaded in the history grid.
  Map<PrayerName, int> get loadedMissedCounts {
    final counts = {for (final prayer in PrayerName.values) prayer: 0};
    for (final record in _records.values) {
      if (record.bucket == ResponseBucket.red) {
        counts[record.prayer] = counts[record.prayer]! + 1;
      }
    }
    return Map.unmodifiable(counts);
  }

  Future<void> refresh() async {
    if (_loading || _disposed) return;
    _loading = true;
    notifyListeners();
    try {
      final days = _window(_clock());
      final loader = loadPage;
      PrayerHistoryPage? page;
      Map<PrayerName, int>? totals;
      if (loader != null) {
        final results = await Future.wait<Object?>([
          loader(days.last, days.first),
          if (loadMissedCounts != null) loadMissedCounts!(),
        ]);
        page = results.first as PrayerHistoryPage;
        if (results.length > 1) {
          totals = results[1] as Map<PrayerName, int>;
          if (totals.values.any((count) => count < 0)) {
            throw StateError('Missed prayer counts cannot be negative.');
          }
        }
      }
      if (_disposed) return;
      _days = days;
      _records.clear();
      _addRecords(page?.records ?? [], days.last, days.first);
      _allMissedCounts = totals;
      hasMore = page?.hasMore ?? false;
      loadError = null;
    } catch (error) {
      if (!_disposed) loadError = error;
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> loadOlder() async {
    final loader = loadPage;
    if (_loading || _disposed || !hasMore || loader == null) return;
    _loading = true;
    try {
      final oldest = _days.last;
      final days = _window(DateTime(oldest.year, oldest.month, oldest.day - 1));
      final page = await loader(days.last, days.first);
      if (_disposed) return;
      _addRecords(page.records, days.last, days.first);
      _days.addAll(days);
      hasMore = page.hasMore;
      loadError = null;
    } catch (error) {
      if (!_disposed) loadError = error;
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  List<DateTime> _window(DateTime through) => [
    for (var i = 0; i < pageSize; i++)
      DateTime(through.year, through.month, through.day - i),
  ];

  void _addRecords(
    List<PrayerHistoryRecord> records,
    DateTime from,
    DateTime through,
  ) {
    for (final record in records) {
      final date = DateTime(
        record.date.year,
        record.date.month,
        record.date.day,
      );
      if (!date.isBefore(from) && !date.isAfter(through)) {
        _records[_key(date, record.prayer)] = record;
      }
    }
  }

  static String _key(DateTime date, PrayerName prayer) =>
      '${historyDateKey(date)}/${prayer.name}';

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
