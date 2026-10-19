import 'package:flutter/foundation.dart';

import 'prayer_alarm_service.dart';

/// The temporary sixth alarm uses the native test slot, never prayer records.
class DebugAlarmService {
  static bool get available => kDebugMode && PrayerAlarmService.supported;

  Future<Map<Object?, Object?>> status() async {
    if (!available) return {};
    return await PrayerAlarmService.channel.invokeMapMethod<Object?, Object?>(
          'debugAlarmStatus',
        ) ??
        {};
  }

  Future<void> schedule(DateTime at) async {
    if (!available) {
      throw StateError('Test alarms require an Android debug build.');
    }
    await PrayerAlarmService.channel.invokeMethod<void>('scheduleDebugAlarm', {
      'at': at.millisecondsSinceEpoch,
    });
  }

  Future<void> ringNow() async {
    if (!available) {
      throw StateError('Test alarms require an Android debug build.');
    }
    await PrayerAlarmService.channel.invokeMethod<void>('ringDebugAlarm');
  }

  Future<void> cancel() async {
    if (!available) {
      throw StateError('Test alarms require an Android debug build.');
    }
    await PrayerAlarmService.channel.invokeMethod<void>('cancelDebugAlarm');
  }
}
