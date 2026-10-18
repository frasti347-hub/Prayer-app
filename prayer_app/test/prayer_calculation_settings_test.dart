import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_calculation_settings.dart';
import 'package:prayer_app/screens/settings_screen.dart';
import 'package:prayer_app/services/prayer_schedule_service.dart';
import 'package:prayer_app/state/settings_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

class PreviewSettingsController extends SettingsController {
  PreviewSettingsController()
    : super(scheduleService: PrayerScheduleService.instance) {
    calculationSettings = PrayerCalculationSettings(
      latitude: 24.8607,
      longitude: 67.0011,
      timeZone: 'Asia/Karachi',
      method: PrayerCalculationMethod.karachi,
    );
  }

  @override
  Future<void> refresh() async {}

  @override
  Future<void> setCalculation(
    PrayerCalculationMethod method,
    PrayerMadhab madhab,
  ) async {
    calculationSettings = calculationSettings!.withCalculation(method, madhab);
    notifyListeners();
  }
}

void main() {
  for (final scenario in [
    (const Size(390, 844), 1.0),
    (const Size(320, 568), 2.0),
  ]) {
    testWidgets(
      'calculation controls work at ${scenario.$1.width} with text scale ${scenario.$2}',
      (tester) async {
        final controller = PreviewSettingsController();
        addTearDown(controller.dispose);
        tester.view.physicalSize = scenario.$1;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = scenario.$2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          MaterialApp(
            theme: PrayerTheme.dark,
            home: SettingsScreen(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Asia/Karachi'), findsOneWidget);
        expect(find.text('Calculation method'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final madhab = find.byType(DropdownButtonFormField<PrayerMadhab>);
        await tester.ensureVisible(madhab);
        await tester.tap(madhab);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hanafi').last);
        await tester.pumpAndSettle();
        expect(
          controller.calculationSettings!.method,
          PrayerCalculationMethod.karachi,
        );
        expect(controller.calculationSettings!.madhab, PrayerMadhab.hanafi);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
