import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_alarm.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/alarms_screen.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

void main() {
  final next = UpcomingPrayerAlarm(
    prayer: PrayerName.fajr,
    date: '2026-10-20',
    prayerTime: DateTime(2026, 10, 20, 3, 51),
    due: DateTime(2026, 10, 20, 4, 1),
    end: DateTime(2026, 10, 20, 5),
    sunrise: DateTime(2026, 10, 20, 5),
    scheduled: true,
  );
  String time(DateTime value) =>
      '${value.hour}:${value.minute.toString().padLeft(2, '0')}';
  late List<PrayerAlarmConfig> configs;
  final calls = <MethodCall>[];
  setUp(() {
    configs = [
      for (final p in PrayerName.values)
        PrayerAlarmConfig(prayer: p, offset: p == PrayerName.fajr ? 10 : 0),
    ];
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, (call) async {
          calls.add(call);
          if (call.method == 'ringtones') {
            return [
              {'uri': '', 'name': 'Default alarm sound'},
              {'uri': 'content://alarms/1', 'name': 'Morning light'},
            ];
          }
          if (call.method == 'savePrayerAlarm') return <int>[];
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PrayerAlarmService.channel, null),
  );

  Widget app(Widget child) => MaterialApp(theme: PrayerTheme.dark, home: child);
  Future<AlarmOverview> load() async =>
      AlarmOverview(preferences: configs, upcoming: [next]);
  Future<void> save(PrayerAlarmConfig value) async {
    configs = [for (final c in configs) c.prayer == value.prayer ? value : c];
  }

  testWidgets(
    'switch disables only the chosen namaz and editing keeps its saved values',
    (tester) async {
      await tester.pumpWidget(app(AlarmsScreen(load: load, save: save)));
      await tester.pumpAndSettle();
      expect(find.text('Fajr'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(configs.first.enabled, isFalse);
      expect(configs.skip(1).every((c) => c.enabled), isTrue);
      expect(configs.first.offset, 10);
      await tester.tap(find.byTooltip('Edit Fajr alarm'));
      await tester.pumpAndSettle();
      expect(find.text('After prayer time'), findsOneWidget);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('relative delay preview follows Fajr and caps at sunrise', (
    tester,
  ) async {
    PrayerAlarmConfig? saved;
    await tester.pumpWidget(
      app(
        PrayerAlarmEditor(
          config: configs.first,
          next: next,
          formatTime: time,
          save: (value) async {
            saved = value;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Alarm at 4:01'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '120');
    await tester.pump();
    expect(find.textContaining('Alarm at 4:59'), findsOneWidget);
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(saved!.offset, 120);
    expect(saved!.prayer, PrayerName.fajr);
  });

  testWidgets('invalid delay cannot save and failed save keeps edits', (
    tester,
  ) async {
    var saves = 0;
    await tester.pumpWidget(
      app(
        PrayerAlarmEditor(
          config: configs.first,
          next: next,
          formatTime: time,
          save: (_) async {
            saves++;
            throw Exception('offline');
          },
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(find.text('Enter 1 to 120 minutes.'), findsOneWidget);
    expect(saves, 0);
    await tester.enterText(find.byType(TextFormField), '25');
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save this alarm. Please try again.'),
      findsOneWidget,
    );
    expect(saves, 1);
  });

  testWidgets('ringtone preview stops on leaving the picker', (tester) async {
    await tester.pumpWidget(app(const AlarmRingtoneScreen(selected: '')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Preview Morning light'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'previewRingtone');
    expect(calls.last.arguments, {'uri': 'content://alarms/1'});
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(calls.last.method, 'stopRingtonePreview');
  });

  testWidgets(
    'editor saves its chosen snooze and ringtone with the relative offset',
    (tester) async {
      PrayerAlarmConfig? saved;
      await tester.pumpWidget(
        app(
          PrayerAlarmEditor(
            config: configs.first,
            next: next,
            formatTime: time,
            save: (value) async {
              saved = value;
            },
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('10 minutes'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('10 minutes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15 minutes').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Ringtone'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Ringtone'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Morning light'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save alarm'));
      await tester.pumpAndSettle();
      expect(saved!.offset, 10);
      expect(saved!.snooze, 15);
      expect(saved!.ringtone, 'content://alarms/1');
      expect(saved!.ringtoneName, 'Morning light');
    },
  );

  for (final scenario in [
    (const Size(375, 812), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(844, 390), 1.5),
    (const Size(390, 844), 3.2),
  ]) {
    testWidgets('alarm controls fit ${scenario.$1} with text ${scenario.$2}', (
      tester,
    ) async {
      tester.view.physicalSize = scenario.$1;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scenario.$2;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(app(AlarmsScreen(load: load, save: save)));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Upcoming alarms'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        app(
          PrayerAlarmEditor(
            config: configs.first,
            next: next,
            formatTime: time,
            save: save,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Ringtone'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
