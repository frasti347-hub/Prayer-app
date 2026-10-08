import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/services/app_clock.dart';

void main() {
  test('reads the device clock again so time changes are reflected', () {
    var deviceTime = DateTime(2026, 10, 8, 12);
    final clock = AppClock(deviceNow: () => deviceTime);
    expect(clock.now(), deviceTime);
    deviceTime = DateTime(2026, 10, 8, 17);
    expect(clock.now(), deviceTime);
  });

  test('returns local time while preserving the current instant', () {
    final deviceTime = DateTime.utc(2026, 10, 8, 18);
    final clock = AppClock(deviceNow: () => deviceTime);
    final current = clock.now();
    expect(current.isUtc, isFalse);
    expect(current.isAtSameMomentAs(deviceTime), isTrue);
  });
}
