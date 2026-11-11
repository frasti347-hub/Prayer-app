import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/screens/app_permissions_screen.dart';
import 'package:prayer_app/screens/heatmap_screen.dart';
import 'package:prayer_app/screens/intro_screen.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/state/settings_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

import 'support/home_fixture.dart';

void main() {
  const channel = MethodChannel('prayer_app/device_settings');
  final opened = <String>[];
  setUp(() {
    opened.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getStatus') {
            return {
              'notifications': false,
              'exactAlarms': true,
              'fullScreenAlarms': false,
              'batteryOptimisation': false,
              'locationServices': true,
              'alarmVolume': 75,
              'dateTime': 'Asia/Karachi',
              'version': '1.0.0',
            };
          }
          opened.add((call.arguments as Map)['setting'] as String);
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets(
    'settings opens from both screens and taskbar returns to the right screen',
    (tester) async {
      final home = HomeFixture();
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PostLoginScreen(controller: home),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(opened, isEmpty);
      await tester.tap(find.byIcon(Icons.home_outlined));
      await tester.pumpAndSettle();
      expect(find.byType(PostLoginScreen), findsOneWidget);
      await tester.tap(find.byIcon(Icons.grid_view_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tester.tap(find.byIcon(Icons.grid_view_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(HeatmapScreen), findsOneWidget);
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.home_outlined));
      await tester.pumpAndSettle();
      expect(find.byType(PostLoginScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      home.dispose();
    },
  );

  testWidgets(
    'App permissions lists each permission and opens its Android setting',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: PrayerTheme.dark, home: const SettingsScreen()),
      );
      await tester.pumpAndSettle();
      // Settings shows one row for every permission, with how many are off.
      expect(find.byKey(const Key('setting-notifications')), findsNothing);
      final permissions = find.byKey(const Key('open-app-permissions'));
      await tester.ensureVisible(permissions);
      expect(
        find.descendant(
          of: permissions,
          matching: find.text('3 permissions are off'),
        ),
        findsOneWidget,
      );
      await tester.tap(permissions);
      await tester.pumpAndSettle();
      expect(find.byType(AppPermissionsScreen), findsOneWidget);
      expect(find.textContaining('Not allowed'), findsWidgets);
      expect(opened, isEmpty);
      final notifications = find.byKey(const Key('setting-notifications'));
      await tester.ensureVisible(notifications);
      await tester.tap(notifications);
      await tester.pumpAndSettle();
      expect(opened, ['notifications']);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'logout runs sign-out and removes the authenticated navigation stack',
    (tester) async {
      var signedOut = false;
      final controller = SettingsController(
        signOut: () async {
          signedOut = true;
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: SettingsScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      final logout = find.byKey(const Key('settings-logout'));
      await tester.ensureVisible(logout);
      await tester.tap(logout);
      await tester.pumpAndSettle();
      expect(signedOut, isTrue);
      expect(find.byType(IntroScreen), findsOneWidget);
      expect(
        Navigator.of(tester.element(find.byType(IntroScreen))).canPop(),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets('failed sign-out keeps the user on settings', (tester) async {
    final controller = SettingsController(
      signOut: () async {
        throw StateError('offline');
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: SettingsScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    final logout = find.byKey(const Key('settings-logout'));
    await tester.ensureVisible(logout);
    await tester.tap(logout);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(IntroScreen), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('settings stays scrollable on small screens with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(theme: PrayerTheme.dark, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('settings-logout')));
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.home_outlined).hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
