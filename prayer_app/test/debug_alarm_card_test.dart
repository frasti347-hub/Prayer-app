import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_alarm.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/alarms_screen.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

void main() {
  final calls = <MethodCall>[];
  Map<String, Object?> state = {};
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls.clear();
    state = {'status': 'off', 'scheduled': false};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, (call) async {
          calls.add(call);
          if (call.method == 'debugAlarmStatus') return state;
          if (call.method == 'scheduleDebugAlarm') {
            state = {
              'status': 'pending',
              'due': (call.arguments as Map)['at'],
              'scheduled': true,
            };
          }
          if (call.method == 'ringDebugAlarm') {
            state = {'status': 'firing', 'scheduled': false};
          }
          if (call.method == 'cancelDebugAlarm') {
            state = {'status': 'off', 'scheduled': false};
          }
          return null;
        });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, null);
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: AlarmsScreen(
          load: () async => AlarmOverview(
            preferences: [
              for (final p in PrayerName.values) PrayerAlarmConfig(prayer: p),
            ],
            upcoming: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Test alarm'), 250);
    await tester.pumpAndSettle();
  }

  testWidgets('Ring now can restart a ringing or delayed test alarm', (
    tester,
  ) async {
    await open(tester);
    await tester.ensureVisible(find.text('Ring now'));
    await tester.tap(find.text('Ring now'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'ringDebugAlarm'), hasLength(1));
    expect(find.text('Ringing'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Ring now'))
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Set time'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Ring now'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'ringDebugAlarm'), hasLength(2));
    state = {
      'status': 'pending',
      'active': true,
      'delays': 1,
      'due': DateTime.now()
          .add(const Duration(minutes: 10))
          .millisecondsSinceEpoch,
      'scheduled': true,
    };
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ring now'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'ringDebugAlarm'), hasLength(3));
    expect(
      calls.any(
        (c) => c.method == 'savePrayerAlarm' || c.method == 'recordTest',
      ),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('custom test alarm schedules the selected clock time', (
    tester,
  ) async {
    await open(tester);
    await tester.ensureVisible(find.text('Set time'));
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch to text input mode'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.first, '23');
    await tester.enterText(fields.last, '47');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    final scheduled = calls.singleWhere(
      (c) => c.method == 'scheduleDebugAlarm',
    );
    final at = DateTime.fromMillisecondsSinceEpoch(
      (scheduled.arguments as Map)['at'] as int,
    );
    expect((at.hour, at.minute, at.second), (23, 47, 0));
    expect(at.isAfter(DateTime.now()), isTrue);
    expect(find.textContaining('23:47'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('blocked test alarm displays the platform reason', (
    tester,
  ) async {
    await open(tester);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, (call) async {
          if (call.method == 'ringDebugAlarm') {
            throw PlatformException(
              code: 'alarm_unavailable',
              message: 'Allow notifications first.',
            );
          }
          return state;
        });
    await tester.ensureVisible(find.text('Ring now'));
    await tester.tap(find.text('Ring now'));
    await tester.pumpAndSettle();
    expect(find.text('Allow notifications first.'), findsOneWidget);
    expect(find.text('Not scheduled'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });
}
