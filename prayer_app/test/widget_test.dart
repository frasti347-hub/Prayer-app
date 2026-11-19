import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'support/social_blocker_platform.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/config/supabase_config.dart';
import 'package:prayer_app/main.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({
          'onboarding_completed': true,
          'permission_setup_completed': true,
        }),
  );

  const deviceSettings = MethodChannel('prayer_app/device_settings');
  // Most tests here cover the email screens, which are off by default.
  setUp(() => SupabaseConfig.emailSignIn = true);
  tearDown(() => SupabaseConfig.emailSignIn = false);
  setUp(() {
    mockSocialBlockerPlatform();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          deviceSettings,
          (_) async => {
            'locationPermission': true,
            'locationServices': true,
            'notifications': true,
            'exactAlarms': true,
            'fullScreenAlarms': true,
            'displayOverApps': true,
            'batteryOptimisation': true,
          },
        );
  });
  tearDown(() {
    clearSocialBlockerPlatform();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(deviceSettings, null);
  });

  Future<void> openApp(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    if (find.text('Next').evaluate().isNotEmpty) {
      for (var page = 0; page < 3; page++) {
        await tester.ensureVisible(find.text('Next'));
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
    }
  }

  testWidgets('without email, intro offers only Google sign-in', (
    tester,
  ) async {
    SupabaseConfig.emailSignIn = false;
    await openApp(tester);
    expect(find.text('Sign up'), findsNothing);
    expect(find.text('Log in'), findsNothing);
    expect(find.text('Privacy Policy'), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.text('Google sign-in is coming soon'), findsOneWidget);
    expect(find.byType(PostLoginScreen), findsNothing);
  });

  testWidgets('leaving a login form does not request credential saving', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('email-field')),
      'person@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('password-field')),
      'example123',
    );
    tester.testTextInput.log.clear();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    final finishCalls = tester.testTextInput.log.where(
      (call) => call.method == 'TextInput.finishAutofillContext',
    );
    expect(finishCalls, isNotEmpty);
    expect(finishCalls.map((call) => call.arguments), everyElement(false));
  });

  testWidgets('populated login fields retain their accessible names', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await openApp(tester);
      await tester.tap(find.text('Log in'));
      await tester.pumpAndSettle();
      for (final entry in {
        'email-field': 'person@example.com',
        'password-field': 'example123',
      }.entries) {
        await tester.enterText(find.byKey(Key(entry.key)), entry.value);
      }
      await tester.pump();
      final fields = find.byType(EditableText);
      expect(
        tester.getSemantics(fields.at(0)).label,
        contains('Email address'),
      );
      expect(tester.getSemantics(fields.at(1)).label, contains('Password'));
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('intro links to signup choices and back to intro', (
    tester,
  ) async {
    await openApp(tester);
    expect(
      find.text('The way to your\n5 daily prayers', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    expect(find.text('Assalamu alaikum'), findsOneWidget);
    expect(find.text('Continue with email'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Sign up'), findsOneWidget);
  });

  testWidgets('unconfigured login validates input and never opens home', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'Sign in');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('email-field')),
      'not-an-email',
    );
    await tester.enterText(
      find.byKey(const Key('password-field')),
      'example123',
    );
    await tester.pump();
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('email-field')),
      'person@example.com',
    );
    await tester.pump();
    expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('password-field')))
          .obscureText,
      isTrue,
    );
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('password-field')))
          .obscureText,
      isFalse,
    );
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.byType(PostLoginScreen), findsNothing);
    expect(find.byKey(const Key('email-field')), findsOneWidget);
    expect(
      find.text('Account services are unavailable. Please try again later.'),
      findsOneWidget,
    );
  });

  testWidgets('email signup opens the account registration form', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(const Key('email-field')), findsNothing);
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.byKey(const Key('signup-email')), findsOneWidget);
  });

  testWidgets('login create-account link returns to signup options', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Assalamu alaikum'), findsOneWidget);
    expect(find.text('Continue with email'), findsOneWidget);
  });

  testWidgets('Google and recovery give honest unavailable feedback', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue with Google'));
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.text('Google sign-in is coming soon'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('Password reset is coming soon'), findsOneWidget);
  });

  testWidgets('small screen and keyboard keep the form scrollable', (
    tester,
  ) async {
    await openApp(tester, size: const Size(320, 568));
    await tester.ensureVisible(find.text('Log in'));
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('password-field')));
    await tester.enterText(
      find.byKey(const Key('password-field')),
      'example123',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
    expect(tester.takeException(), isNull);
  });
}
