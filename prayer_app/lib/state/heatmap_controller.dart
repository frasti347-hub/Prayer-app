import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import '../services/app_clock.dart';
import '../services/history_page_cache.dart';

/// The future Supabase service supplies the loaders. No local/cloud merge or
/// invented history is used while that service is not connected.
class HeatmapController extends ChangeNotifier {
  HeatmapController({
    this.loadPage,
    this.loadMissedCounts,
    this.cache,
    this.accountCreatedAt,
    this.answerAlarmOff,
    this.pageSize = 30,
    DateTime Function()? clock,
  }) : assert(pageSize > 0),
       _clock = clock ?? AppClock.instance.now {
    _days = _window(_clock());
    _restore(_days);
    cache?.addListener(_sessionChanged);
  }

  final PrayerHistoryLoader? loadPage;
  final MissedPrayerCountsLoader? loadMissedCounts;
  final HistoryPageCache? cache;
  final DateTime? Function()? accountCreatedAt;

  /// Saves the user's answer for a prayer that passed with its alarm off.
  final Future<void> Function(DateTime date, PrayerName prayer, bool prayed)?
  answerAlarmOff;
  final int pageSize;
  final DateTime Function() _clock;
  late List<DateTime> _days;
  final Map<String, PrayerHistoryRecord> _records = {};
  Map<PrayerName, int>? _allMissedCounts;
  bool _loading = false;
  bool get isLoading => _loading;
  bool get hasRecords => _records.isNotEmpty;
  bool hasSnapshot = false;
  bool _disposed = false;
  int _sessionGeneration = 0;
  bool hasMore = false;
  Object? loadError;

  void _sessionChanged() {
    _sessionGeneration++;
    _loading = false;
    _records.clear();
    _days = _window(_clock());
    _allMissedCounts = null;
    hasMore = false;
    hasSnapshot = false;
    loadError = null;
    if (!_disposed) notifyListeners();
  }

  void _restore(List<DateTime> days) {
    if (days.isEmpty) return;
    final page = cache?.snapshot(days.last, days.first);
    if (page == null) return;
    _days = days;
    _records.clear();
    _addRecords(page.records, days.last, days.first);
    hasMore = _canLoadOlder(days, page.hasMore);
    hasSnapshot = true;
  }

  List<DateTime> get days => List.unmodifiable(_days);

  ResponseBucket? bucketFor(DateTime date, PrayerName prayer) =>
      _records[_key(date, prayer)]?.bucket;

  Map<PrayerName, int> get missedCounts {
    final all = _allMissedCounts;
    if (all == null) return loadedMissedCounts;
    return Map.unmodifiable({
      for (final prayer in PrayerName.values) prayer: all[prayer] ?? 0,
    });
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

  /// Loaded prayers that passed with their alarm off and still wait for the
  /// user's answer, oldest first. Empty when answers cannot be saved.
  List<(DateTime, PrayerName)> get unanswered {
    if (answerAlarmOff == null) return const [];
    final waiting = [
      for (final record in _records.values)
        if (record.bucket == ResponseBucket.alarmOff)
          (record.date, record.prayer),
    ];
    waiting.sort((a, b) {
      final byDay = a.$1.compareTo(b.$1);
      return byDay != 0 ? byDay : a.$2.index.compareTo(b.$2.index);
    });
    return waiting;
  }

  bool canAnswer(DateTime date, PrayerName prayer) =>
      answerAlarmOff != null &&
      bucketFor(date, prayer) == ResponseBucket.alarmOff;

  /// Shows the answer at once, then reloads so the saved history matches.
  Future<void> answer(DateTime date, PrayerName prayer, bool prayed) async {
    final save = answerAlarmOff;
    if (save == null || _disposed) return;
    final generation = _sessionGeneration;
    await save(date, prayer, prayed);
    if (_disposed || generation != _sessionGeneration) return;
    final key = _key(date, prayer);
    final record = _records[key];
    if (record != null) {
      _records[key] = PrayerHistoryRecord(
        date: record.date,
        prayer: prayer,
        bucket: prayed ? ResponseBucket.selfReported : ResponseBucket.red,
      );
      // Missed totals come from the server, so reload them with the grid.
      _allMissedCounts = null;
    }
    notifyListeners();
    unawaited(refresh());
  }

  Future<void> refresh() async {
    if (_loading || _disposed) return;
    final days = _window(_clock());
    if (days.isEmpty ||
        _days.isEmpty ||
        historyDateKey(days.first) != historyDateKey(_days.first)) {
      _days = days;
      if (days.isEmpty) {
        _records.clear();
      } else {
        final first = historyDateKey(days.last);
        final last = historyDateKey(days.first);
        _records.removeWhere((_, record) {
          final date = historyDateKey(record.date);
          return date.compareTo(first) < 0 || date.compareTo(last) > 0;
        });
      }
      hasSnapshot = false;
      hasMore = false;
      _allMissedCounts = null;
    }
    if (!hasSnapshot) _restore(days);
    final generation = _sessionGeneration;
    _loading = true;
    notifyListeners();
    try {
      final loader = cache?.refresh ?? loadPage;
      PrayerHistoryPage? page;
      Map<PrayerName, int>? totals;
      if (loader != null && days.isNotEmpty) {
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
      if (_disposed || generation != _sessionGeneration) return;
      _days = days;
      _records.clear();
      if (days.isNotEmpty) {
        _addRecords(page?.records ?? [], days.last, days.first);
      }
      _allMissedCounts = totals;
      hasMore = _canLoadOlder(days, page?.hasMore ?? false);
      hasSnapshot = true;
      loadError = null;
    } catch (error) {
      if (!_disposed && generation == _sessionGeneration) loadError = error;
    } finally {
      if (generation == _sessionGeneration) {
        _loading = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  Future<void> loadOlder() async {
    final loader = cache?.refresh ?? loadPage;
    if (_loading || _disposed || !hasMore || loader == null) return;
    final oldest = _days.last;
    final days = _window(DateTime(oldest.year, oldest.month, oldest.day - 1));
    if (days.isEmpty) {
      hasMore = false;
      notifyListeners();
      return;
    }
    final generation = _sessionGeneration;
    _loading = true;
    try {
      final page = await loader(days.last, days.first);
      if (_disposed || generation != _sessionGeneration) return;
      _addRecords(page.records, days.last, days.first);
      _days.addAll(days);
      hasMore = _canLoadOlder(days, page.hasMore);
      loadError = null;
    } catch (error) {
      if (!_disposed && generation == _sessionGeneration) loadError = error;
    } finally {
      if (generation == _sessionGeneration) {
        _loading = false;
        if (!_disposed) notifyListeners();
      }
    }
  }

  List<DateTime> _window(DateTime through) {
    final createdAt = accountCreatedAt?.call()?.toLocal();
    final firstDay = createdAt == null
        ? null
        : DateTime(createdAt.year, createdAt.month, createdAt.day);
    final days = <DateTime>[];
    for (var i = 0; i < pageSize; i++) {
      final day = DateTime(through.year, through.month, through.day - i);
      if (firstDay != null && day.isBefore(firstDay)) break;
      days.add(day);
    }
    return days;
  }

  bool _canLoadOlder(List<DateTime> days, bool hasMore) {
    if (!hasMore || days.isEmpty) return false;
    final oldest = days.last;
    return _window(DateTime(oldest.year, oldest.month, oldest.day - 1))
        .isNotEmpty;
  }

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
    cache?.removeListener(_sessionChanged);
    super.dispose();
  }
}
