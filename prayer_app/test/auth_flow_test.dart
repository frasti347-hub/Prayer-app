import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/config/supabase_config.dart';
import 'package:prayer_app/main.dart';
import 'package:prayer_app/screens/email_signup_screen.dart';
import 'package:prayer_app/screens/intro_screen.dart';
import 'package:prayer_app/screens/login_screen.dart';
import 'package:prayer_app/screens/password_recovery_screen.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/services/auth_service.dart';
import 'package:prayer_app/services/backend_services.dart';
import 'package:prayer_app/state/auth_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/app_lifecycle.dart';
import 'support/fake_auth_service.dart';
import 'support/social_blocker_platform.dart';

void main() {
  const deviceSettings = MethodChannel('prayer_app/device_settings');
  late FakeAuthService auth;
  bool allGranted = false;
  setUp(() {
    allGranted = false;
    mockSocialBlockerPlatform();
    auth = FakeAuthService();
    BackendServices.auth = auth;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          deviceSettings,
          (call) async => call.method == 'getStatus'
              ? {
                  'locationPermission': allGranted,
                  'locationServices': true,
                  'notifications': allGranted,
                  'exactAlarms': allGranted,
                  'fullScreenAlarms': allGranted,
                  'displayOverApps': allGranted,
                  'batteryOptimisation': allGranted,
                  'alarmVolume': 75,
                  'dateTime': 'Asia/Karachi',
                  'version': '1.0.0',
                }
              : null,
        );
  });
  tearDown(() async {
    clearSocialBlockerPlatform();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(deviceSettings, null);
    BackendServices.auth = null;
    await auth.events.close();
  });

  Future<void> finish(WidgetTester tester) async =>
      tester.pumpWidget(const SizedBox.shrink());

  Future<void> grantStartupPermissions(WidgetTester tester) async {
    expect(find.text('Set up Praymate'), findsOneWidget);
    expect(find.text('Location access'), findsOneWidget);
    allGranted = true;
    leaveAndReturn(tester);
    await tester.pumpAndSettle();
  }

  Future<void> passOnboarding(WidgetTester tester) async {
    for (var page = 0; page < 3; page++) {
      await tester.ensureVisible(find.text('Next'));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    await grantStartupPermissions(tester);
  }

  testWidgets(
    'Google sign-in from the intro opens home and closing the picker does not',
    (tester) async {
      await tester.pumpWidget(MyApp(auth: auth));
      await tester.pumpAndSettle();
      await passOnboarding(tester);
      expect(find.text('Log in'), findsNothing);
      auth.pickedGoogleAccount = false;
      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();
      expect(find.byType(IntroScreen), findsOneWidget);
      expect(find.byType(PostLoginScreen), findsNothing);
      auth.pickedGoogleAccount = true;
      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();
      expect(auth.userId, 'account-a');
      expect(find.byType(PostLoginScreen), findsOneWidget);
      await finish(tester);
    },
  );

  testWidgets(
    'sign-in journey retries bad credentials and signs out through Settings',
    (tester) async {
      SupabaseConfig.emailSignIn = true;
      addTearDown(() => SupabaseConfig.emailSignIn = false);
      await tester.pumpWidget(MyApp(auth: auth));
      await tester.pumpAndSettle();
      await passOnboarding(tester);
      await tester.ensureVisible(find.text('Log in'));
      await tester.tap(find.text('Log in'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('email-field')),
        'person@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('password-field')),
        'incorrect-password',
      );
      auth.failure = const AuthException(
        'invalid',
        code: 'invalid_credentials',
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('The email or password is incorrect.'), findsOneWidget);
      expect(auth.userId, isNull);
      auth.failure = null;
      await tester.enterText(
        find.byKey(const Key('password-field')),
        'correct-password',
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.byType(PostLoginScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Home'));
      await tester.pumpAndSettle();
      expect(auth.userId, 'account-a');
      expect(find.byType(PostLoginScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Log out'), 400);
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();
      expect(auth.userId, isNull);
      expect(find.byType(IntroScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PostLoginScreen), findsNothing);
      expect(find.byType(IntroScreen), findsOneWidget);
      expect(auth.requests, 3);
      await finish(tester);
    },
  );

  for (final size in [const Size(320, 568)]) {
    testWidgets(
      'sign-up requires matching passwords and agreement before creating an account at ${size.width}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = size.width == 320
            ? 2
            : 1;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final controller = AuthController(service: auth);
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: PrayerTheme.dark,
            home: EmailSignupScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('signup-email')),
          'person@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('signup-password')),
          'password123',
        );
        await tester.enterText(
          find.byKey(const Key('signup-confirmation')),
          'different',
        );
        await tester.ensureVisible(find.text('Create account'));
        await tester.tap(find.text('Create account'));
        await tester.pumpAndSettle();
        expect(auth.requests, 0);
        expect(find.text('The passwords do not match.'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('signup-confirmation')),
          'password123',
        );
        await tester.ensureVisible(find.text('Create account'));
        await tester.tap(find.text('Create account'));
        await tester.pumpAndSettle();
        expect(auth.requests, 0);
        expect(find.text('You need to check this box.'), findsOneWidget);
        await tester.ensureVisible(find.byKey(const Key('signup-agreement')));
        await tester.tap(find.byKey(const Key('signup-agreement')));
        await tester.pumpAndSettle();
        expect(find.text('You need to check this box.'), findsNothing);
        await tester.ensureVisible(find.text('Create account'));
        await tester.tap(find.text('Create account'));
        await tester.pumpAndSettle();
        expect(auth.requests, 1);
        expect(
          find.text('Check your email to confirm your account, then sign in.'),
          findsOneWidget,
        );
        expect(auth.userId, isNull);
        expect(tester.takeException(), isNull);
        await finish(tester);
      },
    );
  }

  testWidgets(
    'restored session opens home and sign-out removes private routes',
    (tester) async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'onboarding_completed': true,
            'permission_setup_completed': true,
          });
      auth.userId = 'account-a';
      await tester.pumpWidget(MyApp(auth: auth));
      await tester.pumpAndSettle();
      await grantStartupPermissions(tester);
      expect(find.byType(PostLoginScreen), findsOneWidget);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(PostLoginScreen), findsNothing);
      expect(find.byType(IntroScreen), findsOneWidget);
      expect(
        Navigator.of(tester.element(find.byType(IntroScreen))).canPop(),
        isFalse,
      );
      await finish(tester);
    },
  );

  Future<void> tapHomeScreenWidget(WidgetTester tester) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'prayer_app/widgets',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('openToday'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a home screen widget tap returns to Today', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({
          'onboarding_completed': true,
          'permission_setup_completed': true,
        });
    auth.userId = 'account-a';
    await tester.pumpWidget(MyApp(auth: auth));
    await tester.pumpAndSettle();
    await grantStartupPermissions(tester);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tapHomeScreenWidget(tester);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(PostLoginScreen), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a home screen widget tap keeps a half-filled login form', (
    tester,
  ) async {
    SupabaseConfig.emailSignIn = true;
    addTearDown(() => SupabaseConfig.emailSignIn = false);
    await tester.pumpWidget(MyApp(auth: auth));
    await tester.pumpAndSettle();
    await passOnboarding(tester);
    await tester.ensureVisible(find.text('Log in'));
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    await tapHomeScreenWidget(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
    await finish(tester);
  });

  testWidgets(
    'recovery callback takes precedence over a sign-in event and updates password',
    (tester) async {
      auth.userId = 'account-a';
      await tester.pumpWidget(MyApp(auth: auth));
      await tester.pumpAndSettle();
      auth.events.add(SessionEvent.passwordRecovery);
      auth.events.add(SessionEvent.signedIn);
      await tester.pumpAndSettle();
      expect(find.byType(PasswordRecoveryScreen), findsOneWidget);
      expect(find.byType(PostLoginScreen), findsNothing);
      await tester.enterText(
        find.byKey(const Key('recovery-password')),
        'updated-password123',
      );
      await tester.enterText(
        find.byKey(const Key('recovery-confirmation')),
        'updated-password123',
      );
      await tester.ensureVisible(find.text('Save password'));
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();
      expect(auth.password, 'updated-password123');
      await grantStartupPermissions(tester);
      expect(find.byType(PostLoginScreen), findsOneWidget);
      expect(find.byType(PasswordRecoveryScreen), findsNothing);
      await finish(tester);
    },
  );

  testWidgets(
    'password reset request reports success only after service completion',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: PasswordRecoveryScreen(controllerService: auth),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('recovery-email')),
        'person@example.com',
      );
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(auth.email, 'person@example.com');
      expect(find.textContaining('If an account exists'), findsOneWidget);
      await finish(tester);
    },
  );
  testWidgets(
    'restored session with granted prayer access bypasses all permission prompts',
    (tester) async {
      allGranted = true;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'onboarding_completed': true,
            'permission_setup_completed': true,
            'permission_setup_skipped': ['exactAlarms'],
          });
      auth.userId = 'account-a';
      await tester.pumpWidget(MyApp(auth: auth));
      await tester.pumpAndSettle();
      expect(find.byType(PostLoginScreen), findsOneWidget);
      expect(find.text('Set up Praymate'), findsNothing);
      await finish(tester);
    },
  );

  testWidgets(
    'successful login silently proceeds when prayer access is already granted',
    (tester) async {
      allGranted = true;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'onboarding_completed': true,
          });
      await tester.pumpWidget(MyApp(auth: auth));
      await tester.pumpAndSettle();
      expect(find.byType(IntroScreen), findsOneWidget);
      await auth.signIn('person@example.com', 'password');
      await tester.pumpAndSettle();
      expect(find.byType(PostLoginScreen), findsOneWidget);
      expect(find.text('Set up Praymate'), findsNothing);
      await finish(tester);
    },
  );
}
