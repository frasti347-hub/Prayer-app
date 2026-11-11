import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sends the app to the background and brings it back, through the same
/// states Android reports, as when the user returns from the phone's settings.
void leaveAndReturn(WidgetTester tester) {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}
