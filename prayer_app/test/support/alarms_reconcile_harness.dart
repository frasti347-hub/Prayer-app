import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/database_helper.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
import 'package:prayer_app/screens/alarms_screen.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:prayer_app/services/prayer_schedule_service.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens the real Android Alarms screen against the app's singleton schedule
/// service and database. Those singletons outlive a test's fake-async zone,
/// so each scenario must run in its own test file (its own isolate).
void testAlarmsScreenReconcilesOnce(
  String description, {
  PrayerCalculationSettings? savedLocation,
}) {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  const geolocators = [
    MethodChannel('flutter.baseflow.com/geolocator'),
    MethodChannel('flutter.baseflow.com/geolocator_android'),
  ];
  testWidgets(description, (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var reconciles = 0;
    // Alarms shows the saved overview first, then the reconciled one.
    var overviews = 0;
    messenger.setMockMethodCallHandler(PrayerAlarmService.channel, (
      call,
    ) async {
      if (call.method == 'reconcile') {
        reconciles++;
        return <int>[];
      }
      if (call.method == 'overview') {
        overviews++;
        final due = DateTime.now().add(const Duration(hours: 1));
        return <String, Object?>{
          'upcoming': [
            {
              'prayer': 'Fajr',
              'date': '2026-11-10',
              'due': due.millisecondsSinceEpoch,
              'prayerTime': due.millisecondsSinceEpoch,
              'scheduled': true,
            },
          ],
        };
      }
      return null;
    });
    for (final channel in geolocators) {
      messenger.setMockMethodCallHandler(
        channel,
        (call) async =>
            call.method == 'isLocationServiceEnabled' ? false : null,
      );
    }
    PrayerScheduleService.instance.onSchedulesChanged = () async {
      await PrayerAlarmService.instance.reconcile();
    };
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      PrayerScheduleService.instance.onSchedulesChanged = null;
      messenger.setMockMethodCallHandler(PrayerAlarmService.channel, null);
      for (final channel in geolocators) {
        messenger.setMockMethodCallHandler(channel, null);
      }
    });

    final databases = Directory.systemTemp.createTempSync('prayer_alarms_');
    addTearDown(() => databases.deleteSync(recursive: true));
    await tester.runAsync(() async {
      await databaseFactoryFfi.setDatabasesPath(databases.path);
      if (savedLocation != null) {
        await DatabaseHelper.instance.saveCalculationSettings(savedLocation);
      }
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(
      MaterialApp(theme: PrayerTheme.dark, home: const AlarmsScreen()),
    );
    for (var i = 0; i < 400 && overviews < 2; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(overviews, 2, reason: 'Alarms reloads its overview once reconciled');
    await tester.pump();
    expect(find.text('NEXT ALARM'), findsOneWidget);
    expect(find.text('Scheduled'), findsOneWidget);
    expect(find.textContaining('Could not load alarms'), findsNothing);
    expect(reconciles, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
    await tester.runAsync(DatabaseHelper.instance.close);
  });
}
