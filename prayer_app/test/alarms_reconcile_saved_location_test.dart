import 'package:prayer_app/data/prayer_calculation_settings.dart';

import 'support/alarms_reconcile_harness.dart';

void main() {
  testAlarmsScreenReconcilesOnce(
    'opening Alarms with a saved location reconciles once',
    savedLocation: PrayerCalculationSettings(
      latitude: 24.8607,
      longitude: 67.0011,
      timeZone: 'Asia/Karachi',
    ),
  );
}
