import '../data/database_helper.dart';
import 'backend_services.dart';
import 'prayer_alarm_service.dart';
import 'prayer_history_service.dart';

/// Brings the signed-in account's saved outcomes onto this phone before the
/// alarm engine looks at its rows.
///
/// A reinstalled phone otherwise shows an already prayed prayer as unanswered,
/// and the alarm engine marks it missed once its window passes.
class SavedOutcomes {
  SavedOutcomes({
    DatabaseHelper? database,
    PrayerHistoryService? Function()? history,
    String? Function()? userId,
    Future<void> Function()? flush,
  }) : database = database ?? DatabaseHelper.instance,
       _history = history ?? (() => BackendServices.history),
       _user = userId ?? (() => BackendServices.auth?.userId),
       _flush = flush ?? PrayerAlarmService.instance.flush;

  static final instance = SavedOutcomes();
  final DatabaseHelper database;
  final PrayerHistoryService? Function() _history;
  final String? Function() _user;
  final Future<void> Function() _flush;

  /// Covers every day whose rows the alarm engine still decides, from two
  /// days back, through tomorrow. A failed read changes nothing, so the
  /// alarms still work offline.
  Future<void> restore(DateTime now) async {
    final user = _user();
    final history = _history();
    if (user == null || history == null) return;
    final today = DateTime(now.year, now.month, now.day);
    try {
      final page = await history.loadPage(
        DateTime(today.year, today.month, today.day - 2),
        DateTime(today.year, today.month, today.day + 1),
      );
      if (_user() != user) return;
      // Save the alarm engine's pending edits first, so they cannot later
      // overwrite the rows changed here.
      await _flush();
      await database.applySavedOutcomes(user, page.records);
    } catch (_) {
      // Offline or signed out mid-read: the next restore tries again.
    }
  }
}
