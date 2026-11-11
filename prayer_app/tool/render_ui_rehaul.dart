// Run: flutter test --no-pub tool/render_ui_rehaul.dart
// Renders actual app widgets. All example data stays inside these fixtures.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_alarm.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/alarms_screen.dart';
import 'package:prayer_app/screens/email_signup_screen.dart';
import 'package:prayer_app/screens/heatmap_screen.dart';
import 'package:prayer_app/screens/intro_screen.dart';
import 'package:prayer_app/screens/login_screen.dart';
import 'package:prayer_app/screens/onboarding_screen.dart';
import 'package:prayer_app/screens/password_recovery_screen.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/screens/signup_screen.dart';
import 'package:prayer_app/services/prayer_alarm_service.dart';
import 'package:prayer_app/state/heatmap_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

import '../test/prayer_calculation_settings_test.dart'
    show PreviewSettingsController;
import '../test/support/home_fixture.dart';

void main() {
  testWidgets('render the complete redesigned app', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      PrayerAlarmService.channel,
      (call) async => switch (call.method) {
        'reconcile' => <int>[],
        'status' => {
          'notifications': true,
          'exact': true,
          'fullScreen': true,
          'overlay': true,
          'scheduled': 35,
        },
        'debugAlarmStatus' => {'status': 'off'},
        'ringtones' => [
          {'uri': '', 'name': 'Default alarm sound'},
          {'uri': 'preview:morning', 'name': 'Morning light'},
          {'uri': 'preview:chimes', 'name': 'Soft chimes'},
          {'uri': 'preview:dawn', 'name': 'Dawn'},
        ],
        _ => null,
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        PrayerAlarmService.channel,
        null,
      ),
    );
    await tester.runAsync(() async {
      final config = File('.dart_tool/package_config.json');
      final packages =
          jsonDecode(await config.readAsString())['packages'] as List;
      final flutter = packages.firstWhere((p) => p['name'] == 'flutter');
      final root = Directory.fromUri(
        config.uri.resolve(flutter['rootUri'] as String),
      ).parent.parent.uri;
      final font = FontLoader('Roboto');
      for (final weight in ['regular', 'medium', 'bold']) {
        font.addFont(
          File.fromUri(
            root.resolve(
              'bin/cache/artifacts/material_fonts/roboto-$weight.ttf',
            ),
          ).readAsBytes().then(ByteData.sublistView),
        );
      }
      await font.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        File.fromUri(
          root.resolve(
            'bin/cache/artifacts/material_fonts/materialicons-regular.otf',
          ),
        ).readAsBytes().then(ByteData.sublistView),
      );
      await icons.load();
      for (final (family, files) in [
        ('Outfit', ['Regular', 'Medium', 'SemiBold', 'Bold']),
        ('Fraunces', ['SemiBold']),
        ('SFRounded', ['SF-Pro-Rounded-Heavy']),
      ]) {
        final app = FontLoader(family);
        for (final file in files) {
          final name = file.startsWith('SF') ? file : '$family-$file';
          app.addFont(
            File('assets/fonts/$name.ttf')
                .readAsBytes()
                .then(ByteData.sublistView),
          );
        }
        await app.load();
      }
    });

    final home = HomeFixture();
    final history = HeatmapController(
      clock: () => DateTime(2026, 10, 16),
      loadPage: (from, through) async => PrayerHistoryPage(
        hasMore: false,
        records: [
          for (var day = 0; day < 30; day++)
            for (final prayer in PrayerName.values)
              PrayerHistoryRecord(
                date: DateTime(2026, 10, 16 - day),
                prayer: prayer,
                bucket: ResponseBucket.values[(day + prayer.index) % 5],
              ),
        ],
      ),
    );
    final settings = PreviewSettingsController();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final alarms = AlarmOverview(
      preferences: [
        for (final prayer in PrayerName.values)
          PrayerAlarmConfig(
            prayer: prayer,
            offset: prayer == PrayerName.fajr ? 10 : 0,
          ),
      ],
      upcoming: [
        for (var day = 0; day < 7; day++)
          for (final (index, time) in [
            (5, 3),
            (14, 12),
            (16, 20),
            (18, 3),
            (20, 0),
          ].indexed)
            UpcomingPrayerAlarm(
              prayer: PrayerName.values[index],
              date: historyDateKey(tomorrow.add(Duration(days: day))),
              prayerTime: tomorrow.add(
                Duration(days: day, hours: time.$1, minutes: time.$2),
              ),
              due: tomorrow.add(
                Duration(
                  days: day,
                  hours: time.$1,
                  minutes: time.$2 + (index == 0 ? 10 : 0),
                ),
              ),
              sunrise: index == 0
                  ? tomorrow.add(Duration(days: day, hours: 6, minutes: 12))
                  : null,
              end: index == 0
                  ? tomorrow.add(Duration(days: day, hours: 6, minutes: 12))
                  : null,
              scheduled: true,
            ),
      ],
    );
    String formatTime(DateTime time) =>
        '${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')} ${time.hour < 12 ? 'AM' : 'PM'}';
    addTearDown(home.dispose);
    addTearDown(history.dispose);
    addTearDown(settings.dispose);
    final boundary = GlobalKey();

    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: name);
      await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final output = File('build/ui_rehaul/$name.png');
        await output.parent.create(recursive: true);
        await output.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    for (final entry in <String, Widget>{
      'welcome': const IntroScreen(),
      for (var page = 0; page < 3; page++)
        'onboarding_${page + 1}': OnboardingScreen(
          page: page,
          onCompleted: () async {},
        ),
      'signup': const SignupScreen(),
      'login': const LoginScreen(),
      'email_signup': const EmailSignupScreen(),
      'password_reset': const PasswordRecoveryScreen(),
      'new_password': const PasswordRecoveryScreen(updatePassword: true),
      'today': PostLoginScreen(controller: home),
      'history': HeatmapScreen(controller: history),
      'settings': SettingsScreen(controller: settings),
      'alarms': AlarmsScreen(load: () async => alarms, save: (_) async {}),
      'alarm_editor': PrayerAlarmEditor(
        config: alarms.preferences.first,
        next: alarms.upcoming.first,
        formatTime: formatTime,
        save: (_) async {},
      ),
    }.entries) {
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: PrayerTheme.dark,
            home: entry.value,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).first);
      await tester.runAsync(() async {
        for (final scene in ['daytime', 'evening', 'night']) {
          await precacheImage(
            AssetImage('Images/kaaba_palms-$scene.png'),
            context,
          );
        }
        for (final scene in ['dawn', 'daytime', 'evening', 'night']) {
          await precacheImage(
            AssetImage('Images/homepage-$scene.png'),
            context,
          );
        }
      });
      await capture(entry.key);
      if (entry.key == 'alarms') {
        await tester.scrollUntilVisible(find.byTooltip('Edit Asr alarm'), 240);
        await capture('alarm_daily');
      }
      if (entry.key == 'alarm_editor') {
        await tester.tap(find.text('Change alarm time'));
        await capture('alarm_time_picker');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Ringtone'), 200);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ringtone'));
        await tester.pumpAndSettle();
        expect(find.text('Find your sound'), findsOneWidget);
        await capture('alarm_ringtone');
      }
      final scrollTo = switch (entry.key) {
        'today' => find.byKey(const Key('prayer-time-button-isha')),
        'history' => find.byKey(const Key('missed-bar-isha')),
        'settings' => find.byKey(const Key('settings-logout')),
        'alarms' => find.text('Upcoming alarms'),
        _ => null,
      };
      if (scrollTo != null) {
        if (entry.key == 'alarms') {
          await tester.scrollUntilVisible(scrollTo, 300);
        } else {
          await tester.ensureVisible(scrollTo);
        }
        await capture('${entry.key}_detail');
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
