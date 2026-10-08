/// Shared current time from the phone's operating system, without network calls.
class AppClock {
  AppClock({DateTime Function()? deviceNow})
    : _deviceNow = deviceNow ?? DateTime.now;

  static final instance = AppClock();

  final DateTime Function() _deviceNow;
  DateTime now() => _deviceNow().toLocal();
}
