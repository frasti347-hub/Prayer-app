import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/home_artwork.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/screens/alarms_screen.dart';
import 'package:prayer_app/services/app_route_observer.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:prayer_app/state/home_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:prayer_app/theme/home_palette.dart';
import 'package:prayer_app/theme/prayer_response_colors.dart';
import 'package:prayer_app/widgets/prayer_sky_hero.dart';
import 'package:prayer_app/widgets/prayer_navigation_bar.dart';

import 'support/home_fixture.dart';

class CachedHomeController extends HomeController {
  CachedHomeController({required super.clock});

  @override
  Future<void> refresh({bool updateLocation = false}) async {}
}

class SavedAlarmHomeController extends HomeController {
  SavedAlarmHomeController() : super(clock: () => DateTime(2026, 10, 20, 4));

  DateTime saved = DateTime(2026, 10, 20, 5, 16);
  int refreshes = 0;

  @override
  Future<void> refresh({bool updateLocation = false}) async {
    refreshes++;
    today = [
      HomePrayer(
        name: PrayerName.fajr,
        effectiveTime: DateTime(2026, 10, 20, 5, 16),
        nextAlarmAt: saved,
      ),
    ];
    tick();
    notifyListeners();
  }
}

class BlockedAlarmHomeController extends HomeController {
  BlockedAlarmHomeController(this.blocked)
    : super(clock: () => DateTime(2026, 10, 8, 17));

  Set<AlarmAccess> blocked;
  int refreshes = 0;

  @override
  Set<AlarmAccess> get blockedAlarmAccess => blocked;

  int rechecks = 0;

  @override
  Future<void> refresh({bool updateLocation = false}) async => refreshes++;

  @override
  Future<void> recheckAlarmAccess() async => rechecks++;
}

