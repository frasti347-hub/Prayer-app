import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

void main() {
  const channel = MethodChannel('prayer_app/social_blocker');
  final calls = <MethodCall>[];
  late Map<String, Object?> status;
  String? failingMethod;
  setUp(() {
    failingMethod = null;
    calls.clear();
    status = {
      'enabled': true,
      'accessibility': false,
      'audioAccess': false,
      'serviceRunning': false,
      'prayer': 'Asr',
      'blocked': true,
      'problem': null,
      'apps': [
        {
          'package': 'com.instagram.android',
          'name': 'Instagram',
          'enabled': true,
          'installed': true,
        },
        {
          'package': 'com.twitter.android',
          'name': 'X',
          'enabled': false,
          'installed': true,
        },
        {
          'package': 'com.reddit.frontpage',
          'name': 'Reddit',
          'enabled': false,
          'installed': false,
        },
      ],
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == failingMethod) {
            throw PlatformException(code: 'unavailable');
          }
          if (call.method == 'setEnabled') {
            status['enabled'] = (call.arguments as Map)['enabled'];
          }
          if (call.method == 'setApp') {
            final args = call.arguments as Map;
            for (final app in status['apps'] as List) {
              if (app['package'] == args['package']) {
                app['enabled'] = args['enabled'];
              }
            }
          }
          return call.method.startsWith('open') ? null : status;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: PrayerTheme.dark, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('social-blocker-settings'));
    await tester.ensureVisible(row);
    await tester.tap(
      find.descendant(of: row, matching: find.text('Social app blocker')),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('detail contains only app toggles and edits apps independently', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Instagram'), findsOneWidget);
    expect(find.text('Not installed'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('social-app-com.instagram.android')),
          )
          .value,
      isTrue,
    );
    final x = find.byKey(const Key('social-app-com.twitter.android'));
    await tester.ensureVisible(x);
    await tester.tap(x);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(x).value, isTrue);
    expect(calls.where((c) => c.method == 'setApp').single.arguments, {
      'package': 'com.twitter.android',
      'enabled': true,
    });
    expect(find.byType(SwitchListTile), findsNWidgets(3));
    expect(find.text('Make space for prayer'), findsNothing);
    expect(find.byKey(const Key('social-blocker-accessibility')), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Switch>(
            find.byKey(const Key('social-blocker-settings-switch')),
          )
          .value,
      isTrue,
    );
    expect(find.text('BLOCK APPS'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'accessibility needs disclosure consent and refreshes on return',
    (tester) async {
      await open(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final access = find.byKey(const Key('social-blocker-accessibility'));
      await tester.ensureVisible(access);
      await tester.tap(access);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(calls.where((c) => c.method == 'openAccessibility'), isEmpty);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'openAccessibility'), isEmpty);
      await tester.tap(access);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agree and continue'));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'openAccessibility').length, 1);
      status['accessibility'] = true;
      status['serviceRunning'] = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.descendant(of: access, matching: find.text('Allowed')), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('notification access requires consent and updates after return', (
    tester,
  ) async {
    await open(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final access = find.byKey(const Key('social-blocker-audio-access'));
    await tester.ensureVisible(access);
    await tester.tap(access);
    await tester.pumpAndSettle();
    expect(
      calls.where((call) => call.method == 'openNotificationAccess'),
      isEmpty,
    );
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(
      calls.where((call) => call.method == 'openNotificationAccess'),
      isEmpty,
    );
    await tester.tap(access);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agree and continue'));
    await tester.pumpAndSettle();
    expect(
      calls.where((call) => call.method == 'openNotificationAccess').length,
      1,
    );
    status['audioAccess'] = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: access, matching: find.text('Allowed')),
      findsOneWidget,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('failed writes preserve displayed value and allow retry', (
    tester,
  ) async {
    await open(tester);
    failingMethod = 'setApp';
    await tester.tap(find.byKey(const Key('social-app-com.instagram.android')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('social-app-com.instagram.android')),
          )
          .value,
      isTrue,
    );
    expect(
      find.text('Could not update the blocker. Please retry.'),
      findsOneWidget,
    );
    failingMethod = null;
    await tester.tap(find.byKey(const Key('social-app-com.instagram.android')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(
            find.byKey(const Key('social-app-com.instagram.android')),
          )
          .value,
      isFalse,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'failed initial read offers recovery without claiming blocking is active',
    (tester) async {
      failingMethod = 'getStatus';
      await open(tester);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(
        find.text('Could not check the blocker. Please retry.'),
        findsOneWidget,
      );
      failingMethod = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Instagram'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
