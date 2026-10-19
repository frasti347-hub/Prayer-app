import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:prayer_app/widgets/alarm_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, Object?> status;
  late Completer<void> permission;
  final opened = <String>[];
  const settings = MethodChannel('prayer_app/device_settings');
  setUp(() {
    status = {
      'notifications': false,
      'exact': false,
      'fullScreen': false,
      'scheduled': 5,
    };
    opened.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, (call) async {
          if (call.method == 'reconcile') return <int>[];
          if (call.method == 'status') return status;
          if (call.method == 'requestNotifications') {
            opened.add('notifications');
            await permission.future;
          }
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(settings, (call) async {
          if (call.method == 'openSetting') {
            opened.add((call.arguments as Map)['setting'] as String);
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(settings, null);
  });
  testWidgets(
    'permission result refreshes labels and each remaining permission opens the correct setting',
    (tester) async {
      permission = Completer<void>();
      var refreshed = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: Scaffold(
            body: AlarmSettings(
              onChanged: () async {
                refreshed++;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Allow notifications'), findsOneWidget);
      expect(find.text('Default snooze'), findsNothing);
      await tester.tap(find.text('Allow notifications'));
      await tester.pump();
      expect(opened, ['notifications']);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      status['notifications'] = true;
      permission.complete();
      await tester.pumpAndSettle();
      expect(find.text('Allow exact alarms'), findsOneWidget);
      expect(refreshed, greaterThanOrEqualTo(2));
      await tester.tap(find.text('Allow exact alarms'));
      await tester.pumpAndSettle();
      expect(opened.last, 'exactAlarms');
      status['exact'] = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Allow full-screen alarms'), findsOneWidget);
      await tester.tap(find.text('Allow full-screen alarms'));
      await tester.pumpAndSettle();
      expect(opened.last, 'fullScreenAlarms');
      status['fullScreen'] = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Allow display over other apps'), findsOneWidget);
      await tester.tap(find.text('Allow display over other apps'));
      await tester.pumpAndSettle();
      expect(opened.last, 'displayOverApps');
      status['overlay'] = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.textContaining('Reminders ready.'), findsOneWidget);
      expect(find.text('Allow notifications'), findsNothing);
    },
  );
  testWidgets(
    'denial releases the button so settings recovery remains available',
    (tester) async {
      permission = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: const Scaffold(body: AlarmSettings()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allow notifications'));
      await tester.pump();
      permission.complete();
      await tester.pumpAndSettle();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      final button = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Allow notifications'),
      );
      expect(button.onPressed, isNotNull);
      expect(
        find.text('Allow notifications to see prayer alarms.'),
        findsOneWidget,
      );
    },
  );
}
