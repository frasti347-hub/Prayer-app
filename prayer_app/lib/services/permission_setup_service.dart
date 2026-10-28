import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'device_settings_service.dart';
import 'prayer_alarm_service.dart';

abstract interface class PermissionSetupService {
  bool get supported;
  Future<DeviceSettingsSnapshot> read();
  Future<void> request(DeviceSetting setting);
}

/// Uses the same Android access checks and settings pages as Settings.
class AndroidPermissionSetupService implements PermissionSetupService {
  AndroidPermissionSetupService({DeviceSettingsService? deviceSettings})
    : _deviceSettings = deviceSettings ?? AndroidDeviceSettingsService();

  final DeviceSettingsService _deviceSettings;
  bool _locationPermanentlyDenied = false;

  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<DeviceSettingsSnapshot> read() => _deviceSettings.read();

  @override
  Future<void> request(DeviceSetting setting) async {
    if (setting == DeviceSetting.locationPermission) {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        _locationPermanentlyDenied = false;
      } else if (permission == LocationPermission.deniedForever ||
          _locationPermanentlyDenied) {
        await _deviceSettings.open(DeviceSetting.appPermissions);
      } else if (permission == LocationPermission.denied) {
        _locationPermanentlyDenied =
            await Geolocator.requestPermission() ==
            LocationPermission.deniedForever;
      }
    } else if (setting == DeviceSetting.notifications) {
      await PrayerAlarmService.instance.requestNotifications();
    } else {
      await _deviceSettings.open(setting);
    }
  }
}
