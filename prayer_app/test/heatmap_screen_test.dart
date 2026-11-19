import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/heatmap_screen.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/services/backend_services.dart';
import 'package:prayer_app/state/heatmap_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

import 'support/home_fixture.dart';
import 'support/fake_auth_service.dart';

void main() {
  testWidgets('a new account only sees its creation day in daily record', (
    tester,
  ) async {
    final now = DateTime.now();
    final auth = FakeAuthService()
      ..userId = 'new-account'
      ..accountCreatedAt = DateTime(now.year, now.month, now.day);
    final previousAuth = BackendServices.auth;
    addTearDown(() async {
      BackendServices.auth = previousAuth;
      await auth.events.close();
    });
    BackendServices.auth = auth;
    await tester.pumpWidget(
      MaterialApp(theme: PrayerTheme.dark, home: const HeatmapScreen()),
    );
    final grid = tester.widget<ListView>(find.byKey(const Key('history-grid')));
    expect(grid.childrenDelegate.estimatedChildCount, 1);
    await tester.pumpAndSettle();
    expect(find.text('Load earlier days'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('missed-prayer-meters')));
    expect(find.text('Missed prayers in the last 1 day'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'home grid icon and five-circle region both open the new screen',
    (tester) async {
      final home = HomeFixture();
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PostLoginScreen(controller: home),
        ),
      );
      await tester.pumpAndSettle();
      for (final target in [
        find.byIcon(Icons.grid_view_rounded),
        find.byKey(const Key('home-grid-region')),
      ]) {
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(find.byType(HeatmapScreen), findsOneWidget);
        await tester.tap(find.byIcon(Icons.home_outlined).last);
        await tester.pumpAndSettle();
        expect(find.byType(HeatmapScreen), findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      home.dispose();
    },
  );

  testWidgets(
    'history gives every day five labelled prayer outcomes without a legend',
    (tester) async {
      final controller = HeatmapController(clock: () => DateTime(2026, 10, 16));
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: HeatmapScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      final grid = tester.widget<ListView>(
        find.byKey(const Key('history-grid')),
      );
      expect(grid.reverse, isTrue);
      for (final prayer in PrayerName.values) {
        expect(
          tester
              .widget<Text>(find.byKey(Key('history-column-${prayer.name}')))
              .data,
          prayer.storedValue,
        );
      }
      final headings = tester.getRect(
        find.byKey(const Key('history-column-headings')),
      );
      expect(
        tester.getTopLeft(find.byKey(const Key('history-grid'))).dy,
        greaterThanOrEqualTo(headings.bottom),
      );
      expect(find.text('Not recorded'), findsNothing);
      expect(find.text('First reminder'), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('missed-prayer-meters')));
      expect(find.text('Missed prayers in the last 30 days'), findsOneWidget);
      for (final prayer in PrayerName.values) {
        expect(find.byKey(Key('missed-bar-${prayer.name}')), findsOneWidget);
      }
      final today = tester.getCenter(find.byIcon(Icons.home_outlined)).dx;
      final history = tester.getCenter(find.byIcon(Icons.grid_view_rounded)).dx;
      final alarms = tester.getCenter(find.byIcon(Icons.alarm_outlined)).dx;
      final settings = tester
          .getCenter(find.byIcon(Icons.settings_outlined))
          .dx;
      expect(history - today, closeTo(alarms - history, .1));
      expect(settings - alarms, closeTo(alarms - history, .1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  void phoneScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  HeatmapController alarmOffHistory(
    Future<void> Function(DateTime, PrayerName, bool) save,
    ResponseBucket Function() bucket,
  ) => HeatmapController(
    clock: () => DateTime(2026, 10, 16),
    loadMissedCounts: () async => {},
    answerAlarmOff: save,
    loadPage: (_, through) async => PrayerHistoryPage(
      records: [
        PrayerHistoryRecord(
          date: through,
          prayer: PrayerName.fajr,
          bucket: bucket(),
        ),
      ],
      hasMore: false,
    ),
  );

  testWidgets(
    'opening history asks about an alarm off prayer and saves the answer',
    (tester) async {
      phoneScreen(tester);
      var saved = ResponseBucket.alarmOff;
      final answers = <(DateTime, PrayerName, bool)>[];
      final controller = alarmOffHistory((date, prayer, prayed) async {
        answers.add((date, prayer, prayed));
        saved = prayed ? ResponseBucket.selfReported : ResponseBucket.red;
      }, () => saved);
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: HeatmapScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      // Asked without tapping anything.
      expect(find.text('Did you pray Fajr?'), findsOneWidget);
      final notNow = find.byKey(const Key('answer-not-now'));
      final missed = find.byKey(const Key('answer-missed'));
      final prayedPill = find.byKey(const Key('answer-prayed'));
      // Missed and Prayed are pills of one size, centered, with Not now
      // centered under Prayed.
      expect(tester.getSize(missed), tester.getSize(prayedPill));
      for (final button in [missed, notNow]) {
        expect(
          tester.getCenter(button).dx,
          moreOrLessEquals(tester.getCenter(prayedPill).dx, epsilon: .5),
        );
      }
      expect(
        tester.getTopLeft(prayedPill).dy,
        greaterThan(tester.getBottomLeft(missed).dy),
      );
      expect(
        tester.getTopLeft(notNow).dy,
        greaterThan(tester.getBottomLeft(prayedPill).dy),
      );
      final notNowText = tester.widget<Text>(
        find.descendant(of: notNow, matching: find.byType(Text)),
      );
      expect(notNowText.style?.decoration, TextDecoration.underline);

      await tester.tap(notNow);
      await tester.pumpAndSettle();
      expect(find.text('Did you pray Fajr?'), findsNothing);
      expect(answers, isEmpty);

      // The cell still opens the question.
      final cell = find.byKey(const Key('history-cell-2026-10-16-fajr'));
      expect(
        find.bySemanticsLabel(RegExp('Alarm not set, tap to answer')),
        findsOneWidget,
      );
      await tester.tap(cell);
      await tester.pumpAndSettle();
      await tester.tap(prayedPill);
      await tester.pump();
      // Logging while it saves, then Logged with the time, then it closes.
      expect(find.text('Logging'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Logged'), findsOneWidget);
      expect(find.textContaining('Fajr logged at'), findsOneWidget);
      // The answer stays on screen briefly before the dialog closes.
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Did you pray Fajr?'), findsNothing);
      expect(answers, [(DateTime(2026, 10, 16), PrayerName.fajr, true)]);
      expect(
        controller.bucketFor(DateTime(2026, 10, 16), PrayerName.fajr),
        ResponseBucket.selfReported,
      );
      final answered = tester.widget<Container>(cell);
      expect(
        (answered.decoration as BoxDecoration).color,
        const Color(0xFF4FB3A9),
      );
      expect(
        find.bySemanticsLabel(RegExp('Prayed, without an alarm')),
        findsOneWidget,
      );
    },
  );

  testWidgets('unanswered prayers are asked oldest first until Not now', (
    tester,
  ) async {
    phoneScreen(tester);
    final answers = <(DateTime, PrayerName, bool)>[];
    final buckets = {
      (16, PrayerName.dhuhr): ResponseBucket.alarmOff,
      (15, PrayerName.isha): ResponseBucket.alarmOff,
      (14, PrayerName.asr): ResponseBucket.alarmOff,
    };
    final controller = HeatmapController(
      clock: () => DateTime(2026, 10, 16),
      loadMissedCounts: () async => {},
      answerAlarmOff: (date, prayer, prayed) async {
        answers.add((date, prayer, prayed));
        buckets[(date.day, prayer)] = prayed
            ? ResponseBucket.selfReported
            : ResponseBucket.red;
      },
      loadPage: (_, _) async => PrayerHistoryPage(
        records: [
          for (final entry in buckets.entries)
            PrayerHistoryRecord(
              date: DateTime(2026, 10, entry.key.$1),
              prayer: entry.key.$2,
              bucket: entry.value,
            ),
        ],
        hasMore: false,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: HeatmapScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Did you pray Asr?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('answer-missed')));
    await tester.pump();
    expect(find.text('Logging'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Asr logged as missed.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Did you pray Isha?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('answer-not-now')));
    await tester.pumpAndSettle();
    // Not now ends this visit's questions.
    expect(find.text('Did you pray Dhuhr?'), findsNothing);
    expect(answers, [(DateTime(2026, 10, 14), PrayerName.asr, false)]);
  });

  testWidgets('a failed answer keeps the prayer open and says so', (
    tester,
  ) async {
    phoneScreen(tester);
    final controller = alarmOffHistory(
      (_, _, _) async => throw StateError('offline'),
      () => ResponseBucket.alarmOff,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: HeatmapScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('answer-missed')));
    await tester.pumpAndSettle();
    // The question stays open with the buttons back and the reason shown.
    expect(find.text('Did you pray Fajr?'), findsOneWidget);
    expect(find.text('Missed'), findsOneWidget);
    expect(
      find.text(
        'Could not save your answer. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(
      controller.bucketFor(DateTime(2026, 10, 16), PrayerName.fajr),
      ResponseBucket.alarmOff,
    );
  });

  testWidgets('scrolling upward loads older rows and missed bars use records', (
    tester,
  ) async {
    var pages = 0;
    final controller = HeatmapController(
      clock: () => DateTime(2026, 10, 16),
      loadMissedCounts: () async => {PrayerName.fajr: 99},
      loadPage: (_, through) async {
        pages++;
        return PrayerHistoryPage(
          records: [
            PrayerHistoryRecord(
              date: through,
              prayer: PrayerName.fajr,
              bucket: ResponseBucket.red,
            ),
            PrayerHistoryRecord(
              date: through,
              prayer: PrayerName.dhuhr,
              bucket: ResponseBucket.brightGreen,
            ),
          ],
          hasMore: pages < 2,
        );
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: HeatmapScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(pages, 1);
    expect(find.text('Missed prayers in the last 30 days'), findsOneWidget);
    final todayCell = tester.widget<Container>(
      find.byKey(const Key('history-cell-2026-10-16-fajr')),
    );
    expect(
      (todayCell.decoration as BoxDecoration).color,
      const Color(0xFFD56B6B),
    );
    final grid = find.byKey(const Key('history-grid'));
    final headingPosition = tester.getTopLeft(
      find.byKey(const Key('history-column-headings')),
    );
    // Drag downward to reveal rows above the newest day in a reversed list.
    for (var i = 0; i < 10 && pages < 2; i++) {
      await tester.drag(grid, const Offset(0, 600));
      await tester.pumpAndSettle();
    }
    expect(pages, 2);
    expect(
      tester.getTopLeft(find.byKey(const Key('history-column-headings'))),
      headingPosition,
    );
    expect(controller.days.length, 60);
    expect(find.text('Missed prayers in the last 60 days'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('missed-bar-fajr')));
    expect(find.byKey(const Key('missed-bar-fajr')), findsOneWidget);
    final meters = find.byKey(const Key('missed-prayer-meters'));
    expect(
      find.descendant(of: meters, matching: find.text('2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: meters, matching: find.text('99')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
