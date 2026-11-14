import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/prayer_history.dart';
import '../data/prayer_values.dart';

class HistoryPageCache extends ChangeNotifier {
  HistoryPageCache({
    required this.loadPage,
    required this.userId,
    this.preferences,
  }) : _user = userId();

  final PrayerHistoryLoader loadPage;
  final String? Function() userId;
  final SharedPreferences? preferences;
  final Map<String, PrayerHistoryPage> _pages = {};
  final Map<String, Future<PrayerHistoryPage>> _requests = {};
  String? _user;
  int _generation = 0;

  void sessionChanged() {
    _user = userId();
    _generation++;
    _pages.clear();
    _requests.clear();
    notifyListeners();
  }

  /// Removes the history pages this phone saved for [user], after the account
  /// is deleted.
  Future<void> forget(String user) async {
    final store = preferences;
    if (store != null) {
      final prefix = _storageKey(user, '');
      for (final key in store.getKeys().where((k) => k.startsWith(prefix))) {
        await store.remove(key);
      }
    }
    sessionChanged();
  }

  void _checkUser() {
    if (_user != userId()) sessionChanged();
  }

  String _key(DateTime from, DateTime through) =>
      '${historyDateKey(from)}/${historyDateKey(through)}';

  String _storageKey(String user, String window) =>
      'prayer_history.v1.${Uri.encodeComponent(user)}.$window';

  PrayerHistoryPage? snapshot(DateTime from, DateTime through) {
    _checkUser();
    final window = _key(from, through);
    final exact = _readPage(window, from, through);
    if (exact != null) return exact;
    final user = _user;
    final prefix = user == null ? null : _storageKey(user, '');
    final windows = {
      ..._pages.keys,
      if (prefix != null)
        ...?preferences
            ?.getKeys()
            .where((key) => key.startsWith(prefix))
            .map((key) => key.substring(prefix.length)),
    }.toList()..sort((a, b) => b.split('/').last.compareTo(a.split('/').last));
    final fromKey = historyDateKey(from);
    final throughKey = historyDateKey(through);
    final covered = <String>{};
    final records = <PrayerHistoryRecord>[];
    var hasMore = false;
    for (final candidate in windows) {
      final bounds = candidate.split('/');
      if (bounds.length != 2) continue;
      final start = DateTime.tryParse(bounds.first);
      final end = DateTime.tryParse(bounds.last);
      if (start == null || end == null || start.isAfter(end)) continue;
      if (bounds.first.compareTo(throughKey) > 0 ||
          bounds.last.compareTo(fromKey) < 0) {
        continue;
      }
      final page = _readPage(candidate, start, end);
      if (page == null) continue;
      hasMore |=
          page.hasMore ||
          page.records.any(
            (record) => historyDateKey(record.date).compareTo(fromKey) < 0,
          );
      records.addAll(
        _page(page, from, through).records.where(
          (record) => !covered.contains(historyDateKey(record.date)),
        ),
      );
      final first = start.isAfter(from) ? start : from;
      final last = end.isBefore(through) ? end : through;
      for (var day = first; !day.isAfter(last);) {
        covered.add(historyDateKey(day));
        day = DateTime(day.year, day.month, day.day + 1);
      }
    }
    if (covered.isEmpty) return null;
    return PrayerHistoryPage(
      records: List.unmodifiable(records),
      hasMore: hasMore,
    );
  }

  PrayerHistoryPage? _readPage(String window, DateTime from, DateTime through) {
    final cached = _pages[window];
    if (cached != null) return cached;
    final user = _user;
    final text = user == null
        ? null
        : preferences?.getString(_storageKey(user, window));
    if (text == null) return null;
    try {
      final data = jsonDecode(text) as Map<String, dynamic>;
      final records = (data['records'] as List).map((value) {
        final row = value as List;
        return PrayerHistoryRecord(
          date: DateTime.parse(row[0] as String),
          prayer: PrayerName.values.byName(row[1] as String),
          bucket: ResponseBucket.values.byName(row[2] as String),
        );
      }).toList();
      return _pages[window] = _page(
        PrayerHistoryPage(records: records, hasMore: data['hasMore'] as bool),
        from,
        through,
      );
    } catch (_) {
      return null;
    }
  }

  Future<PrayerHistoryPage> refresh(DateTime from, DateTime through) {
    _checkUser();
    final key = _key(from, through);
    final generation = _generation;
    return _requests[key] ??= _refresh(from, through, key, generation)
        .whenComplete(() {
          if (_generation == generation) {
            _requests.remove(key);
          }
        });
  }

  Future<PrayerHistoryPage> _refresh(
    DateTime from,
    DateTime through,
    String key,
    int generation,
  ) async {
    final user = _user;
    final result = _page(await loadPage(from, through), from, through);
    _checkUser();
    if (generation != _generation || user != _user) {
      throw StateError('The session changed.');
    }
    _pages[key] = result;
    final store = preferences;
    if (store != null && user != null) {
      try {
        await store.setString(
          _storageKey(user, key),
          jsonEncode({
            'hasMore': result.hasMore,
            'records': [
              for (final record in result.records)
                [
                  historyDateKey(record.date),
                  record.prayer.name,
                  record.bucket.name,
                ],
            ],
          }),
        );
      } catch (_) {
        // A cache write must not discard a successful cloud read.
      }
    }
    _checkUser();
    if (generation != _generation) throw StateError('The session changed.');
    return result;
  }

  Future<void> warm(DateTime through, {int pageSize = 30}) async {
    final from = DateTime(
      through.year,
      through.month,
      through.day - pageSize + 1,
    );
    snapshot(from, through);
    try {
      await refresh(from, through);
    } catch (_) {
      // Offline startup keeps the last successful snapshot.
    }
  }

  static PrayerHistoryPage _page(
    PrayerHistoryPage page,
    DateTime from,
    DateTime through,
  ) {
    final first = historyDateKey(from);
    final last = historyDateKey(through);
    return PrayerHistoryPage(
      records: List.unmodifiable(
        page.records.where((record) {
          final date = historyDateKey(record.date);
          return date.compareTo(first) >= 0 && date.compareTo(last) <= 0;
        }),
      ),
      hasMore: page.hasMore,
    );
  }
}
