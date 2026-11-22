import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/screens/social_blocker_screen.dart';
import 'package:prayer_app/services/social_blocker_repository.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:prayer_app/widgets/social_blocker_settings.dart';

import 'support/app_lifecycle.dart';

void main() {
  const channel = MethodChannel('prayer_app/social_blocker');
  final calls = <MethodCall>[];
  late Map<String, Object?> status;
  String? failingMethod;
  // Whether the running Accessibility service can switch itself off.
  var releaseWorks = true;
  test('the gap after sunrise is not reported as a missing schedule', () {
    SocialBlockerStatus status({required bool between}) =>
        SocialBlockerStatus.fromMap({
          'enabled': true,
          'accessibility': true,
          'serviceRunning': true,
          'prayer': null,
          'betweenPrayers': between,
          'apps': [
            {'package': 'com.instagram.android', 'enabled': true, 'name': 'I'},
          ],
        });
    expect(
      status(between: true).summary,
      'No prayer window now · blocking resumes at the next prayer',
    );
    expect(
      status(between: false).summary,
      'Refresh your prayer schedule to start blocking',
    );
  });

  setUp(() {
    failingMethod = null;
    releaseWorks = true;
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
          if (call.method == 'listApps') {
            return [
              {'package': 'com.whatsapp', 'name': 'WhatsApp', 'icon': null},
              {'package': 'com.snapchat.android', 'name': 'Snapchat'},
            ];
          }
          if (call.method == 'getIcons') return <String, Object?>{};
          if (call.method == 'releaseAccessibility') {
            if (releaseWorks) status['accessibility'] = false;
            return releaseWorks;
          }
          if (call.method == 'addApp') {
            final package = (call.arguments as Map)['package'] as String;
            (status['apps'] as List).add(<String, Object>{
              'package': package,
              'name': package == 'com.whatsapp' ? 'WhatsApp' : 'Snapchat',
              'enabled': true,
              'installed': true,
              'custom': true,
            });
          }
          if (call.method == 'removeApp') {
            final package = (call.arguments as Map)['package'];
            (status['apps'] as List).removeWhere(
              (app) => app['package'] == package,
            );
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

  // The blocker's access rows live on the App permissions page in Settings.
  Future<void> openPermissions(WidgetTester tester) async {
    final row = find.byKey(const Key('open-app-permissions'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Facebook and TikTok are selectable without changing other apps',
    (tester) async {
      (status['apps'] as List).addAll(<Map<String, Object>>[
        {
          'package': 'com.facebook.katana',
          'name': 'Facebook',
          'enabled': false,
          'installed': false,
        },
        {
          'package': 'com.zhiliaoapp.musically',
          'name': 'TikTok',
          'enabled': false,
          'installed': true,
        },
      ]);
      await open(tester);
      for (final package in [
        'com.facebook.katana',
        'com.zhiliaoapp.musically',
      ]) {
        final tile = find.byKey(Key('social-app-$package'));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(tester.widget<BlockerAppRow>(tile).value, isTrue);
      }
      expect(
        tester
            .widget<BlockerAppRow>(
              find.byKey(const Key('social-app-com.instagram.android')),
            )
            .value,
        isTrue,
      );
      expect(
        tester
            .widget<BlockerAppRow>(
              find.byKey(const Key('social-app-com.twitter.android')),
            )
            .value,
        isFalse,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('detail contains only app toggles and edits apps independently', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Instagram'), findsOneWidget);
    expect(find.text('Not installed'), findsOneWidget);
    expect(
      tester
          .widget<BlockerAppRow>(
            find.byKey(const Key('social-app-com.instagram.android')),
          )
          .value,
      isTrue,
    );
    final x = find.byKey(const Key('social-app-com.twitter.android'));
    await tester.ensureVisible(x);
    await tester.tap(x);
    await tester.pumpAndSettle();
    expect(tester.widget<BlockerAppRow>(x).value, isTrue);
    expect(calls.where((c) => c.method == 'setApp').single.arguments, {
      'package': 'com.twitter.android',
      'enabled': true,
    });
    expect(find.byType(BlockerAppRow), findsNWidgets(3));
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
    expect(find.text('Block apps'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'accessibility needs disclosure consent and refreshes on return',
    (tester) async {
      await open(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await openPermissions(tester);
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
      leaveAndReturn(tester);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: access, matching: find.text('Allowed')),
        findsOneWidget,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('notification access requires consent and updates after return', (
    tester,
  ) async {
    await open(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openPermissions(tester);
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
    leaveAndReturn(tester);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: access, matching: find.text('Allowed')),
      findsOneWidget,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('an installed app can be added, blocked and removed', (
    tester,
  ) async {
    await open(tester);
    final add = find.byKey(const Key('social-add-apps'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Snapchat'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('social-app-search')), 'snap');
    await tester.pump();
    expect(find.text('WhatsApp'), findsNothing);
    await tester.tap(find.byKey(const Key('social-pick-com.snapchat.android')));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'addApp').single.arguments, {
      'package': 'com.snapchat.android',
    });
    final row = find.byKey(const Key('social-app-com.snapchat.android'));
    await tester.ensureVisible(row);
    expect(tester.widget<BlockerAppRow>(row).value, isTrue);
    // The five built in apps can't be removed, only added ones.
    expect(
      find.byKey(const Key('social-remove-com.instagram.android')),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const Key('social-remove-com.snapchat.android')),
    );
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'removeApp').single.arguments, {
      'package': 'com.snapchat.android',
    });
    expect(row, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('the switch slides its knob and greys the row over 400 ms', (
    tester,
  ) async {
    await open(tester);
    final x = find.byKey(const Key('social-switch-com.twitter.android'));
    await tester.ensureVisible(x);
    await tester.pumpAndSettle();
    final knob = find.descendant(of: x, matching: find.byType(AnimatedAlign));
    double knobX() => tester
        .getCenter(
          find.descendant(of: knob, matching: find.byType(AnimatedContainer)),
        )
        .dx;
    double fade() => tester
        .widget<Opacity>(
          find
              .descendant(
                of: find.byKey(const Key('social-app-com.twitter.android')),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;
    final off = knobX();
    expect(fade(), closeTo(.38, .001));
    await tester.tap(x);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final middle = knobX();
    expect(middle, greaterThan(off));
    expect(middle, lessThan(off + 20));
    expect(fade(), inExclusiveRange(.38, 1));
    await tester.pumpAndSettle();
    expect(knobX(), closeTo(off + 20, .01));
    expect(fade(), 1);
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
          .widget<BlockerAppRow>(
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
          .widget<BlockerAppRow>(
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
      expect(find.byType(BlockerAppRow), findsNothing);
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
  Future<void> activate(WidgetTester tester) async {
    status['enabled'] = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: const Scaffold(body: SocialBlockerSettings()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'activation checks both grants and enables without prompts when ready',
    (tester) async {
      status['accessibility'] = true;
      status['audioAccess'] = true;
      await activate(tester);
      expect(status['enabled'], isTrue);
      expect(find.text('Set up social app blocking'), findsNothing);
      expect(calls.where((c) => c.method.startsWith('open')), isEmpty);
      final enabledIndex = calls.indexWhere((c) => c.method == 'setEnabled');
      expect(calls[enabledIndex - 1].method, 'getStatus');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'activation requests missing audio grant then enables after Settings return',
    (tester) async {
      status['accessibility'] = true;
      await activate(tester);
      expect(find.text('Social app audio pausing'), findsOneWidget);
      expect(find.text('Social app blocking'), findsNothing);
      expect(status['enabled'], isFalse);
      await tester.ensureVisible(find.text('Enable'));
      await tester.tap(find.text('Enable'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agree and continue'));
      await tester.pumpAndSettle();
      expect(
        calls.where((c) => c.method == 'openNotificationAccess').length,
        1,
      );
      expect(status['enabled'], isFalse);
      status['audioAccess'] = true;
      leaveAndReturn(tester);
      await tester.pumpAndSettle();
      expect(status['enabled'], isTrue);
      expect(find.text('Set up social app blocking'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'cancelled activation leaves blocker off and later activation checks again',
    (tester) async {
      await activate(tester);
      expect(find.text('Social app blocking'), findsOneWidget);
      await tester.ensureVisible(find.text('Set up later'));
      await tester.tap(find.text('Set up later'));
      await tester.pumpAndSettle();
      expect(status['enabled'], isFalse);
      expect(calls.where((c) => c.method == 'setEnabled'), isEmpty);
      status['audioAccess'] = true;
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Social app blocking'), findsOneWidget);
      expect(find.text('Social app audio pausing'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('activation read failure keeps switch off and offers retry', (
    tester,
  ) async {
    status['enabled'] = false;
    await tester.pumpWidget(
      MaterialApp(home: const Scaffold(body: SocialBlockerSettings())),
    );
    await tester.pumpAndSettle();
    failingMethod = 'getStatus';
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'setEnabled'), isEmpty);
    expect(find.textContaining('retry', findRichText: true), findsOneWidget);
    expect(find.text('Set up social app blocking'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('both missing grants advance independently before activation', (
    tester,
  ) async {
    await activate(tester);
    expect(find.text('Social app blocking'), findsOneWidget);
    status['accessibility'] = true;
    leaveAndReturn(tester);
    await tester.pumpAndSettle();
    expect(find.text('Social app audio pausing'), findsOneWidget);
    expect(status['enabled'], isFalse);
    expect(calls.where((c) => c.method.startsWith('open')), isEmpty);
    status['audioAccess'] = true;
    leaveAndReturn(tester);
    await tester.pumpAndSettle();
    expect(status['enabled'], isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  Future<void> openGrantedRow(WidgetTester tester, String key) async {
    await open(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openPermissions(tester);
    final row = find.byKey(Key(key));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a granted Accessibility row opens Android settings without a disclosure',
    (tester) async {
      status['accessibility'] = true;
      await openGrantedRow(tester, 'social-blocker-accessibility');
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        calls.where((c) => c.method.startsWith('open')).map((c) => c.method),
        ['openAccessibility'],
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'a granted audio row opens Notification access without a disclosure',
    (tester) async {
      status['audioAccess'] = true;
      await openGrantedRow(tester, 'social-blocker-audio-access');
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        calls.where((c) => c.method.startsWith('open')).map((c) => c.method),
        ['openNotificationAccess'],
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  Future<void> turnOff(WidgetTester tester) async {
    status['enabled'] = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: const Scaffold(body: SocialBlockerSettings()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'turning off with both grants offers to remove them and removes both',
    (tester) async {
      status['accessibility'] = true;
      status['audioAccess'] = true;
      await turnOff(tester);
      expect(status['enabled'], isFalse);
      expect(find.text('Remove blocker access?'), findsOneWidget);
      expect(
        find.textContaining('Accessibility and Notification Access'),
        findsOneWidget,
      );
      await tester.tap(find.text('Remove access'));
      await tester.pumpAndSettle();
      expect(status['accessibility'], isFalse);
      final methods = calls.map((c) => c.method).toList();
      expect(
        methods.indexOf('releaseAccessibility'),
        lessThan(methods.indexOf('openNotificationAccess')),
      );
      expect(methods, isNot(contains('openAccessibility')));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('keeping access after turning off leaves both grants alone', (
    tester,
  ) async {
    status['accessibility'] = true;
    status['audioAccess'] = true;
    await turnOff(tester);
    await tester.tap(find.text('Keep access'));
    await tester.pumpAndSettle();
    expect(status['enabled'], isFalse);
    expect(status['accessibility'], isTrue);
    expect(
      calls.where(
        (c) => c.method.startsWith('open') || c.method.startsWith('release'),
      ),
      isEmpty,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('turning off with no grants left asks nothing', (tester) async {
    await turnOff(tester);
    expect(status['enabled'], isFalse);
    expect(find.byType(AlertDialog), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'a disconnected Accessibility service falls back to its Android settings',
    (tester) async {
      status['accessibility'] = true;
      releaseWorks = false;
      await turnOff(tester);
      await tester.tap(find.text('Remove access'));
      await tester.pumpAndSettle();
      final methods = calls.map((c) => c.method).toList();
      expect(methods, contains('releaseAccessibility'));
      expect(methods, contains('openAccessibility'));
      expect(methods, isNot(contains('openNotificationAccess')));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'incomplete status is a failed check rather than missing access',
    (tester) async {
      status['enabled'] = false;
      await tester.pumpWidget(
        MaterialApp(home: const Scaffold(body: SocialBlockerSettings())),
      );
      await tester.pumpAndSettle();
      status.remove('audioAccess');
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Set up social app blocking'), findsNothing);
      expect(calls.where((c) => c.method == 'setEnabled'), isEmpty);
      expect(find.textContaining('retry'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'explicit cancellation never enables even if grants changed in background',
    (tester) async {
      await activate(tester);
      status['accessibility'] = true;
      status['audioAccess'] = true;
      await tester.ensureVisible(find.text('Set up later'));
      await tester.tap(find.text('Set up later'));
      await tester.pumpAndSettle();
      expect(status['enabled'], isFalse);
      expect(calls.where((c) => c.method == 'setEnabled'), isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