void main() {
  group('alarm access notice', () {
    Future<BlockedAlarmHomeController> pumpHome(
      WidgetTester tester,
      Set<AlarmAccess> blocked, {
      Future<void> Function(Set<AlarmAccess>)? fix,
    }) async {
      final controller = BlockedAlarmHomeController(blocked);
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PostLoginScreen(
            controller: controller,
            fixAlarmAccess: fix ?? (_) async {},
          ),
        ),
      );
      await tester.pump();
      return controller;
    }

    for (final (blocked, body, button) in [
      (
        {AlarmAccess.notifications},
        "Prayer alarms can't ring. Notifications are off for PrayerApp.",
        'Allow notifications',
      ),
      (
        {AlarmAccess.exactAlarms},
        "Prayer alarms can't ring. Exact alarms are off for PrayerApp.",
        'Allow exact alarms',
      ),
      (
        {AlarmAccess.notifications, AlarmAccess.exactAlarms},
        "Prayer alarms can't ring. Notifications and exact alarms are off for PrayerApp.",
        'Review permissions',
      ),
    ]) {
      testWidgets('names ${blocked.map((a) => a.name).join(' and ')}', (
        tester,
      ) async {
        await pumpHome(tester, blocked);
        expect(find.text(body), findsOneWidget);
        expect(find.text(button), findsOneWidget);
      });
    }

    testWidgets('tapping the action runs fix with the missing set and '
        'rechecks access', (tester) async {
      Set<AlarmAccess>? fixed;
      final controller = await pumpHome(tester, {
        AlarmAccess.exactAlarms,
      }, fix: (missing) async => fixed = missing);
      await tester.tap(find.text('Allow exact alarms'));
      await tester.pump();
      expect(fixed, {AlarmAccess.exactAlarms});
      expect(controller.rechecks, 1);
    });

    testWidgets('a failed Android call says so on the notice', (tester) async {
      await pumpHome(tester, {
        AlarmAccess.notifications,
      }, fix: (_) async => throw Exception('no activity'));
      await tester.tap(find.text('Allow notifications'));
      await tester.pump();
      expect(find.text('Could not open Android settings.'), findsOneWidget);
    });

    testWidgets('an old error clears when the missing access changes', (
      tester,
    ) async {
      final controller = await pumpHome(tester, {
        AlarmAccess.exactAlarms,
      }, fix: (_) async => throw Exception('no settings page'));
      await tester.tap(find.text('Allow exact alarms'));
      await tester.pump();
      expect(find.text('Could not open Android settings.'), findsOneWidget);
      controller.blocked = {AlarmAccess.notifications};
      controller.notifyListeners();
      await tester.pump();
      expect(find.text('Allow notifications'), findsOneWidget);
      expect(find.text('Could not open Android settings.'), findsNothing);
    });

    testWidgets('resuming the app rechecks alarm access', (tester) async {
      final controller = await pumpHome(tester, {AlarmAccess.notifications});
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(controller.rechecks, 1);
    });

    testWidgets('no notice when nothing is blocked', (tester) async {
      await pumpHome(tester, const {});
      expect(find.textContaining("Prayer alarms can't ring"), findsNothing);
    });

    testWidgets('the notice fits 3.2x text', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 3.2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpHome(tester, {
        AlarmAccess.notifications,
        AlarmAccess.exactAlarms,
      });
      await tester.scrollUntilVisible(
        find.text('Review permissions'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
    'artwork, text and navigation change together at prayer boundaries',
    (tester) async {
      var now = DateTime(2026, 10, 8, 5, 2, 59);
      final controller = CachedHomeController(clock: () => now);
      controller.today = [
        HomePrayer(
          name: PrayerName.fajr,
          effectiveTime: DateTime(2026, 10, 8, 5, 3),
        ),
        HomePrayer(
          name: PrayerName.asr,
          effectiveTime: DateTime(2026, 10, 8, 16, 20),
        ),
        HomePrayer(
          name: PrayerName.isha,
          effectiveTime: DateTime(2026, 10, 8, 20),
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PostLoginScreen(controller: controller),
        ),
      );
      for (final (time, artwork) in [
        (DateTime(2026, 10, 8, 5, 2, 59), HomeArtwork.night),
        (DateTime(2026, 10, 8, 5, 3), HomeArtwork.daytime),
        (DateTime(2026, 10, 8, 16, 19, 59), HomeArtwork.daytime),
        (DateTime(2026, 10, 8, 16, 20), HomeArtwork.evening),
        (DateTime(2026, 10, 8, 19, 59, 59), HomeArtwork.evening),
        (DateTime(2026, 10, 8, 20), HomeArtwork.night),
        (DateTime(2026, 10, 9), HomeArtwork.night),
      ]) {
        now = time;
        await tester.pump(const Duration(seconds: 1));
        final palette = HomePalette.forAsset(artwork.asset);
        final image = tester.widget<Image>(
          find.byKey(const Key('home-artwork')),
        );
        expect((image.image as AssetImage).assetName, artwork.asset);
        final nav = find.byType(PrayerNavigationBar);
        expect(
          Theme.of(tester.element(nav)).scaffoldBackgroundColor,
          palette.background,
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('home-today-heading')))
              .style
              ?.color,
          palette.text,
        );
        expect(
          tester
              .widget<Text>(
                find.descendant(of: nav, matching: find.text('Today')),
              )
              .style
              ?.color,
          palette.accent,
        );
        expect(
          tester
              .widget<Text>(
                find.descendant(of: nav, matching: find.text('History')),
              )
              .style
              ?.color,
          palette.secondary,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'an explicit sky override also selects its matching home palette',
    (tester) async {
      final controller = HomeFixture()..setTime(DateTime(2026, 10, 8, 12));
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PostLoginScreen(
            controller: controller,
            skyAssetForTime: (_) => HomeArtwork.night.asset,
          ),
        ),
      );
      expect(
        Theme.of(tester.element(find.byType(PrayerNavigationBar)))
            .scaffoldBackgroundColor,
        HomePalette.night.background,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets('the other tabs share the homepage palette', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final controller = HomeFixture()..setTime(DateTime(2026, 10, 8, 12));
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    for (final icon in [
      Icons.grid_view_rounded,
      Icons.alarm_outlined,
      Icons.settings_outlined,
    ]) {
      await tester.tap(find.byIcon(icon));
      await tester.pumpAndSettle();
      final theme = Theme.of(
        tester.element(find.byType(PrayerNavigationBar).last),
      );
      expect(theme.extension<HomePalette>(), HomePalette.daytime);
      expect(theme.scaffoldBackgroundColor, HomePalette.daytime.background);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a missed Fajr row displays its newly configured 5:20 time', (
    tester,
  ) async {
    final controller = CachedHomeController(
      clock: () => DateTime(2026, 10, 20, 17),
    );
    controller.today = [
      HomePrayer(
        name: PrayerName.fajr,
        effectiveTime: DateTime(2026, 10, 20, 5, 16),
        configuredAlarmTime: DateTime(2026, 10, 20, 5, 20),
        status: PrayerStatus.missed,
        responseBucket: ResponseBucket.red,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('prayer-time-button-fajr'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: row, matching: find.text('5:20 AM')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('Missed')),
      findsOneWidget,
    );
    expect(controller.nextPrayer, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('a prayer that passed with its alarm off says the alarm was '
      'not set instead of missed', (tester) async {
    final controller = CachedHomeController(
      clock: () => DateTime(2026, 10, 20, 17),
    );
    controller.today = [
      HomePrayer(
        name: PrayerName.fajr,
        effectiveTime: DateTime(2026, 10, 20, 5, 16),
        status: PrayerStatus.missed,
        responseBucket: ResponseBucket.alarmOff,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('prayer-time-button-fajr'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: row, matching: find.text('Alarm not set')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('Missed')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('home header and countdown show Fajr at its custom 5:20 time', (
    tester,
  ) async {
    final controller = SavedAlarmHomeController()
      ..saved = DateTime(2026, 10, 20, 5, 20);
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('next-prayer-time'))).data,
      '5:20',
    );
    expect(find.text('in 1h 20m'), findsOneWidget);
    final row = find.byKey(const Key('prayer-time-button-fajr'));
    expect(
      find.descendant(of: row, matching: find.text('5:20 AM')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  for (final throughHistory in [false, true]) {
    testWidgets(
      'returning home reloads saved alarms (history: $throughHistory)',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final controller = SavedAlarmHomeController();
        await tester.pumpWidget(
          MaterialApp(
            theme: PrayerTheme.dark,
            navigatorObservers: [appRouteObserver],
            home: PostLoginScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        if (throughHistory) {
          await tester.tap(find.byIcon(Icons.grid_view_rounded));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byIcon(Icons.alarm_outlined));
        await tester.pumpAndSettle();
        final before = controller.refreshes;
        controller.saved = DateTime(2026, 10, 20, 5, 20);
        await tester.tap(find.byIcon(Icons.home_outlined));
        await tester.pumpAndSettle();
        expect(controller.refreshes, greaterThan(before));
        final row = find.byKey(const Key('prayer-time-button-fajr'));
        expect(
          find.descendant(of: row, matching: find.text('5:20 AM')),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets('home reloads after Alarms replaces its route with Settings', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final controller = SavedAlarmHomeController();
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        navigatorObservers: [appRouteObserver],
        home: PostLoginScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.alarm_outlined));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(PrayerNavigationBar),
        matching: find.byIcon(Icons.settings_outlined),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tester.tap(find.byIcon(Icons.alarm_outlined).last);
    await tester.pumpAndSettle();
    expect(find.byType(AlarmsScreen), findsOneWidget);
    final before = controller.refreshes;
    controller.saved = DateTime(2026, 10, 20, 5, 20);
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    expect(controller.refreshes, greaterThan(before));
    expect(
      tester.widget<Text>(find.byKey(const Key('next-prayer-time'))).data,
      '5:20',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('tomorrow label follows an alarm delayed across midnight', (
    tester,
  ) async {
    final controller = CachedHomeController(
      clock: () => DateTime(2026, 10, 20, 23, 55),
    );
    controller.today = [
      HomePrayer(
        name: PrayerName.isha,
        effectiveTime: DateTime(2026, 10, 20, 23, 50),
        nextAlarmAt: DateTime(2026, 10, 21, 0, 10),
      ),
    ];
    controller.tick();
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('next-prayer-time'))).data,
      '12:10',
    );
    expect(find.text('Tomorrow · in 15m'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('next prayer advances while schedule refresh is unavailable', (
    tester,
  ) async {
    var now = DateTime(2026, 10, 8, 13, 59, 59);
    final controller = CachedHomeController(clock: () => now);
    controller.today = [
      HomePrayer(
        name: PrayerName.dhuhr,
        effectiveTime: DateTime(2026, 10, 8, 14),
      ),
      HomePrayer(
        name: PrayerName.asr,
        effectiveTime: DateTime(2026, 10, 8, 16),
      ),
    ];
    controller.nextPrayer = controller.today.first;
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(controller: controller),
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('next-prayer-name'))).data,
      'Dhuhr',
    );
    now = DateTime(2026, 10, 8, 14, 0, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(
      tester.widget<Text>(find.byKey(const Key('next-prayer-name'))).data,
      'Asr',
    );
    expect(controller.now, now);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('the sun follows clock updates and becomes a moon after sunset', (
    tester,
  ) async {
    final controller = HomeFixture();
    controller.setTime(DateTime(2026, 10, 8, 9));
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PostLoginScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    SkyPathPainter painter() =>
        tester
                .widget<CustomPaint>(find.byKey(const Key('home-sky-path')))
                .painter!
            as SkyPathPainter;
    expect(painter().isNight, isFalse);
    expect(painter().progress, .25);
    controller.setTime(DateTime(2026, 10, 8, 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(painter().progress, greaterThan(.25));
    expect(painter().progress, lessThan(.5));
    await tester.pumpAndSettle();
    expect(painter().progress, .5);
    controller.setTime(DateTime(2026, 10, 8, 21));
    await tester.pumpAndSettle();
    expect(painter().isNight, isTrue);
    expect(painter().progress, .25);
    expect(find.text('26 Rabi al-Thani 1448'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
    'reduced motion updates the sky immediately and preserves the countdown',
    (tester) async {
      final controller = HomeFixture();
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: PostLoginScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      controller.setTime(DateTime(2026, 10, 8, 12));
      await tester.pumpAndSettle();
      final painter =
          tester
                  .widget<CustomPaint>(find.byKey(const Key('home-sky-path')))
                  .painter!
              as SkyPathPainter;
      expect(painter.progress, .5);
      expect(find.text('in 6h 3m'), findsOneWidget);
      controller.setTime(DateTime(2026, 10, 8, 18, 2, 30));
      await tester.pumpAndSettle();
      expect(find.text('in 1m'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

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

  testWidgets(
    'home shows next prayer, period, countdown and recorded outcomes',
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
      expect(find.byKey(const Key('home-today-heading')), findsOneWidget);
      expect(find.text('Isha'), findsOneWidget);
      expect(find.text('PM'), findsOneWidget);
      expect(find.text('in 1h 3m'), findsOneWidget);
      expect(find.text('2 of 5 prayed'), findsOneWidget);
      expect(find.text('Next'), findsNWidgets(2));
      expect(find.text('Prayed'), findsNWidgets(2));
      for (final prayer in PrayerName.values) {
        expect(
          find.byKey(Key('prayer-time-button-${prayer.name}')),
          findsOneWidget,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'tally and arrow use the grid colors for elapsed uncompleted prayers',
    (tester) async {
      final controller = HomeFixture();
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PostLoginScreen(controller: controller),
        ),
      );
      final green = PrayerResponseColors.forBucket(ResponseBucket.brightGreen)!;
      final yellowGreen = PrayerResponseColors.forBucket(
        ResponseBucket.yellowGreen,
      )!;
      final yellow = PrayerResponseColors.forBucket(ResponseBucket.yellow)!;
      final colors = [
        green,
        PrayerResponseColors.forBucket(ResponseBucket.greenYellow)!,
        yellowGreen,
        Color.lerp(yellowGreen, yellow, .5)!,
        yellow,
        PrayerResponseColors.forBucket(ResponseBucket.red)!,
      ];
      for (var uncompleted = 0; uncompleted <= 5; uncompleted++) {
        controller.today = [
          for (final prayer in PrayerName.values)
            HomePrayer(
              name: prayer,
              effectiveTime: controller.now.subtract(const Duration(hours: 1)),
              status: prayer.index < uncompleted
                  ? PrayerStatus.pending
                  : PrayerStatus.confirmed,
            ),
        ];
        controller.setTime(controller.now);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.text('${5 - uncompleted} of 5 prayed'))
              .style
              ?.color,
          colors[uncompleted],
        );
        expect(
          tester.widget<Icon>(find.byKey(const Key('home-grid-arrow'))).color,
          colors[uncompleted],
        );
      }
      // Future and unknown times do not reduce the current day's standing.
      controller.today = [
        HomePrayer(
          name: PrayerName.fajr,
          effectiveTime: controller.now,
          status: PrayerStatus.confirmed,
        ),
        HomePrayer(
          name: PrayerName.dhuhr,
          effectiveTime: controller.now.add(const Duration(hours: 1)),
        ),
        const HomePrayer(name: PrayerName.asr),
      ];
      controller.setTime(controller.now);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('1 of 5 prayed')).style?.color,
        green,
      );
      controller.setTime(DateTime(2026, 10, 8));
      await tester.pumpAndSettle();
      final headingContext = tester.element(
        find.byKey(const Key('home-today-heading')),
      );
      expect(
        tester.widget<Text>(find.text('0 of 5 prayed')).style?.color,
        HomePalette.of(headingContext).accent,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'the prayed tally link and grid icon share the grid destination',
    (tester) async {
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
      await tester.ensureVisible(find.byKey(const Key('home-grid-region')));
      await tester.tapAt(
        tester.getCenter(find.byKey(const Key('home-grid-arrow'))),
      );
      expect(gridVisits, 1);
      await tester.tap(find.text('2 of 5 prayed'));
      expect(gridVisits, 2);
      // The whole link opens history, edges included, as a 48 px touch target.
      final region = tester.getRect(find.byKey(const Key('home-grid-region')));
      expect(region.height, greaterThanOrEqualTo(48));
      await tester.tapAt(region.centerLeft + const Offset(4, 0));
      expect(gridVisits, 3);
      await tester.tapAt(region.topCenter + const Offset(0, 4));
      expect(gridVisits, 4);
      await tester.tapAt(region.bottomCenter - const Offset(0, 4));
      expect(gridVisits, 5);
      await tester.tap(find.byIcon(Icons.grid_view_rounded));
      expect(gridVisits, 6);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
}
