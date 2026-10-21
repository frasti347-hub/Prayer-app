import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/services/alarm_background.dart';
import 'package:prayer_app/services/app_route_observer.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:prayer_app/services/prayer_schedule_service.dart';
import 'package:prayer_app/state/home_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:prayer_app/widgets/prayer_navigation_bar.dart';
import 'package:sqflite/sqflite.dart';

enum _Destination {
  home(PrayerTab.home, 'Home'),
  alarms(PrayerTab.alarms, 'Alarms'),
  settings(PrayerTab.settings, 'Settings');

  const _Destination(this.tab, this.label);
  final PrayerTab tab;
  final String label;

  bool ready(WidgetTester tester, HomeController home) => switch (this) {
    _Destination.home =>
      !home.isLoading &&
          home.loadError == null &&
          home.today.length == 5 &&
          home.today.every((prayer) => prayer.effectiveTime != null) &&
          find
              .byType(RawImage)
              .evaluate()
              .any((element) => (element.widget as RawImage).image != null),
    _Destination.alarms =>
      find.text('NEXT ALARM').evaluate().isNotEmpty &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty,
    _Destination.settings =>
      find.text('Asia/Karachi').evaluate().isNotEmpty &&
          find.text('Checking reminders...').evaluate().isEmpty &&
          find
              .text('Could not check reminders. Tap to retry.')
              .evaluate()
              .isEmpty,
  };
}

class _SwitchSample {
  const _SwitchSample({
    required this.phase,
    required this.cycle,
    required this.destination,
    required this.contentReadyMs,
    required this.settledMs,
  });

  final String phase;
  final int cycle;
  final _Destination destination;
  final double contentReadyMs;
  final double settledMs;

  Map<String, Object> toJson() => {
    'phase': phase,
    'cycle': cycle,
    'destination': destination.name,
    'selected_destination': destination.tab.name,
    'content_ready_ms': contentReadyMs,
    'settled_ms': settledMs,
  };
}

