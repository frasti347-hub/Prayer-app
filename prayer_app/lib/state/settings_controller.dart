import 'package:flutter/foundation.dart';

import '../services/device_settings_service.dart';
import '../data/prayer_calculation_settings.dart';
import '../services/app_clock.dart';
import '../services/auth_service.dart';
import '../services/prayer_location_service.dart';
import '../services/prayer_schedule_service.dart';

class SettingsController extends ChangeNotifier {
  SettingsController({
    DeviceSettingsService? service,
    this.signOut,
    this.removeAccount,
    this.scheduleService,
  }) : _service = service ?? AndroidDeviceSettingsService();

  final DeviceSettingsService _service;
  final PrayerScheduleService? scheduleService;
  PrayerCalculationSettings? calculationSettings;
  bool isUpdatingSchedule = false;

  /// Changes after every schedule update, so pickers drop a choice that failed.
  int scheduleRevision = 0;
  // Supply the authentication SDK's sign-out operation when accounts are wired.
  final Future<void> Function()? signOut;
  // Deletes the signed-in account. Null when account services are off.
  final Future<void> Function()? removeAccount;
  DeviceSettingsSnapshot snapshot = const DeviceSettingsSnapshot();
  String? errorMessage;
  bool isLoggingOut = false;
  bool isDeletingAccount = false;
  Future<void>? _refreshing;
  bool _refreshAgain = false;
  bool _opening = false;
  bool _disposed = false;

  /// A resume from Android settings can land during an older read, so it
  /// queues one more read instead of being dropped.
  Future<void> refresh() {
    if (_disposed) return Future.value();
    final active = _refreshing;
    if (active != null) {
      _refreshAgain = true;
      return active;
    }
    return _refreshing = () async {
      do {
        _refreshAgain = false;
        await _read();
      } while (_refreshAgain && !_disposed);
    }().whenComplete(() => _refreshing = null);
  }

  Future<void> _read() async {
    try {
      final result = await _service.read();
      if (!_disposed) {
        snapshot = result;
        notifyListeners();
      }
    } catch (_) {
      // Unknown permission state must not be displayed as granted or denied.
    } finally {
      if (scheduleService != null) {
        try {
          final settings = await scheduleService!.database
              .getCalculationSettings();
          if (!_disposed) calculationSettings = settings;
        } catch (_) {
          if (!_disposed) {
            errorMessage = 'Could not load prayer calculation settings.';
          }
        }
      }
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> updatePrayerLocation() => _updateSchedule(() async {
    final scheduler = scheduleService;
    if (scheduler == null) return;
    calculationSettings = await scheduler.retryLocation(
      AppClock.instance.now(),
    );
    final error = scheduler.locationError;
    if (error != null) throw error;
  });

  Future<void> setCalculation(
    PrayerCalculationMethod method,
    PrayerMadhab madhab,
  ) => _updateSchedule(() async {
    final scheduler = scheduleService;
    if (scheduler == null) return;
    try {
      await scheduler.saveCalculation(method, madhab, AppClock.instance.now());
    } finally {
      // The choice can be saved before a later alarm step fails, so always
      // show what is stored rather than what was requested.
      try {
        final stored = await scheduler.database.getCalculationSettings();
        if (!_disposed) calculationSettings = stored;
      } catch (_) {
        // Keep the last known choice; the update error is reported below.
      }
    }
  });

  Future<void> _updateSchedule(Future<void> Function() action) async {
    if (_disposed || isUpdatingSchedule) return;
    isUpdatingSchedule = true;
    errorMessage = null;
    notifyListeners();
    try {
      await action();
    } catch (error) {
      if (!_disposed) {
        errorMessage = error is PrayerLocationException
            ? error.message
            : 'Could not update prayer times. Please try again.';
      }
    } finally {
      isUpdatingSchedule = false;
      scheduleRevision++;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> open(DeviceSetting setting) async {
    if (_opening || _disposed) return false;
    _opening = true;
    try {
      await _service.open(setting);
      errorMessage = null;
      return true;
    } catch (_) {
      errorMessage = 'Couldn’t open this setting. Please try again.';
      return false;
    } finally {
      _opening = false;
    }
  }

  Future<bool> logOut() async {
    if (isLoggingOut || _disposed) return false;
    isLoggingOut = true;
    notifyListeners();
    try {
      if (signOut != null) {
        await signOut!();
      } else if (kReleaseMode) {
        // Never imply a real session ended without signing out of the backend.
        throw StateError('An authentication sign-out service is required.');
      }
      errorMessage = null;
      return true;
    } catch (_) {
      errorMessage = 'Couldn’t log out. Please try again.';
      return false;
    } finally {
      isLoggingOut = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> deleteAccount() async {
    final remove = removeAccount;
    if (remove == null || isDeletingAccount || isLoggingOut || _disposed) {
      return false;
    }
    isDeletingAccount = true;
    notifyListeners();
    try {
      await remove();
      errorMessage = null;
      return true;
    } on AccountServerException catch (error) {
      final code = error.code == null ? '' : ' (error ${error.code})';
      errorMessage =
          'The server couldn’t delete your account$code. Please try again later.';
      return false;
    } catch (_) {
      errorMessage =
          'Couldn’t delete your account. Check your connection and try again.';
      return false;
    } finally {
      isDeletingAccount = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
