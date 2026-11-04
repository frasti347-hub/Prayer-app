import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'device_settings_service.dart';
import 'prayer_alarm_service.dart';
import 'social_blocker_repository.dart';

abstract interface class PermissionSetupService {
  bool get supported;
  Future<DeviceSettingsSnapshot> read();
  Future<void> request(DeviceSetting setting);
}

/// Uses the same Android access checks and settings pages as Settings.
class AndroidPermissionSetupService implements PermissionSetupService {
  AndroidPermissionSetupService({
    DeviceSettingsService? deviceSettings,
    SocialBlockerRepository? socialBlocker,
    this.blockerOnly = false,
  }) : _deviceSettings = deviceSettings ?? AndroidDeviceSettingsService(),
       _socialBlocker = socialBlocker ?? SocialBlockerRepository();

  final bool blockerOnly;
  final DeviceSettingsService _deviceSettings;
  final SocialBlockerRepository _socialBlocker;
  bool _locationPermanentlyDenied = false;

  @override
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<DeviceSettingsSnapshot> read() async {
    final device = blockerOnly
        ? const DeviceSettingsSnapshot()
        : await _deviceSettings.read();
    final statuses = Map<DeviceSetting, String>.of(device.statuses);
    try {
      final blocker = await _socialBlocker.read();
      statuses[DeviceSetting.blockerAccessibility] = blocker.accessibility
          ? 'Allowed'
          : 'Not allowed';
      statuses[DeviceSetting.blockerAudioAccess] = blocker.audioAccess
          ? 'Allowed'
          : 'Not allowed';
    } catch (_) {
      statuses[DeviceSetting.blockerAccessibility] = 'Could not check';
      statuses[DeviceSetting.blockerAudioAccess] = 'Could not check';
    }
    return DeviceSettingsSnapshot(
      statuses: statuses,
      appVersion: device.appVersion,
    );
  }

  @override
  Future<void> request(DeviceSetting setting) async {
    if (setting == DeviceSetting.blockerAccessibility) {
      await _socialBlocker.openAccessibility();
    } else if (setting == DeviceSetting.blockerAudioAccess) {
      await _socialBlocker.openNotificationAccess();
    } else if (setting == DeviceSetting.locationPermission) {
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
