import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/database_helper.dart';
import '../data/prayer_values.dart';
import '../data/prayer_alarm.dart';
import 'app_clock.dart';
import 'backend_services.dart';
import 'prayer_history_service.dart';
import 'saved_outcomes.dart';

/// Access without which a prayer alarm cannot ring at all.
enum AlarmAccess { notifications, exactAlarms }

class AlarmDeliveryStatus {
  const AlarmDeliveryStatus({
    this.checked = false,
    this.exact = false,
    this.notifications = false,
    this.fullScreen = false,
    this.overlay = false,
    this.scheduled = 0,
    this.error,
  });
  factory AlarmDeliveryStatus.fromMap(Map<Object?, Object?> map) =>
      AlarmDeliveryStatus(
        checked: map['exact'] is bool && map['notifications'] is bool,
        exact: map['exact'] == true,
        notifications: map['notifications'] == true,
        fullScreen: map['fullScreen'] == true,
        overlay: map['overlay'] == true,
        scheduled: (map['scheduled'] as num?)?.toInt() ?? 0,
        error: map['error'] as String?,
      );
  final bool exact, notifications, fullScreen, overlay;
  final int scheduled;
  final String? error;

  /// Whether Android answered for both alarm-critical accesses.
  final bool checked;
  bool get ready => exact && notifications && error == null;

  /// Alarm-critical access Android reported as off. Empty when unchecked.
  Set<AlarmAccess> get missing => {
    if (checked && !notifications) AlarmAccess.notifications,
    if (checked && !exact) AlarmAccess.exactAlarms,
  };
}

/// The platform layer owns delivery and responses, including when Dart is closed.
class PrayerAlarmService {
  static final instance = PrayerAlarmService();
  static const channel = MethodChannel('prayer_app/alarms');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> flush() async {
    if (supported) await channel.invokeMethod<void>('flush');
  }

  /// Prayer alarms ring only while signed in, so signing in or out
  /// schedules or cancels them.
  Future<void> syncUser() async {
    if (!supported) return;
    // Signing in hands this phone's rows to the account and expires passed
    // prayers, so the account's saved outcomes must be on the rows first.
    await SavedOutcomes.instance.restore(AppClock.instance.now());
    final ids =
        await channel.invokeListMethod<int>('syncUser', {
          'user': BackendServices.auth?.userId,
        }) ??
        [];
    await OutcomeUploader.instance.upload(ids);
  }

  /// Redraws the home screen widgets after Dart alone changed a saved outcome.
  Future<void> refreshWidgets() async {
    if (!supported) return;
    try {
      await channel.invokeMethod<void>('refreshWidgets');
    } catch (_) {
      // The outcome is saved. The widgets catch up at their next update.
    }
  }

  Future<List<int>> reconcile() async {
    if (!supported) return [];
    final ids = await channel.invokeListMethod<int>('reconcile') ?? [];
    await OutcomeUploader.instance.upload(ids);
    return ids;
  }

  Future<AlarmDeliveryStatus> status() async => supported
      ? AlarmDeliveryStatus.fromMap(
          await channel.invokeMapMethod<Object?, Object?>('status') ?? {},
        )
      : const AlarmDeliveryStatus();
  Future<void> requestNotifications() async {
    if (supported) await channel.invokeMethod<void>('requestNotifications');
  }

  Future<List<PrayerAlarmConfig>> preferences() async {
    if (!supported) {
      return [
        for (final prayer in PrayerName.values)
          PrayerAlarmConfig(prayer: prayer),
      ];
    }
    final rows =
        await channel.invokeListMethod<Object?>('prayerAlarmPreferences') ?? [];
    return [
      for (final row in rows)
        PrayerAlarmConfig.fromMap(Map<Object?, Object?>.from(row as Map)),
    ];
  }

  Future<AlarmOverview> overview() async => supported
      ? AlarmOverview.fromMap(
          await channel.invokeMapMethod<Object?, Object?>('overview') ?? {},
        )
      : AlarmOverview(
          preferences: [
            for (final p in PrayerName.values) PrayerAlarmConfig(prayer: p),
          ],
          upcoming: const [],
        );

  Future<void> savePrayerAlarm(PrayerAlarmConfig value) async {
    if (value.offset.abs() > maxAlarmOffsetMinutes) {
      throw ArgumentError(
        'Choose an alarm time within 2 hours of prayer time.',
      );
    }
    if (supported) {
      final ids =
          await channel.invokeListMethod<int>(
            'savePrayerAlarm',
            value.toMap(),
          ) ??
          [];
      await OutcomeUploader.instance.upload(ids);
    }
  }

