import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../config/supabase_config.dart';
import '../data/database_helper.dart';
import 'app_clock.dart';
import 'backend_services.dart';
import 'prayer_alarm_service.dart';
import 'prayer_schedule_service.dart';

Future<void> runAlarmBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  const background = MethodChannel('prayer_app/alarm_background');
  background.setMethodCallHandler((call) async {
    if (call.method != 'run') return;
    try {
      final data = Map<Object?, Object?>.from(call.arguments as Map);
      final ids = (data['ids'] as List).cast<int>().toSet();
      await PrayerAlarmService.instance.flush();
      if (data['renew'] == true) {
        final settings = await DatabaseHelper.instance.getCalculationSettings();
        if (settings != null) {
          await PrayerScheduleService(database: DatabaseHelper.instance)
              .buildSchedules(AppClock.instance.now(), settings, daysAhead: 7);
        }
      }
      ids.addAll(
        await PrayerAlarmService.channel.invokeListMethod<int>('reconcile') ??
            [],
      );
      if (ids.isNotEmpty) {
        await BackendServices.initialize(SupabaseConfig.fromEnvironment);
        await OutcomeUploader.instance.upload(ids.toList());
      }
    } finally {
      await background.invokeMethod<void>('completed');
    }
  });
  await background.invokeMethod<void>('ready');
}