Future<void> _awaitDestination(
  WidgetTester tester,
  _Destination destination,
  HomeController home,
) async {
  final timeout = Stopwatch()..start();
  while (true) {
    final bars = tester.widgetList<PrayerNavigationBar>(
      find.byType(PrayerNavigationBar),
    );
    if (bars.length == 1 &&
        bars.single.activeTab == destination.tab &&
        destination.ready(tester, home)) {
      final render = tester.renderObject(find.byType(PrayerNavigationBar));
      expect(render.attached, isTrue);
      return;
    }
    expect(tester.takeException(), isNull);
    if (timeout.elapsed > const Duration(seconds: 45)) {
      fail(
        '${destination.name} did not draw loaded content within 45 seconds.',
      );
    }
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Map<String, Object?> _distribution(Iterable<num> values) {
  final sorted = values.map((value) => value.toDouble()).toList()..sort();
  if (sorted.isEmpty) return {'count': 0};
  return {
    'count': sorted.length,
    'min': sorted.first,
    'median': sorted[sorted.length ~/ 2],
    'p90': sorted[(math.max(0, (sorted.length * .9).ceil() - 1))],
    'max': sorted.last,
  };
}

Map<String, Object?> _frameDistribution(Map<String, dynamic> summary) {
  Map<String, Object?> frames(String key) {
    final micros = (summary[key] as List).cast<num>();
    return {
      ..._distribution(micros.map((value) => value / 1000)),
      'over_16_67_ms': micros.where((value) => value > 16670).length,
    };
  }

  return {
    'build_ms': frames('frame_build_times'),
    'raster_ms': frames('frame_rasterizer_times'),
  };
}

@pragma('vm:entry-point')
Future<void> alarmBackgroundMain() => runAlarmBackground();

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android profile navigation with real SQLite and native services',
    (tester) async {
      expect(Platform.isAndroid, isTrue);
      expect(kProfileMode, isTrue, reason: 'Run flutter drive --profile.');
      final samples = <_SwitchSample>[];
      final report = <String, dynamic>{
        'schema_version': 1,
        'status': 'running',
        'started_utc': DateTime.now().toUtc().toIso8601String(),
        'mode': 'profile',
        'platform': 'android',
        'warm_cycles': 5,
        'poll_interval_ms': 16,
        'frame_budget_ms': 16.67,
        'cold_definition': 'First widget mount and first visit to each destination in this process. SQLite and schedule preparation happen before timing.',
        'elapsed_definition': 'In-app stopwatch from tester tap until loaded destination content, then until all scheduled Flutter animations settle. Includes tester overhead and 16 ms readiness polling.',
        'external_boundaries': 'Authentication and hosted backend are not initialized. Native Android services, SQLite, schedules, image assets and theme are real.',
        'switches': <Map<String, Object>>[],
      };
      binding.reportData = {'navigation': report};
      final storagePath = await getDatabasesPath();
      expect(
        storagePath.split('/'),
        contains('com.example.prayer_app.navigation_benchmark'),
        reason: 'The benchmark must use its isolated Android package.',
      );
      report['storage_path'] = storagePath;
      final database = DatabaseHelper.instance;
      final schedules = PrayerScheduleService.instance;
      final alarms = PrayerAlarmService.instance;
      await database.database;
      await alarms.syncUser();
      await alarms.flush();
      schedules.beforeScheduleChange = alarms.flush;
      schedules.onSchedulesChanged = () async {
        await alarms.reconcile();
      };
      final location = PrayerCalculationSettings(
        latitude: 24.8607,
        longitude: 67.0011,
        timeZone: 'Asia/Karachi',
        method: PrayerCalculationMethod.karachi,
        madhab: PrayerMadhab.hanafi,
      );
      await schedules.buildSchedules(DateTime.now(), location);
      final home = HomeController(
        scheduleService: schedules,
        loadAlarmPreferences: alarms.preferences,
      );
      addTearDown(home.dispose);
      final semantics = tester.ensureSemantics();
      try {
        Future<void> cycle(String phase, int index) async {
          for (final destination in [
            _Destination.alarms,
            _Destination.settings,
            _Destination.home,
          ]) {
            final timer = Stopwatch()..start();
            await tester.tap(find.bySemanticsLabel(destination.label));
            await tester.pump();
            await _awaitDestination(tester, destination, home);
            final readyMs = timer.elapsedMicroseconds / 1000;
            await tester.pumpAndSettle(
              const Duration(milliseconds: 16),
              EnginePhase.sendSemanticsUpdate,
              const Duration(seconds: 10),
            );
            timer.stop();
            expect(tester.takeException(), isNull);
            expect(
              tester
                  .widget<PrayerNavigationBar>(find.byType(PrayerNavigationBar))
                  .activeTab,
              destination.tab,
            );
            samples.add(
              _SwitchSample(
                phase: phase,
                cycle: index,
                destination: destination,
                contentReadyMs: readyMs,
                settledMs: timer.elapsedMicroseconds / 1000,
              ),
            );
            report['switches'] = samples
                .map((sample) => sample.toJson())
                .toList();
            await tester.pump(const Duration(milliseconds: 120));
          }
        }

        await binding.watchPerformance(() async {
          final startup = Stopwatch()..start();
          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: PrayerTheme.dark,
              navigatorObservers: [appRouteObserver],
              home: PostLoginScreen(controller: home),
            ),
          );
          await _awaitDestination(tester, _Destination.home, home);
          await tester.pumpAndSettle(const Duration(milliseconds: 16));
          report['initial_home_loaded_ms'] = startup.elapsedMicroseconds / 1000;
          await cycle('cold', 0);
        }, reportKey: 'cold_performance');
        await binding.watchPerformance(() async {
          for (var index = 1; index <= 5; index++) {
            await cycle('warm', index);
          }
        }, reportKey: 'warm_performance');

        expect(samples.length, 18);
        expect(tester.takeException(), isNull);
        final saved = await database.getCalculationSettings();
        expect(saved?.timeZone, 'Asia/Karachi');
        final overview = await alarms.overview();
        expect(overview.preferences.length, 5);
        report['native_alarm_preferences'] = overview.preferences.length;
        report['native_upcoming_alarms'] = overview.upcoming.length;
        report['location_error'] = schedules.locationError?.toString();
        report['frames'] = {
          for (final phase in ['cold', 'warm'])
            phase: _frameDistribution(
              binding.reportData!['${phase}_performance']
                  as Map<String, dynamic>,
            ),
        };
        report['warm_switch_ms'] = {
          for (final destination in _Destination.values)
            destination.name: _distribution(
              samples
                  .where(
                    (sample) =>
                        sample.phase == 'warm' &&
                        sample.destination == destination,
                  )
                  .map((sample) => sample.settledMs),
            ),
        };
        report['exceptions'] = 0;
        report['status'] = 'passed';
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
      }
    },
  );
}
