import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/home_artwork.dart';
import 'package:prayer_app/navigation/prayer_tab_route.dart';
import 'package:prayer_app/screens/alarms_screen.dart';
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

/// The heading of [tab]'s own page, so two pages' headings can be told apart.
Finder _titleOn(PrayerTab tab) => find.descendant(
  of: find.byType(switch (tab) {
    PrayerTab.home => PostLoginScreen,
    PrayerTab.grid => HeatmapScreen,
    PrayerTab.alarms => AlarmsScreen,
    PrayerTab.settings => SettingsScreen,
  }),
  matching: _header(tab),
);

/// The opacity [finder]'s widget is drawn with, through every fade above it.
double _opacity(WidgetTester tester, Finder finder) {
  var opacity = 1.0;
  tester.element(finder).visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is Opacity) opacity *= widget.opacity;
    if (widget is FadeTransition) opacity *= widget.opacity.value;
    return true;
  });
  return opacity;
}

/// [tab]'s icon in the tab bar on screen, which mid-switch is in flight.
Icon _tabIcon(WidgetTester tester, PrayerTab tab) => tester.widget<Icon>(
  find.descendant(
    of: find
        .ancestor(
          of: find.byKey(PrayerNavigationBar.highlightKey),
          matching: find.byType(Stack),
        )
        .first,
    matching: find.byIcon(switch (tab) {
      PrayerTab.home => Icons.home_outlined,
      PrayerTab.grid => Icons.grid_view_rounded,
      PrayerTab.alarms => Icons.alarm_outlined,
      PrayerTab.settings => Icons.settings_outlined,
    }),
  ),
);

