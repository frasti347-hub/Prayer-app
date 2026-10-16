import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/home_artwork.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

import 'support/home_fixture.dart';

void main() {
  testWidgets('each full prayer pill requests an override for that prayer', (
    tester,
  ) async {
    final controller = HomeFixture();
    final selected = <PrayerName>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(
          controller: controller,
          onEditPrayerTime: selected.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final prayer in PrayerName.values) {
      final pill = find.byKey(Key('prayer-time-button-${prayer.name}'));
      await tester.ensureVisible(pill);
      final bounds = tester.getRect(pill);
      await tester.tapAt(bounds.centerLeft + const Offset(8, 0));
      await tester.tapAt(bounds.centerRight - const Offset(8, 0));
      expect(selected.sublist(selected.length - 2), [prayer, prayer]);
    }
    expect(selected, hasLength(10));
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('home replaces the asset when the time state changes', (
    tester,
  ) async {
    final controller = HomeFixture();
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(controller: controller),
      ),
    );
    for (final scenario in {
      12: HomeArtwork.daytime,
      17: HomeArtwork.evening,
      20: HomeArtwork.night,
    }.entries) {
      controller.setTime(DateTime(2026, 10, 8, scenario.key));
      await tester.pump();
      final image = tester.widget<Image>(find.byKey(const Key('home-artwork')));
      expect((image.image as AssetImage).assetName, scenario.value.asset);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
    'home shows next prayer, today only, five rows and requested text',
    (tester) async {
      final controller = HomeFixture();
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PostLoginScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('next-prayer-name'))).data,
        'Maghrib',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('next-prayer-time'))).data,
        '6:03',
      );
      expect(find.text("Today's prayers"), findsOneWidget);
      expect(find.text('Isha'), findsOneWidget);
      final circles = find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.key.toString().contains('prayer-circle-'),
      );
      expect(circles, findsNWidgets(5));
      final upcoming = tester.widget<Container>(
        find.byKey(const Key('prayer-circle-maghrib')),
      );
      expect((upcoming.decoration! as BoxDecoration).color, isNull);
      final confirmed = tester.widget<Container>(
        find.byKey(const Key('prayer-circle-fajr')),
      );
      expect(
        (confirmed.decoration! as BoxDecoration).color,
        PrayerColors.green,
      );
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .toSet();
      expect(
        texts.difference({
          'Maghrib',
          '6:03',
          'F',
          'D',
          'A',
          'M',
          'I',
          "Today's prayers",
          'Fajr',
          'Dhuhr',
          'Asr',
          'Isha',
          '5:03',
          '2:12',
          '4:20',
          '8:00',
          '',
        }),
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets('whole second region and grid icon share the grid destination', (
    tester,
  ) async {
    final controller = HomeFixture();
    var gridVisits = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(
          controller: controller,
          onOpenGrid: () => gridVisits++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byKey(const Key('home-grid-arrow'))),
    );
    expect(gridVisits, 1);
    await tester.tapAt(
      tester.getCenter(find.byKey(const Key('prayer-circle-fajr'))),
    );
    expect(gridVisits, 2);
    final region = tester.getRect(find.byKey(const Key('home-grid-region')));
    await tester.tapAt(region.topLeft + const Offset(4, 24));
    expect(gridVisits, 3);
    // The top arch is included; the area beneath the lower curve is excluded.
    await tester.tapAt(region.topCenter + const Offset(0, 5));
    expect(gridVisits, 4);
    await tester.tapAt(region.bottomCenter - const Offset(0, 5));
    expect(gridVisits, 4);
    await tester.tap(find.byIcon(Icons.grid_view_rounded));
    expect(gridVisits, 5);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
    'small phone with enlarged text keeps all five prayers accessible',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final controller = HomeFixture();
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PostLoginScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Isha'));
      expect(tester.takeException(), isNull);
      expect(
        find.byIcon(Icons.settings_outlined).hitTestable(),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}
