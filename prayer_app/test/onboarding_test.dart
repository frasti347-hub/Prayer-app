import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:prayer_app/main.dart';

import 'support/app_lifecycle.dart';
import 'support/fake_auth_service.dart';
import 'support/social_blocker_platform.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  const device = MethodChannel('prayer_app/device_settings');
  var allGranted = false;
  setUp(() {
    allGranted = false;
    mockSocialBlockerPlatform();
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          device,
          (_) async => {
            'locationPermission': allGranted,
            'locationServices': true,
            'notifications': allGranted,
            'exactAlarms': allGranted,
            'fullScreenAlarms': allGranted,
            'displayOverApps': allGranted,
            'batteryOptimisation': allGranted,
          },
        );
  });
  tearDown(clearSocialBlockerPlatform);
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(device, null),
  );

  Future<void> launch(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
  }

  void expectImage(String asset) {
    const content = {
      'Images/1.png': 'The prayer is the most important activity in our day',
      'Images/2.png': 'Yet, we ignore it unless persistently reminded of it',
      'Images/3.png':
          'This can be your persistent reminder right in your pocket',
    };
    expect(find.text(content[asset]!), findsOneWidget);
  }

  testWidgets(
    'three pages run once but missing permissions are checked on every launch',
    (tester) async {
      await launch(tester);
      expectImage('Images/1.png');
      await tester.pump(const Duration(seconds: 30));
      expectImage('Images/1.png');
      await tester.ensureVisible(find.text('Next'));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expectImage('Images/2.png');
      await tester.ensureVisible(find.text('Next'));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expectImage('Images/3.png');
      await tester.ensureVisible(find.text('Next'));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Set up Praymate'), findsOneWidget);
      expect(find.text('Continue with Google'), findsNothing);
      expect(
        await SharedPreferencesAsync().getBool('permission_setup_completed'),
        isNot(true),
      );
      expect(find.text('Set up later'), findsNothing);
      expect(find.text('Not now'), findsNothing);
      allGranted = true;
      leaveAndReturn(tester);
      await tester.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Log in'), findsNothing);
      expect(
        Navigator.of(tester.element(find.text('Continue with Google')))
            .canPop(),
        isFalse,
      );
      expect(
        await SharedPreferencesAsync().getBool('onboarding_completed'),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      allGranted = false;
      await launch(tester);
      expect(find.text('Set up Praymate'), findsOneWidget);
      expect(find.text('Continue with Google'), findsNothing);
      expect(find.text('Next'), findsNothing);
    },
  );

  testWidgets('closing before completion keeps introduction available', (
    tester,
  ) async {
    await launch(tester);
    await tester.ensureVisible(find.text('Next'));
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await launch(tester);
    expectImage('Images/1.png');
  });

  testWidgets(
    'restored account remains gated if its session ends during setup',
    (tester) async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'onboarding_completed': true,
          });
      final auth = FakeAuthService()..userId = 'restored-account';
      await tester.pumpWidget(MyApp(auth: auth));
      await tester.pumpAndSettle();
      expect(find.text('Set up Praymate'), findsOneWidget);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Set up Praymate'), findsOneWidget);
      expect(find.text('Continue with Google'), findsNothing);
      allGranted = true;
      leaveAndReturn(tester);
      await tester.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await auth.events.close();
    },
  );

  testWidgets(
    'introductory pages use route transitions and support going back',
    (tester) async {
      await launch(tester);
      await tester.ensureVisible(find.text('Next'));
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final nextContext = tester.element(
        find.text('Yet, we ignore it unless persistently reminded of it'),
      );
      final route = ModalRoute.of(nextContext)!;
      expect(route.animation!.value, greaterThan(0));
      expect(route.animation!.value, lessThan(1));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expectImage('Images/1.png');
      await tester.ensureVisible(find.text('Next'));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expectImage('Images/2.png');
    },
  );
}
