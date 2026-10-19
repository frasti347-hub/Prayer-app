import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'reads current per-prayer offsets without requiring a pending alarm',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(PrayerAlarmService.channel, (
        call,
      ) async {
        expect(call.method, 'prayerAlarmPreferences');
        return [
          {'prayer': 'Fajr', 'offset': 4, 'enabled': true},
          {'prayer': 'Dhuhr', 'offset': -15, 'enabled': false},
        ];
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          PrayerAlarmService.channel,
          null,
        ),
      );
      final preferences = await PrayerAlarmService.instance.preferences();
      expect(preferences.map((value) => value.prayer), [
        PrayerName.fajr,
        PrayerName.dhuhr,
      ]);
      expect(preferences.map((value) => value.offset), [4, -15]);
      expect(preferences.last.enabled, isFalse);
    },
  );
}
