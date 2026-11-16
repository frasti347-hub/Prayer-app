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
    'a prayer with its alarm off asks the user and saves the answer',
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
      final cell = find.byKey(const Key('history-cell-2026-10-16-fajr'));
      expect(
        find.bySemanticsLabel(RegExp('Alarm not set, tap to answer')),
        findsOneWidget,
      );

      await tester.tap(cell);
      await tester.pumpAndSettle();
      expect(find.text('Did you pray Fajr?'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(answers, isEmpty);
      expect(
        controller.canAnswer(DateTime(2026, 10, 16), PrayerName.fajr),
        isTrue,
      );

      await tester.tap(cell);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('answer-prayed')));
      await tester.pumpAndSettle();
      expect(answers, [(DateTime(2026, 10, 16), PrayerName.fajr, true)]);
      expect(
        controller.bucketFor(DateTime(2026, 10, 16), PrayerName.fajr),
        ResponseBucket.selfReported,
      );
      expect(
        controller.canAnswer(DateTime(2026, 10, 16), PrayerName.fajr),
        isFalse,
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
    await tester.tap(find.byKey(const Key('history-cell-2026-10-16-fajr')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('answer-missed')));
    await tester.pumpAndSettle();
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
