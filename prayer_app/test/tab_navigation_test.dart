import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/home_artwork.dart';
import 'package:prayer_app/navigation/prayer_tab_route.dart';
import 'package:prayer_app/screens/heatmap_screen.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/services/app_route_observer.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:prayer_app/widgets/artwork_page.dart';
import 'package:prayer_app/widgets/prayer_navigation_bar.dart';

import 'support/home_fixture.dart';

Finder _header(PrayerTab tab) => tab == PrayerTab.home
    ? find.byKey(const Key('next-prayer-name'))
    : find.byKey(const Key('page-title'));

Future<Uint8List> _pixels(WidgetTester tester, Key key) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  }))!;
}

List<int> _crop(Uint8List pixels, Rect bounds, int width) => [
  for (var y = bounds.top.ceil(); y < bounds.bottom.floor(); y++)
    ...pixels.sublist(
      (y * width + bounds.left.ceil()) * 4,
      (y * width + bounds.right.floor()) * 4,
    ),
];

Future<void> _select(WidgetTester tester, PrayerTab tab) => tester.tap(
  find.descendant(
    of: find.byType(PrayerNavigationBar).last,
    matching: find.byIcon(switch (tab) {
      PrayerTab.home => Icons.home_outlined,
      PrayerTab.grid => Icons.grid_view_rounded,
      PrayerTab.alarms => Icons.alarm_outlined,
      PrayerTab.settings => Icons.settings_outlined,
    }),
  ),
);

/// Decodes every artwork up front, so image loading never changes a frame.
Future<void> _precacheArtwork(WidgetTester tester) async {
  final element = tester.element(find.byType(PostLoginScreen));
  await tester.runAsync(() async {
    for (final art in HomeArtwork.values) {
      await precacheImage(AssetImage(art.asset), element);
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  // One switch of each kind: opening a tab from Home, returning to Home, and
  // moving between two other tabs. Every pair runs through the same route.
  const switches = [
    (PrayerTab.home, PrayerTab.settings),
    (PrayerTab.alarms, PrayerTab.home),
    (PrayerTab.grid, PrayerTab.alarms),
  ];
  for (final reduceMotion in [false, true]) {
    for (final (from, to) in switches) {
      final name = reduceMotion
          ? '${from.name} to ${to.name} is instant with reduced motion'
          : '${from.name} to ${to.name} is fully drawn when the switch ends';
      testWidgets(name, (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        const capture = Key('tab-capture');
        final home = HomeFixture();
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          home.dispose();
          debugDefaultTargetPlatformOverride = null;
        });
        await tester.pumpWidget(
          RepaintBoundary(
            key: capture,
            child: MaterialApp(
              theme: PrayerTheme.dark.copyWith(
                platform: TargetPlatform.android,
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: reduceMotion),
                child: child!,
              ),
              navigatorObservers: [appRouteObserver],
              home: PostLoginScreen(controller: home),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _precacheArtwork(tester);
        if (from != PrayerTab.home) {
          await _select(tester, from);
          await tester.pumpAndSettle();
        }

        await _select(tester, to);
        // With motion, the artwork and tab bar move for one transition;
        // the page must then already be complete, with nothing left loading.
        // The first frame starts the switch's clock.
        await tester.pump();
        if (!reduceMotion) await tester.pump(PrayerTabRoute.duration);
        final endFrame = await _pixels(tester, capture);
        await tester.pumpAndSettle();
        final settledFrame = await _pixels(tester, capture);
        // The top of the heading: below it, the subtitle's soft shadow can
        // change once a page's data arrives.
        final heading = tester.getRect(_header(to));
        final bounds = Rect.fromLTWH(
          heading.left,
          heading.top,
          heading.width,
          heading.height * .4,
        );
        final width = tester.getSize(find.byKey(capture)).width.toInt();
        final end = _crop(endFrame, bounds, width);
        final settled = _crop(settledFrame, bounds, width);
        var largest = 0;
        for (var i = 0; i < end.length; i++) {
          final change = (end[i] - settled[i]).abs();
          if (change > largest) largest = change;
        }
        expect(
          largest,
          lessThanOrEqualTo(1),
          reason:
              'The destination heading must have its final position and '
              'opacity as soon as the switch ends.',
        );
        expect(
          tester
              .widget<PrayerNavigationBar>(find.byType(PrayerNavigationBar))
              .activeTab,
          to,
        );
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }

  testWidgets('the artwork and tab bar stay in place while the page fades', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final home = HomeFixture();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      home.dispose();
      debugDefaultTargetPlatformOverride = null;
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark.copyWith(platform: TargetPlatform.android),
        navigatorObservers: [appRouteObserver],
        home: PostLoginScreen(controller: home),
      ),
    );
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byType(PrayerNavigationBar));
    await _select(tester, PrayerTab.grid);
    await tester.pump();
    await tester.pump(PrayerTabRoute.duration ~/ 2);
    // Mid-switch both pages draw the artwork at one shared height, between
    // Home's tall hero and History's band, so it reads as one picture.
    final art = find.byType(ArtworkImage);
    expect(art, findsNWidgets(2));
    final homeArt = tester.getRect(art.first);
    final historyArt = tester.getRect(art.last);
    expect(historyArt, homeArt);
    expect(homeArt.height, inExclusiveRange(250, 520));
    // The tab bar is a hero that stays in place.
    for (final element in find.byType(PrayerNavigationBar).evaluate()) {
      expect(tester.getRect(find.byWidget(element.widget)), bar);
    }
    final title = tester.widget<FadeTransition>(
      find
          .ancestor(
            of: find.byKey(const Key('page-title')),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(title.opacity.value, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('page-title')), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('switching between two tabs runs one transition over the first', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final home = HomeFixture();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      home.dispose();
      debugDefaultTargetPlatformOverride = null;
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark.copyWith(platform: TargetPlatform.android),
        navigatorObservers: [appRouteObserver],
        home: PostLoginScreen(controller: home),
      ),
    );
    await tester.pumpAndSettle();
    await _select(tester, PrayerTab.settings);
    await tester.pumpAndSettle();

    await _select(tester, PrayerTab.grid);
    await tester.pump();
    await tester.pump(PrayerTabRoute.duration ~/ 2);
    // History fades in over Settings; Home is never uncovered.
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(HeatmapScreen), findsOneWidget);
    expect(find.byType(PostLoginScreen), findsNothing);
    final art = find.byType(ArtworkImage);
    expect(tester.getRect(art.first), tester.getRect(art.last));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);

    // Only one tab sits over Home, so one step goes back to it.
    await _select(tester, PrayerTab.home);
    await tester.pumpAndSettle();
    expect(find.byType(PostLoginScreen), findsOneWidget);
    expect(find.byType(HeatmapScreen), findsNothing);
    expect(
      Navigator.of(tester.element(find.byType(PostLoginScreen))).canPop(),
      isFalse,
    );
    debugDefaultTargetPlatformOverride = null;
  });
}
