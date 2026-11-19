import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_alarm.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/alarms_screen.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:prayer_app/widgets/pray_now_button.dart';

void main() {
  final configs = [
    for (final p in PrayerName.values) PrayerAlarmConfig(prayer: p),
  ];
  // A Dhuhr alarm delayed once: its prayer time has started and it rings again later.
  UpcomingPrayerAlarm delayed({DateTime? prayerTime}) {
    final start =
        prayerTime ?? DateTime.now().subtract(const Duration(minutes: 20));
    return UpcomingPrayerAlarm(
      id: 42,
      prayer: PrayerName.dhuhr,
      date: '2026-11-19',
      prayerTime: start,
      due: DateTime.now().add(const Duration(minutes: 10)),
      snoozed: true,
      scheduled: true,
    );
  }

  Widget app(Widget child) => MaterialApp(theme: PrayerTheme.dark, home: child);

  Future<void> showPanel(WidgetTester tester, AlarmsScreen screen) async {
    await tester.pumpWidget(app(screen));
    await tester.pumpAndSettle();
  }

  testWidgets('Pray now logs a delayed alarm with the I\'m praying motion', (
    tester,
  ) async {
    var upcoming = [delayed()];
    var reads = 0;
    final logged = <UpcomingPrayerAlarm>[];
    final save = Completer<void>();
    await showPanel(
      tester,
      AlarmsScreen(
        load: () async {
          reads++;
          return AlarmOverview(preferences: configs, upcoming: upcoming);
        },
        prayNow: (alarm) {
          logged.add(alarm);
          return save.future;
        },
      ),
    );
    final button = find.byKey(const Key('pray-now'));
    expect(button, findsOneWidget);
    final fullWidth = tester.getSize(button).width;

    await tester.tap(button);
    await tester.pump();
    expect(logged.single.id, 42);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Logging'), findsOneWidget);
    expect(find.text('Pray now'), findsNothing);
    expect(tester.getSize(button).width, lessThan(fullWidth / 2));

    // A refresh while saving drops the alarm, but the panel keeps it.
    upcoming = [];
    await tester.tap(find.byTooltip('Refresh alarms'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Logging'), findsOneWidget);
    save.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Logged'), findsOneWidget);
    expect(find.textContaining('Dhuhr logged at'), findsOneWidget);

    final readsBefore = reads;
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(reads, greaterThan(readsBefore));
    expect(find.text('No alarm set'), findsOneWidget);
    expect(button, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a failed Pray now shows the reason and can be tried again', (
    tester,
  ) async {
    var attempts = 0;
    await showPanel(
      tester,
      AlarmsScreen(
        load: () async =>
            AlarmOverview(preferences: configs, upcoming: [delayed()]),
        prayNow: (_) async {
          attempts++;
          throw PlatformException(
            code: 'alarm_unavailable',
            message: 'This alarm is ringing. Answer it on the alarm screen.',
          );
        },
      ),
    );
    await tester.tap(find.byKey(const Key('pray-now')));
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(
      find.text('This alarm is ringing. Answer it on the alarm screen.'),
      findsOneWidget,
    );
    expect(find.text('Pray now'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pray-now')));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Pray now waits for the prayer time to start', (tester) async {
    await showPanel(
      tester,
      AlarmsScreen(
        load: () async => AlarmOverview(
          preferences: configs,
          upcoming: [
            delayed(
              prayerTime: DateTime.now().add(const Duration(minutes: 5)),
            ),
          ],
        ),
      ),
    );
    expect(find.text('NEXT ALARM'), findsOneWidget);
    expect(find.byType(PrayNowButton), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('upcoming alarms carry their prayer instance id', () {
    final alarm = UpcomingPrayerAlarm.fromMap({
      'id': 42,
      'prayer': 'Dhuhr',
      'date': '2026-11-19',
      'due': 1,
      'prayerTime': 0,
      'kind': 'prayer',
    });
    expect(alarm.id, 42);
  });
}
