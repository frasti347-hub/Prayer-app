import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/services/backend_services.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';

import '../support/fake_auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  setUp(() {
    calls.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, (call) async {
          calls.add(call);
          return <int>[];
        });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    BackendServices.auth = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, null);
  });

  test('syncUser hands the signed-in account to the native alarms', () async {
    // Native alarms and the social blocker run only while this user is set.
    final auth = FakeAuthService()..userId = 'account-a';
    BackendServices.auth = auth;
    await PrayerAlarmService.instance.syncUser();
    auth.userId = null;
    await PrayerAlarmService.instance.syncUser();
    expect(calls.map((call) => call.method), ['syncUser', 'syncUser']);
    expect(calls.map((call) => call.arguments), [
      {'user': 'account-a'},
      {'user': null},
    ]);
  });

  test('prayNow asks the native alarms to log that prayer', () async {
    await PrayerAlarmService.instance.prayNow(42);
    expect(calls.single.method, 'prayNow');
    expect(calls.single.arguments, {'id': 42});
  });

  test('nothing reaches the channel off Android', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    BackendServices.auth = FakeAuthService()..userId = 'account-a';
    await PrayerAlarmService.instance.syncUser();
    await PrayerAlarmService.instance.prayNow(42);
    expect(calls, isEmpty);
  });
}
