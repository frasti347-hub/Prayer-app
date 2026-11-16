import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_alarm.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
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
  // The artwork band pushes the editor's buttons below a test screen's fold.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
  }

  (int, int) initialClock(WidgetTester tester) => (
    tester
        .widget<CupertinoPicker>(find.byType(CupertinoPicker).first)
        .scrollController!
        .initialItem,
    tester
        .widget<CupertinoPicker>(find.byType(CupertinoPicker).last)
        .scrollController!
        .initialItem,
  );
  void selectClock(WidgetTester tester, int hour, int minute) {
    tester
        .widget<CupertinoPicker>(find.byType(CupertinoPicker).first)
        .onSelectedItemChanged!(hour);
    tester
        .widget<CupertinoPicker>(find.byType(CupertinoPicker).last)
        .onSelectedItemChanged!(minute);
  }

  Future<AlarmOverview> load() async =>
      AlarmOverview(preferences: configs, upcoming: [next]);
  Future<void> save(PrayerAlarmConfig value) async {
    configs = [for (final c in configs) c.prayer == value.prayer ? value : c];
  }

  testWidgets('a refresh during a running read loads once more after it', (
    tester,
  ) async {
    final reads = <Completer<AlarmOverview>>[];
    Future<AlarmOverview> slowLoad() {
      reads.add(Completer<AlarmOverview>());
      return reads.last.future;
    }

    await tester.pumpWidget(app(AlarmsScreen(load: slowLoad, save: save)));
    expect(reads, hasLength(1));
    // A save finishes while the first read still holds the old snapshot.
    await tester.tap(find.byTooltip('Refresh alarms'));
    await tester.tap(find.byTooltip('Refresh alarms'));
    await tester.pump();
    expect(reads, hasLength(1));
    reads.first.complete(AlarmOverview(preferences: configs, upcoming: []));
    await tester.pump();
    expect(reads, hasLength(2));
    reads.last.complete(AlarmOverview(preferences: configs, upcoming: [next]));
    await tester.pumpAndSettle();
    expect(reads, hasLength(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('alarm tab has no toggles and editing preserves a muted prayer', (
    tester,
  ) async {
    configs[0] = configs.first.copyWith(enabled: false);
    await tester.pumpWidget(app(AlarmsScreen(load: load, save: save)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byTooltip('Edit Fajr alarm'), 200);
    expect(find.text('Fajr'), findsWidgets);
    expect(find.byType(Switch), findsNothing);
    expect(configs.first.enabled, isFalse);
    expect(configs.skip(1).every((c) => c.enabled), isTrue);
    expect(configs.first.offset, 10);
    await tester.tap(find.byTooltip('Edit Fajr alarm'));
    await tester.pumpAndSettle();
    expect(find.text('Change alarm time'), findsOneWidget);
    expect(find.text('Ring time'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Snooze duration'), findsNothing);
    expect(find.byType(DropdownButtonFormField<int>), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(configs.first.enabled, isFalse);
    expect(configs.first.offset, 10);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'wheel time selection saves a relative offset and caps at sunrise',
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
      await tester.pumpAndSettle();
      expect(find.textContaining('Alarm at 4:01'), findsOneWidget);
      await tapVisible(tester, find.text('Change alarm time'));
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoPicker), findsNWidgets(2));
      expect(initialClock(tester), (4, 1));
      selectClock(tester, 5, 51);
      await tester.tap(find.text('Set time'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Alarm at 4:59'), findsOneWidget);
      await tester.tap(find.text('Save alarm'));
      await tester.pumpAndSettle();
      expect(saved!.offset, 120);
      expect(saved!.prayer, PrayerName.fajr);
    },
  );

  testWidgets(
    'out-of-range time cannot apply and failed save keeps the chosen time',
    (tester) async {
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
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Change alarm time'));
      await tester.pumpAndSettle();
      selectClock(tester, 10, 0);
      await tester.tap(find.text('Set time'));
      await tester.pumpAndSettle();
      expect(
        find.text('Choose a time within 2 hours of the prayer time.'),
        findsOneWidget,
      );
      expect(saves, 0);
      selectClock(tester, 4, 16);
      await tester.tap(find.text('Set time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save alarm'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not save this alarm. Please try again.'),
        findsOneWidget,
      );
      expect(saves, 1);
      expect(find.textContaining('Alarm at 4:16'), findsOneWidget);
    },
  );

  testWidgets('cancelling the wheel leaves the saved offset unchanged', (
    tester,
  ) async {
    PrayerAlarmConfig? saved;
    await tester.pumpWidget(
      app(
        PrayerAlarmEditor(
          config: configs.first,
          next: next,
          formatTime: time,
          save: (value) async => saved = value,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Change alarm time'));
    await tester.pumpAndSettle();
    selectClock(tester, 3, 36);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(saved!.offset, 10);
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

  testWidgets('picker uses the prayer timezone and saves a negative offset', (
    tester,
  ) async {
    final location = PrayerCalculationSettings(
      latitude: 24.8607,
      longitude: 67.0011,
      timeZone: 'Asia/Karachi',
    );
    final maghrib = UpcomingPrayerAlarm(
      prayer: PrayerName.maghrib,
      date: '2026-10-19',
      prayerTime: DateTime.utc(2026, 10, 19, 13, 2),
      due: DateTime.utc(2026, 10, 19, 13, 12),
    );
    PrayerAlarmConfig? saved;
    await tester.pumpWidget(
      app(
        PrayerAlarmEditor(
          config: const PrayerAlarmConfig(
            prayer: PrayerName.maghrib,
            offset: 10,
          ),
          next: maghrib,
          toLocal: location.atLocation,
          formatTime: (value) => time(location.atLocation(value)),
          save: (value) async => saved = value,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Change alarm time'));
    await tester.pumpAndSettle();
    expect(initialClock(tester), (18, 12));
    selectClock(tester, 17, 47);
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alarm at 17:47'), findsOneWidget);
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(saved!.offset, -15);
    expect(saved!.prayer, PrayerName.maghrib);
  });

  testWidgets('confirming and changing the time across a DST transition', (
    tester,
  ) async {
    final location = PrayerCalculationSettings(
      latitude: 60.1699,
      longitude: 24.9384,
      timeZone: 'Europe/Helsinki',
    );
    final prayer = DateTime.utc(2026, 3, 29, 1, 30);
    PrayerAlarmConfig? saved;
    await tester.pumpWidget(
      app(
        PrayerAlarmEditor(
          config: const PrayerAlarmConfig(
            prayer: PrayerName.fajr,
            offset: -120,
          ),
          next: UpcomingPrayerAlarm(
            prayer: PrayerName.fajr,
            date: '2026-03-29',
            prayerTime: prayer,
            due: prayer.subtract(const Duration(minutes: 120)),
          ),
          toLocal: location.atLocation,
          formatTime: (value) => time(location.atLocation(value)),
          save: (value) async => saved = value,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Change alarm time'));
    await tester.pumpAndSettle();
    expect(initialClock(tester), (1, 30));
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoPicker), findsNothing);
    expect(find.textContaining('Alarm at 1:30'), findsOneWidget);
    await tapVisible(tester, find.text('Change alarm time'));
    await tester.pumpAndSettle();
    selectClock(tester, 2, 30);
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alarm at 2:30'), findsOneWidget);
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(saved!.offset, -60);
  });

  testWidgets(
    'clock wheels preserve times on another timezone transition date',
    (tester) async {
      final location = PrayerCalculationSettings(
        latitude: 24.8607,
        longitude: 67.0011,
        timeZone: 'Asia/Karachi',
      );
      final prayer = DateTime.utc(2026, 3, 28, 23, 30);
      PrayerAlarmConfig? saved;
      await tester.pumpWidget(
        app(
          PrayerAlarmEditor(
            config: const PrayerAlarmConfig(
              prayer: PrayerName.fajr,
              offset: -60,
            ),
            next: UpcomingPrayerAlarm(
              prayer: PrayerName.fajr,
              date: '2026-03-29',
              prayerTime: prayer,
              due: prayer.subtract(const Duration(minutes: 60)),
            ),
            toLocal: location.atLocation,
            formatTime: (value) => time(location.atLocation(value)),
            save: (value) async => saved = value,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Change alarm time'));
      await tester.pumpAndSettle();
      // 03:30 exists in Karachi, even when skipped on this date in Helsinki.
      // The wheels contain only clock fields and never construct a device date.
      expect(initialClock(tester), (3, 30));
      await tester.tap(find.text('Set time'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Alarm at 3:30'), findsOneWidget);
      await tester.tap(find.text('Save alarm'));
      await tester.pumpAndSettle();
      expect(saved!.offset, -60);
    },
  );

  testWidgets('alarm time is unavailable until a prayer time is calculated', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        PrayerAlarmEditor(config: configs.first, formatTime: time, save: save),
      ),
    );
    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Change alarm time'),
    );
    expect(button.onPressed, isNull);
    expect(
      find.textContaining('after your prayer location is set'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'editor has no snooze setting and saves ringtone with the relative offset',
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
        find.text('Ringtone'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
      // The list builds rows just past the edge, so scroll the row itself in.
      await tester.ensureVisible(find.text('Ringtone'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ringtone'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Morning light'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save alarm'));
      await tester.pumpAndSettle();
      expect(saved!.offset, 10);
      expect(saved!.toMap(), isNot(contains('snooze')));
      expect(saved!.ringtone, 'content://alarms/1');
      expect(saved!.ringtoneName, 'Morning light');
    },
  );

  for (final scenario in [
    (const Size(375, 812), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(844, 390), 1.5),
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
        find.byTooltip('Edit Isha alarm'),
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
        find.widgetWithText(OutlinedButton, 'Change alarm time'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Change alarm time'));
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoPicker), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Ringtone'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ringtone'));
      await tester.pumpAndSettle();
      expect(find.text('Find your sound'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('the minute wheel scrolls and saves the selected alarm time', (
    tester,
  ) async {
    PrayerAlarmConfig? saved;
    await tester.pumpWidget(
      app(
        PrayerAlarmEditor(
          config: configs.first,
          next: next,
          formatTime: time,
          save: (value) async => saved = value,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Change alarm time'));
    await tester.pumpAndSettle();
    await tester.timedDrag(
      find.byType(CupertinoPicker).last,
      const Offset(0, -64),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(saved!.offset, greaterThan(10));
  });

  testWidgets('time shortcut saves the offset across midnight', (tester) async {
    PrayerAlarmConfig? saved;
    final prayer = DateTime(2026, 10, 20, 0, 5);
    await tester.pumpWidget(
      app(
        PrayerAlarmEditor(
          config: const PrayerAlarmConfig(prayer: PrayerName.isha),
          next: UpcomingPrayerAlarm(
            prayer: PrayerName.isha,
            date: '2026-10-20',
            due: prayer,
            prayerTime: prayer,
          ),
          formatTime: time,
          save: (value) async => saved = value,
        ),
      ),
    );
    await tapVisible(tester, find.text('Change alarm time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 min before'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '10 min before'))
          .selected,
      isTrue,
    );
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    expect(find.text('Alarm at 23:55'), findsOneWidget);
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(saved!.offset, -10);
  });

  testWidgets('at prayer time shortcut resolves a repeated DST clock time', (
    tester,
  ) async {
    final location = PrayerCalculationSettings(
      latitude: 60.1699,
      longitude: 24.9384,
      timeZone: 'Europe/Helsinki',
    );
    // Both instants show 03:30 when the clock falls back. An explicit preset
    // must override the offset remembered by the wheel's clock-only selection.
    final prayer = DateTime.utc(2026, 10, 25, 1, 30);
    PrayerAlarmConfig? saved;
    await tester.pumpWidget(
      app(
        PrayerAlarmEditor(
          config: const PrayerAlarmConfig(prayer: PrayerName.fajr, offset: -60),
          next: UpcomingPrayerAlarm(
            prayer: PrayerName.fajr,
            date: '2026-10-25',
            due: prayer.subtract(const Duration(minutes: 60)),
            prayerTime: prayer,
          ),
          toLocal: location.atLocation,
          formatTime: (value) => time(location.atLocation(value)),
          save: (value) async => saved = value,
        ),
      ),
    );
    await tapVisible(tester, find.text('Change alarm time'));
    await tester.pumpAndSettle();
    expect(initialClock(tester), (3, 30));
    await tester.tap(find.text('At prayer time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set time'));
    await tester.pumpAndSettle();
    expect(find.text('At prayer time'), findsOneWidget);
    await tester.tap(find.text('Save alarm'));
    await tester.pumpAndSettle();
    expect(saved!.offset, 0);
  });

  testWidgets(
    'next alarm shows earliest queued time and ignores planned times',
    (tester) async {
      UpcomingPrayerAlarm alarm(
        int hour,
        int minute, {
        bool scheduled = true,
      }) => UpcomingPrayerAlarm(
        prayer: PrayerName.fajr,
        date: '2030-01-05',
        prayerTime: DateTime(2030, 1, 5, hour, minute),
        due: DateTime(2030, 1, 5, hour, minute),
        scheduled: scheduled,
      );
      await tester.pumpWidget(
        app(
          AlarmsScreen(
            load: () async => AlarmOverview(
              preferences: const [],
              upcoming: [
                alarm(7, 30),
                alarm(5, 0, scheduled: false),
                alarm(6, 15),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Upcoming alarms'), findsNothing);
      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.text('6:15 AM'), findsOneWidget);
      expect(find.text('7:30 AM'), findsNothing);
      expect(find.text('5:00 AM'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final (offset, expected) in [
    (0, '8:00 PM'),
    (15, '8:15 PM'),
    (-10, '7:50 PM'),
    (120, '9:29 PM'),
  ]) {
    testWidgets(
      'daily Isha keeps configured time with offset $offset after delay',
      (tester) async {
        final isha = UpcomingPrayerAlarm(
          prayer: PrayerName.isha,
          date: '2030-01-05',
          prayerTime: DateTime(2030, 1, 5, 20),
          due: DateTime(2030, 1, 5, 21, 4),
          end: DateTime(2030, 1, 5, 21, 30),
          snoozed: true,
          scheduled: true,
        );
        await tester.pumpWidget(
          app(
            AlarmsScreen(
              load: () async => AlarmOverview(
                preferences: [
                  PrayerAlarmConfig(prayer: PrayerName.isha, offset: offset),
                ],
                upcoming: [isha],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final dailyRow = find.byTooltip('Edit Isha alarm');
        expect(
          find.descendant(of: dailyRow, matching: find.text(expected)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: dailyRow, matching: find.textContaining('9:04')),
          findsNothing,
        );
        expect(find.text('9:04 PM'), findsOneWidget);
        expect(find.text('Reminder'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('the Alarms tab has no upcoming section', (tester) async {
    await tester.pumpWidget(app(AlarmsScreen(load: load, save: save)));
    await tester.pumpAndSettle();
    expect(find.text('NEXT ALARM'), findsOneWidget);
    expect(find.text('Upcoming alarms'), findsNothing);
    expect(find.textContaining('queued'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
