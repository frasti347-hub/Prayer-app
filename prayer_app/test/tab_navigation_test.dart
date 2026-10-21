import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/services/app_route_observer.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:prayer_app/widgets/prayer_navigation_bar.dart';

import 'support/home_fixture.dart';

Finder _header(PrayerTab tab) => switch (tab) {
  PrayerTab.home => find.byKey(const Key('next-prayer-name')),
  PrayerTab.grid => find.text('DAILY RECORD'),
  PrayerTab.alarms => find.text('Prayer alarms'),
  PrayerTab.settings => find.text('Settings').first,
};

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

void main() {
  for (final from in PrayerTab.values) {
    for (final to in PrayerTab.values.where((tab) => tab != from)) {
      testWidgets('${from.name} to ${to.name} is fully drawn in one frame', (
        tester,
      ) async {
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
              navigatorObservers: [appRouteObserver],
              home: PostLoginScreen(controller: home),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (from != PrayerTab.home) {
          await _select(tester, from);
          await tester.pumpAndSettle();
        }

        await _select(tester, to);
        await tester.pump(const Duration(milliseconds: 16));
        final firstFrame = await _pixels(tester, capture);
        await tester.pumpAndSettle();
        final settledFrame = await _pixels(tester, capture);
        final bounds = tester.getRect(_header(to));
        final width = tester.getSize(find.byKey(capture)).width.toInt();
        expect(
          _crop(firstFrame, bounds, width),
          orderedEquals(_crop(settledFrame, bounds, width)),
          reason:
              'The destination heading must already have its final visible '
              'position and opacity after the first frame.',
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
}
