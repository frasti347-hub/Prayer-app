// Run: flutter test --no-pub tool/render_ui_rehaul.dart
// Renders actual app widgets. All example data stays inside these fixtures.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/email_signup_screen.dart';
import 'package:prayer_app/screens/heatmap_screen.dart';
import 'package:prayer_app/screens/intro_screen.dart';
import 'package:prayer_app/screens/login_screen.dart';
import 'package:prayer_app/screens/onboarding_screen.dart';
import 'package:prayer_app/screens/password_recovery_screen.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/screens/signup_screen.dart';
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
      });
      await capture(entry.key);
      final scrollTo = switch (entry.key) {
        'today' => find.byKey(const Key('prayer-time-button-isha')),
        'history' => find.byKey(const Key('missed-bar-isha')),
        'settings' => find.byKey(const Key('settings-logout')),
        _ => null,
      };
      if (scrollTo != null) {
        await tester.ensureVisible(scrollTo);
        await capture('${entry.key}_detail');
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
