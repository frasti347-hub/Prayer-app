import 'package:flutter/widgets.dart';

/// Timing marks read from logcat by `tool/perf_trace.py`. Compiled out unless
/// the app is built with `--dart-define=PERF_TRACE=true`.
abstract final class PerfTrace {
  static const enabled = bool.fromEnvironment('PERF_TRACE');

  static void mark(String name) {
    if (!enabled) return;
    // ignore: avoid_print
    print('PRAYER_PERF $name ${DateTime.now().microsecondsSinceEpoch}');
  }

  /// Marks once the frame that follows this call has been drawn.
  static void markDrawn(String name) {
    if (!enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => mark(name));
    WidgetsBinding.instance.ensureVisualUpdate();
  }
}
