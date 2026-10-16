import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/heatmap_screen.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/state/heatmap_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

import 'support/home_fixture.dart';

void main() {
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
    'grid has five columns, empty graphic space and a shorter titled meter pill',
    (tester) async {
      final controller = HeatmapController(clock: () => DateTime(2026, 10, 16));
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: HeatmapScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      final grid = tester.widget<GridView>(
        find.byKey(const Key('history-grid')),
      );
      expect(
        (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount,
        5,
      );
      expect(grid.reverse, isTrue);
      for (final prayer in PrayerName.values) {
        expect(
          tester
              .widget<Text>(find.byKey(Key('history-column-${prayer.name}')))
              .data,
          prayer.storedValue[0],
        );
      }
      final headings = tester.getRect(
        find.byKey(const Key('history-column-headings')),
      );
      expect(
        tester.getTopLeft(find.byKey(const Key('history-grid'))).dy,
        greaterThanOrEqualTo(headings.bottom),
      );
      expect(find.byKey(const Key('history-graphic-space')), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      final body = tester.getSize(find.byKey(const Key('history-content')));
      final meters = tester.getSize(
        find.byKey(const Key('missed-prayer-meters')),
      );
      expect(meters.height, closeTo(body.height / 5, .1));
      expect(
        find.descendant(
          of: find.byKey(const Key('missed-prayer-meters')),
          matching: find.text('most missed prayers'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getCenter(find.byIcon(Icons.grid_view_rounded)).dx,
        closeTo(
          tester.view.physicalSize.width / tester.view.devicePixelRatio / 2,
          .1,
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets('scrolling upward loads older rows and missed bars use records', (
    tester,
  ) async {
    var pages = 0;
    final controller = HeatmapController(
      clock: () => DateTime(2026, 10, 16),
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
    expect(controller.missedCounts[PrayerName.fajr], 2);
    expect(controller.missedCounts[PrayerName.dhuhr], 0);
    expect(find.byKey(const Key('missed-bar-fajr')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
    'small screen and landscape preserve navigation without overflow',
    (tester) async {
      for (final size in [const Size(320, 568), const Size(844, 390)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        final controller = HeatmapController();
        await tester.pumpWidget(
          MaterialApp(
            theme: PrayerTheme.dark,
            home: HeatmapScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.home_outlined).hitTestable(), findsOneWidget);
        expect(
          find.byIcon(Icons.settings_outlined).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    },
  );
}
