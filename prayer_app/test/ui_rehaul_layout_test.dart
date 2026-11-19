import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/legal_documents.dart';
import 'package:prayer_app/screens/email_signup_screen.dart';
import 'package:prayer_app/screens/heatmap_screen.dart';
import 'package:prayer_app/screens/intro_screen.dart';
import 'package:prayer_app/screens/legal_screen.dart';
import 'package:prayer_app/screens/login_screen.dart';
import 'package:prayer_app/screens/onboarding_screen.dart';
import 'package:prayer_app/screens/password_recovery_screen.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/screens/signup_screen.dart';
import 'package:prayer_app/state/heatmap_controller.dart';
import 'package:prayer_app/state/settings_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:prayer_app/widgets/prayer_navigation_bar.dart';

import 'support/home_fixture.dart';

void main() {
  testWidgets('navigation exposes named screen reader tap actions', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      var openedHistory = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: PrayerTheme.dark,
          home: Scaffold(
            bottomNavigationBar: PrayerNavigationBar(
              activeTab: PrayerTab.home,
              onHome: () {},
              onGrid: () => openedHistory = true,
              onSettings: () {},
            ),
          ),
        ),
      );
      final history = tester.getSemantics(find.bySemanticsLabel('Prayer grid'));
      expect(history.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      await tester.tap(find.bySemanticsLabel('Prayer grid'));
      expect(openedHistory, isTrue);
    } finally {
      semantics.dispose();
    }
  });

  test('theme text and control boundaries have sufficient contrast', () {
    double contrast(Color a, Color b) {
      final first = a.computeLuminance();
      final second = b.computeLuminance();
      return first > second
          ? (first + .05) / (second + .05)
          : (second + .05) / (first + .05);
    }

    for (final surface in [
      PrayerColors.background,
      PrayerColors.surface,
      PrayerColors.raised,
    ]) {
      for (final text in [
        PrayerColors.text,
        PrayerColors.secondary,
        PrayerColors.muted,
        PrayerColors.error,
      ]) {
        expect(contrast(text, surface), greaterThanOrEqualTo(4.5));
      }
    }
    expect(
      contrast(PrayerColors.outline, PrayerColors.surface),
      greaterThanOrEqualTo(3),
    );
    expect(
      contrast(PrayerColors.background, PrayerColors.gold),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(PrayerColors.background, PrayerColors.green),
      greaterThanOrEqualTo(4.5),
    );
  });

  for (final scenario in [
    (const Size(375, 812), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(844, 390), 1.5),
    (const Size(1024, 768), 1.0),
    (const Size(390, 844), 3.2),
  ]) {
    testWidgets(
      'all screens remain usable at ${scenario.$1}, text ${scenario.$2}',
      (tester) async {
        tester.view.physicalSize = scenario.$1;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        tester.platformDispatcher.textScaleFactorTestValue = scenario.$2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final home = HomeFixture();
        final history = HeatmapController();
        final settings = SettingsController();
        addTearDown(home.dispose);
        addTearDown(history.dispose);
        addTearDown(settings.dispose);
        final screens = <(Widget, Finder)>[
          (const IntroScreen(), find.text('Privacy Policy')),
          (const SignupScreen(), find.text('Privacy Policy')),
          (
            const LegalScreen(document: privacyPolicy),
            find.text('Deleting your account'),
          ),
          (
            const LegalScreen(document: termsAndConditions),
            find.text('Governing law'),
          ),
          (const LoginScreen(), find.text('Create an account')),
          (const EmailSignupScreen(), find.text('Create account')),
          (const PasswordRecoveryScreen(), find.text('Send reset link')),
          (
            const PasswordRecoveryScreen(updatePassword: true),
            find.text('Save password'),
          ),
          for (var page = 0; page < 3; page++)
            (
              OnboardingScreen(page: page, onCompleted: () async {}),
              find.text('Next'),
            ),
          (
            PostLoginScreen(controller: home),
            find.byKey(const Key('prayer-time-button-isha')),
          ),
          (
            HeatmapScreen(controller: history),
            find.byKey(const Key('missed-bar-isha')),
          ),
          (
            SettingsScreen(controller: settings),
            find.byKey(const Key('settings-logout')),
          ),
        ];
        for (final (screen, target) in screens) {
          await tester.pumpWidget(
            MaterialApp(
              theme: PrayerTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
              home: screen,
            ),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '${screen.runtimeType} at ${scenario.$1}',
          );
          expect(
            target.hitTestable(),
            findsOneWidget,
            reason:
                '${screen.runtimeType} must keep its last action accessible',
          );
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
  }
}
