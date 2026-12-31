import '../data/database_helper.dart';
import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import 'backend_services.dart';
import 'prayer_alarm_service.dart';
import 'prayer_history_service.dart';

/// Saves the user's answer for a prayer that passed with its alarm off.
///
/// The answer goes online first. Only then is this phone's row updated, so a
/// failed request leaves the prayer unanswered rather than half saved.
class AlarmOffAnswers {
  AlarmOffAnswers({DatabaseHelper? database, this.writer})
    : database = database ?? DatabaseHelper.instance;

  static final instance = AlarmOffAnswers();
  final DatabaseHelper database;
  final OutcomeWriter? writer;

  Future<void> answer(
    DateTime date,
    PrayerName prayer, {
    required bool prayed,
  }) async {
    final history = BackendServices.history;
    final write =
        writer ??
        (history is SupabasePrayerHistoryService
            ? ({
                required DateTime date,
                required PrayerName prayer,
                required ResponseBucket bucket,
                required DateTime? confirmedAt,
              }) => history.upsertOutcome(
                date: date,
                prayer: prayer,
                bucket: bucket,
                confirmedAt: confirmedAt,
                userAnswer: true,
              )
            : null);
    if (write == null) throw StateError('Sign in to answer this prayer.');
    await write(
      date: date,
      prayer: prayer,
      bucket: prayed ? ResponseBucket.selfReported : ResponseBucket.red,
      confirmedAt: null,
    );
    await database.answerAlarmOff(historyDateKey(date), prayer, prayed: prayed);
    await PrayerAlarmService.instance.refreshWidgets();
  }
}