  /// Logs a queued prayer as prayed before its alarm rings, with the result
  /// "I'm praying" would save, and cancels that alarm.
  Future<void> prayNow(int id) async {
    if (!supported) return;
    final ids =
        await channel.invokeListMethod<int>('prayNow', {'id': id}) ?? [];
    await OutcomeUploader.instance.upload(ids);
  }

  Future<List<AlarmRingtone>> ringtones() async {
    if (!supported) return [const AlarmRingtone('', 'Default alarm sound')];
    final rows = await channel.invokeListMethod<Object?>('ringtones') ?? [];
    return rows.map((r) {
      final map = r as Map;
      return AlarmRingtone(map['uri'] as String, map['name'] as String);
    }).toList();
  }

  Future<void> previewRingtone(String uri) async {
    if (supported) {
      await channel.invokeMethod<void>('previewRingtone', {'uri': uri});
    }
  }

  Future<void> stopRingtonePreview() async {
    if (supported) await channel.invokeMethod<void>('stopRingtonePreview');
  }
}

typedef OutcomeWriter = Future<void> Function({
  required DateTime date,
  required PrayerName prayer,
  required ResponseBucket bucket,
  required DateTime? confirmedAt,
});

/// No automatic retries. Only newly finalized IDs or an explicit Retry enter here.
class OutcomeUploader {
  OutcomeUploader({
    DatabaseHelper? database,
    this.writer,
    this.userId,
    this.platformUser,
  }) : database = database ?? DatabaseHelper.instance;
  static final instance = OutcomeUploader();
  final DatabaseHelper database;
  final OutcomeWriter? writer;
  final String? Function()? userId;
  final Future<String?> Function()? platformUser;

  String? get _user =>
      userId != null ? userId!() : BackendServices.auth?.userId;
  Future<int> failedCount() async {
    final user = _user;
    if (user == null) return 0;
    final rows = await (await database.database).rawQuery(
      'SELECT COUNT(*) AS count FROM prayer_instances WHERE history_upload_failed=1 AND history_user_id=?',
      [user],
    );
    return (rows.single['count'] as num).toInt();
  }

  Future<void> retry() async {
    final user = _user;
    if (user == null) return;
    final rows = await (await database.database).query(
      'prayer_instances',
      columns: ['id'],
      where: 'history_upload_failed=1 AND history_user_id=?',
      whereArgs: [user],
    );
    await upload(rows.map((row) => row['id'] as int).toList());
  }

  Future<void> upload(List<int> ids) async {
    final user = _user;
    final history = BackendServices.history;
    final write =
        writer ??
        (history is SupabasePrayerHistoryService
            ? history.upsertOutcome
            : null);
    if (user == null || write == null || ids.isEmpty) return;
    final db = await database.database;
    for (final id in ids.toSet()) {
      try {
        // Background engines can hold an old session after a foreground logout.
        final owner = platformUser != null
            ? await platformUser!()
            : PrayerAlarmService.supported
            ? await PrayerAlarmService.channel.invokeMethod<String>(
                'currentUser',
              )
            : user;
        if (_user != user || owner != user) return;
        final rows = await db.query(
          'prayer_instances',
          where: 'id=? AND history_user_id=? AND history_upload_failed=1',
          whereArgs: [id, user],
        );
        if (rows.isEmpty) continue;
        final row = rows.single;
        if (row['status'] != 'confirmed' && row['status'] != 'missed') continue;
        final bucket = ResponseBucket.fromStored(row['response_bucket']);
        final confirmed = row['confirmed_at'] as int?;
        await write(
          date: DateTime.parse(row['date'] as String),
          prayer: PrayerName.fromStored(row['prayer_name']),
          bucket: bucket,
          confirmedAt: confirmed == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(confirmed, isUtc: true),
        );
        if (_user != user) return;
        await db.update(
          'prayer_instances',
          {'history_upload_failed': 0},
          where: 'id=? AND history_user_id=? AND response_bucket=? AND confirmed_at IS ?',
          whereArgs: [id, user, bucket.storedValue, confirmed],
        );
      } catch (_) {
        // The marker was committed with the outcome, before this request.
      }
    }
  }
}