typedef _SwitchFrame = ({
  double leavingOpacity,
  double leavingTop,
  ({double opacity, double top})? arriving,
  List<double> art,
  double pill,
  Color toIcon,
});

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
      final name =
          '${from.name} to ${to.name} is fully drawn when the switch ends'
          '${reduceMotion ? ' with reduced motion' : ''}';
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
        // The page must be complete when the switch ends, with nothing left
        // loading. The first frame starts the switch's clock.
        await tester.pump();
        await tester.pump(PrayerTabRoute.duration);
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

  // The tab switch demo, in milliseconds from the tap: the artwork resizes
  // over 420 ms, the old page leaves over 140 ms, the new one fades in from
  // 110 to 370 ms and rises 10 px from 110 to 490 ms, the highlight slides
  // over 320 ms and the tab colours change over 200 ms. Reduced motion keeps
  // only the fades and colours.
  const demoCurve = Cubic(.2, .8, .2, 1);
  double progress(int ms, int start, int length) =>
      ((ms - start) / length).clamp(0.0, 1.0);
  for (final reduceMotion in [false, true]) {
    for (final (from, to) in [
      (PrayerTab.settings, PrayerTab.grid),
      (PrayerTab.home, PrayerTab.alarms),
      (PrayerTab.grid, PrayerTab.home),
    ]) {
      final mode = reduceMotion ? 'with reduced motion' : 'with motion';
      testWidgets('${from.name} to ${to.name} follows the demo $mode', (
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
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(disableAnimations: reduceMotion),
              child: child!,
            ),
            navigatorObservers: [appRouteObserver],
            home: PostLoginScreen(controller: home),
          ),
        );
        await tester.pumpAndSettle();
        await _precacheArtwork(tester);
        if (from != PrayerTab.home) {
          await _select(tester, from);
          await tester.pumpAndSettle();
        }

        final leavingTitle = _titleOn(from);
        final arrivingTitle = _titleOn(to);
        final leavingTop = tester.getRect(leavingTitle).top;
        final fromArt = tester.getRect(find.byType(ArtworkImage)).height;
        final highlight = find.byKey(PrayerNavigationBar.highlightKey);
        final fromPill = tester.getRect(highlight).left;
        final active = _tabIcon(tester, from).color!;
        final inactive = _tabIcon(tester, to).color!;

        await _select(tester, to);
        final samples = <int, _SwitchFrame>{};
        var elapsed = 0;
        for (final ms in [0, 50, 100, 130, 200, 300, 400, 450, 480]) {
          await tester.pump(Duration(milliseconds: ms - elapsed));
          elapsed = ms;
          final arriving = arrivingTitle.evaluate().isEmpty
              ? null
              : (
                  opacity: _opacity(tester, arrivingTitle),
                  top: tester.getRect(arrivingTitle).top,
                );
          samples[ms] = (
            leavingOpacity: _opacity(tester, leavingTitle),
            leavingTop: tester.getRect(leavingTitle).top,
            arriving: arriving,
            art: [
              for (final art in find.byType(ArtworkImage).evaluate())
                tester.getRect(find.byWidget(art.widget)).height,
            ],
            pill: tester.getRect(highlight).left,
            toIcon: _tabIcon(tester, to).color!,
          );
        }
        await tester.pumpAndSettle();
        final arrivingTop = tester.getRect(arrivingTitle).top;
        final toArt = tester.getRect(find.byType(ArtworkImage)).height;
        final toPill = tester.getRect(highlight).left;
        expect(toArt, isNot(closeTo(fromArt, 20)));

        for (final MapEntry(key: ms, value: frame) in samples.entries) {
          final at = 'at $ms ms';
          final leave = Curves.easeIn.transform(progress(ms, 0, 140));
          expect(frame.leavingOpacity, closeTo(1 - leave, .02), reason: at);
          expect(
            frame.leavingTop - leavingTop,
            closeTo(reduceMotion ? 0 : 10 * leave, .3),
            reason: at,
          );
          // The first frame lays the new page out offstage.
          if (ms > 0) {
            final arriving = frame.arriving!;
            expect(
              arriving.opacity,
              closeTo(Curves.easeOut.transform(progress(ms, 110, 260)), .02),
              reason: at,
            );
            final rise = demoCurve.transform(progress(ms, 110, 380));
            expect(
              arriving.top - arrivingTop,
              closeTo(reduceMotion ? 0 : 10 * (1 - rise), .3),
              reason: at,
            );
          }
          final art = reduceMotion
              ? toArt
              : ui.lerpDouble(
                  fromArt,
                  toArt,
                  demoCurve.transform(progress(ms, 0, 420)),
                )!;
          for (final height in frame.art) {
            expect(height, closeTo(art, 1), reason: at);
          }
          final pill = reduceMotion && ms > 0
              ? toPill
              : ui.lerpDouble(
                  fromPill,
                  toPill,
                  demoCurve.transform(progress(ms, 0, 320)),
                )!;
          expect(frame.pill, closeTo(pill, 1), reason: at);
          final colour = Color.lerp(
            inactive,
            active,
            Curves.ease.transform(progress(ms, 0, 200)),
          )!;
          expect(frame.toIcon.r, closeTo(colour.r, .02), reason: at);
          expect(frame.toIcon.g, closeTo(colour.g, .02), reason: at);
          expect(frame.toIcon.b, closeTo(colour.b, .02), reason: at);
        }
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

  // A scrolled Home has its artwork part way up the screen, so it cannot line
  // up with the other page's. It fades out with Home's text instead of showing
  // as a second Kaaba under the arriving page, and Home is back at the top,
  // like every other tab, the next time it shows.
  for (final tab in [PrayerTab.grid, PrayerTab.alarms]) {
    testWidgets('a scrolled Home switches cleanly to ${tab.name} and back', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(393, 700);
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
      await _precacheArtwork(tester);
      final homeHeader = _titleOn(PrayerTab.home);
      final restingTop = tester.getRect(homeHeader).top;
      ScrollPosition homeScroll() => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(PostLoginScreen, skipOffstage: false),
                  matching: find.byType(Scrollable, skipOffstage: false),
                  skipOffstage: false,
                )
                .first,
          )
          .position;
      Finder artOn(Type page) => find.descendant(
        of: find.byType(page),
        matching: find.byType(ArtworkImage),
      );

      for (var round = 0; round < 2; round++) {
        await tester.drag(
          find.byKey(const Key('home-today-heading')),
          const Offset(0, -250),
        );
        await tester.pumpAndSettle();
        expect(homeScroll().pixels, greaterThan(100), reason: 'round $round');

        await _select(tester, tab);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        final arrivingPage = tab == PrayerTab.grid
            ? HeatmapScreen
            : AlarmsScreen;
        expect(
          _opacity(tester, artOn(PostLoginScreen)),
          lessThan(.01),
          reason: 'round $round: scrolled Home art must not ghost',
        );
        final midArt = tester.getRect(artOn(arrivingPage));
        await tester.pumpAndSettle();
        expect(
          tester.getRect(artOn(arrivingPage)),
          midArt,
          reason: 'round $round: art must not resize from a scrolled page',
        );
        expect(homeScroll().pixels, 0, reason: 'round $round');

        await _select(tester, PrayerTab.home);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        final homeArt = tester.getRect(artOn(PostLoginScreen));
        final leavingArt = tester.getRect(artOn(arrivingPage));
        expect(homeArt, leavingArt, reason: 'round $round: one picture');
        await tester.pumpAndSettle();
        expect(tester.getRect(homeHeader).top, restingTop);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
