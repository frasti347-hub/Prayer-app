import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/screens/permission_setup_screen.dart';
import 'package:prayer_app/services/device_settings_service.dart';
import 'package:prayer_app/services/permission_setup_service.dart';
import 'package:prayer_app/theme/prayer_theme.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class PermissionFixture implements PermissionSetupService {
  final grants = <DeviceSetting, String>{
    for (final s in DeviceSetting.values) s: 'Not allowed',
    DeviceSetting.locationServices: 'On',
  };
  final requested = <DeviceSetting>[];
  bool failRead = false;
  @override
  bool get supported => true;
  @override
  Future<DeviceSettingsSnapshot> read() async {
    if (failRead) throw StateError('unavailable');
    return DeviceSettingsSnapshot(statuses: Map.of(grants));
  }

  @override
  Future<void> request(DeviceSetting setting) async {
    requested.add(setting);
  }
}

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  Future<void> show(
    WidgetTester tester,
    PermissionFixture service,
    Future<void> Function() complete, {
    PermissionScope scope = PermissionScope.prayer,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PrayerTheme.dark,
        home: PermissionSetupScreen(
          service: service,
          onCompleted: complete,
          scope: scope,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'denial stays on step; return with grant advances; skip reaches completion',
    (tester) async {
      final service = PermissionFixture();
      var finished = false;
      await show(tester, service, () async {
        finished = true;
      });
      expect(find.text('Location access'), findsOneWidget);
      await tester.ensureVisible(find.text('Enable'));
      await tester.tap(find.text('Enable'));
      await tester.pumpAndSettle();
      expect(find.text('Location access'), findsOneWidget);
      expect(service.requested, [DeviceSetting.locationPermission]);
      expect(finished, isFalse);
      service.grants[DeviceSetting.locationPermission] = 'Allowed';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Notifications'), findsOneWidget);
      expect(service.requested.length, 1);
      for (var i = 0; i < 5; i++) {
        await tester.ensureVisible(find.text('Not now'));
        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Setup complete'), findsOneWidget);
      expect(finished, isFalse);
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(finished, isTrue);
    },
  );

  testWidgets(
    'blocker setup discloses access before opening Android settings',
    (tester) async {
      final service = PermissionFixture();
      service.grants.addAll({
        for (final setting in DeviceSetting.values)
          if (setting.name != 'blockerAccessibility' &&
              setting.name != 'blockerAudioAccess')
            setting: 'Allowed',
      });
      await show(tester, service, () async {}, scope: PermissionScope.blocker);
      expect(find.text('Social app blocking'), findsOneWidget);
      await tester.ensureVisible(find.text('Enable'));
      await tester.tap(find.text('Enable'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(service.requested, isEmpty);
      await tester.tap(find.text('Agree and continue'));
      await tester.pumpAndSettle();
      expect(service.requested.single.name, 'blockerAccessibility');
      await tester.ensureVisible(find.text('Not now'));
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.text('Social app audio pausing'), findsOneWidget);
      await tester.ensureVisible(find.text('Enable'));
      await tester.tap(find.text('Enable'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now').last);
      await tester.pumpAndSettle();
      expect(service.requested.length, 1);
    },
  );

  testWidgets(
    'existing grants are skipped and read errors never complete setup',
    (tester) async {
      final service = PermissionFixture()..failRead = true;
      var finished = false;
      await show(tester, service, () async {
        finished = true;
      });
      expect(find.text('Retry'), findsOneWidget);
      expect(finished, isFalse);
      service.failRead = false;
      service.grants.addAll({
        for (final s in DeviceSetting.values) s: 'Allowed',
      });
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Setup complete'), findsOneWidget);
      expect(service.requested, isEmpty);
    },
  );

  testWidgets('permission page is usable with large text on small screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show(tester, PermissionFixture(), () async {});
    await tester.ensureVisible(find.text('Enable'));
    expect(find.text('Enable').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('skipped steps are checked again on the next visit', (
    tester,
  ) async {
    final service = PermissionFixture();
    await show(tester, service, () async {});
    await tester.ensureVisible(find.text('Not now'));
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await show(tester, service, () async {});
    expect(find.text('Location access'), findsOneWidget);
    expect(service.requested, isEmpty);
  });
  testWidgets('gate silently continues when prayer grants already exist', (
    tester,
  ) async {
    final service = PermissionFixture();
    service.grants.addAll({for (final s in DeviceSetting.values) s: 'Allowed'});
    await tester.pumpWidget(
      MaterialApp(
        home: PermissionGate(
          service: service,
          child: const Scaffold(body: Text('Destination')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Destination'), findsOneWidget);
    expect(find.text('Set up PrayerApp'), findsNothing);
    expect(service.requested, isEmpty);
  });

  testWidgets('a startup check that found every grant shows no loading frame', (
    tester,
  ) async {
    final service = PermissionFixture();
    service.grants.addAll({for (final s in DeviceSetting.values) s: 'Allowed'});
    service.grants[DeviceSetting.blockerAccessibility] = 'Not allowed';
    expect(await PermissionGate.prayerAccessGranted(service), isTrue);
    await tester.pumpWidget(
      MaterialApp(
        home: PermissionGate(
          service: service,
          granted: true,
          child: const Scaffold(body: Text('Destination')),
        ),
      ),
    );
    expect(find.text('Destination'), findsOneWidget);

    service.grants[DeviceSetting.exactAlarms] = 'Not allowed';
    expect(await PermissionGate.prayerAccessGranted(service), isFalse);
    service.failRead = true;
    expect(await PermissionGate.prayerAccessGranted(service), isFalse);
  });

  testWidgets('unknown grants offer retry instead of Enable', (tester) async {
    final service = PermissionFixture();
    service.grants.addAll({for (final s in DeviceSetting.values) s: 'Allowed'});
    service.grants[DeviceSetting.exactAlarms] = 'Could not check';
    await show(tester, service, () async {});
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Enable'), findsNothing);
  });

  testWidgets('Enable rechecks access granted since the screen was shown', (
    tester,
  ) async {
    final service = PermissionFixture();
    service.grants.addAll({for (final s in DeviceSetting.values) s: 'Allowed'});
    service.grants[DeviceSetting.exactAlarms] = 'Not allowed';
    await show(tester, service, () async {});
    service.grants[DeviceSetting.exactAlarms] = 'Allowed';
    await tester.ensureVisible(find.text('Enable'));
    await tester.tap(find.text('Enable'));
    await tester.pumpAndSettle();
    expect(service.requested, isEmpty);
  });
  testWidgets(
    'grant changed during disclosure skips opening Android settings',
    (tester) async {
      final service = PermissionFixture();
      service.grants[DeviceSetting.blockerAudioAccess] = 'Allowed';
      await show(tester, service, () async {}, scope: PermissionScope.blocker);
      await tester.ensureVisible(find.text('Enable'));
      await tester.tap(find.text('Enable'));
      await tester.pumpAndSettle();
      service.grants[DeviceSetting.blockerAccessibility] = 'Allowed';
      await tester.tap(find.text('Agree and continue'));
      await tester.pumpAndSettle();
      expect(service.requested, isEmpty);
    },
  );
  testWidgets(
    'automatic completion runs once across repeated lifecycle refreshes',
    (tester) async {
      final service = PermissionFixture();
      service.grants.addAll({
        for (final s in DeviceSetting.values) s: 'Allowed',
      });
      var completed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: PermissionSetupScreen(
            service: service,
            autoComplete: true,
            onCompleted: () async {
              completed++;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(completed, 1);
    },
  );
  testWidgets(
    'already allowed background battery access never shows its prompt',
    (tester) async {
      final service = PermissionFixture();
      service.grants.addAll({
        for (final s in DeviceSetting.values) s: 'Allowed',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: PermissionGate(
            service: service,
            child: const Scaffold(body: Text('Destination')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Background battery access'), findsNothing);
      expect(find.text('Destination'), findsOneWidget);
    },
  );

  testWidgets(
    'allowing background battery access advances automatically on return',
    (tester) async {
      final service = PermissionFixture();
      service.grants.addAll({
        for (final s in DeviceSetting.values) s: 'Allowed',
      });
      service.grants[DeviceSetting.batteryOptimisation] = 'Not allowed';
      await tester.pumpWidget(
        MaterialApp(
          home: PermissionGate(
            service: service,
            child: const Scaffold(body: Text('Destination')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Background battery access'), findsOneWidget);
      expect(find.text('Not now'), findsOneWidget);
      await tester.ensureVisible(find.text('Enable'));
      await tester.tap(find.text('Enable'));
      await tester.pumpAndSettle();
      expect(service.requested, [DeviceSetting.batteryOptimisation]);
      expect(find.text('Next'), findsNothing);
      service.grants[DeviceSetting.batteryOptimisation] = 'Allowed';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Next'), findsNothing);
      expect(find.text('Not now'), findsNothing);
      expect(find.text('Enable'), findsNothing);
      expect(find.text('Background battery access'), findsNothing);
      expect(find.text('Destination'), findsOneWidget);
    },
  );
}
