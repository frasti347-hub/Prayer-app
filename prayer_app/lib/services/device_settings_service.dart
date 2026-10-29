import 'package:flutter/services.dart';

enum DeviceSetting {
  locationPermission,
  locationServices,
  alarmVolume,
  dateTime,
  notifications,
  exactAlarms,
  fullScreenAlarms,
  displayOverApps,
  blockerAccessibility,
  blockerAudioAccess,
  batteryOptimisation,
  appPermissions,
}

class DeviceSettingsSnapshot {
  const DeviceSettingsSnapshot({this.statuses = const {}, this.appVersion});

  final Map<DeviceSetting, String> statuses;
  final String? appVersion;
}

abstract interface class DeviceSettingsService {
  Future<DeviceSettingsSnapshot> read();
  Future<void> open(DeviceSetting setting);
}

class AndroidDeviceSettingsService implements DeviceSettingsService {
  static const _channel = MethodChannel('prayer_app/device_settings');

  @override
  Future<DeviceSettingsSnapshot> read() async {
    final data =
        await _channel.invokeMapMethod<String, dynamic>('getStatus') ?? {};
    final statuses = <DeviceSetting, String>{};
    for (final setting in [
      DeviceSetting.locationPermission,
      DeviceSetting.notifications,
      DeviceSetting.exactAlarms,
      DeviceSetting.fullScreenAlarms,
      DeviceSetting.displayOverApps,
    ]) {
      final value = data[setting.name];
      if (value is bool) statuses[setting] = value ? 'Allowed' : 'Not allowed';
    }
    final location = data[DeviceSetting.locationServices.name];
    if (location is bool) {
      statuses[DeviceSetting.locationServices] = location ? 'On' : 'Off';
    }
    final battery = data[DeviceSetting.batteryOptimisation.name];
    if (battery is bool) {
      statuses[DeviceSetting.batteryOptimisation] = battery
          ? 'Unrestricted'
          : 'Optimised';
    }
    final volume = data[DeviceSetting.alarmVolume.name];
    if (volume is num) statuses[DeviceSetting.alarmVolume] = '$volume%';
    final zone = data[DeviceSetting.dateTime.name];
    if (zone is String) statuses[DeviceSetting.dateTime] = zone;
    return DeviceSettingsSnapshot(
      statuses: Map.unmodifiable(statuses),
      appVersion: data['version'] as String?,
    );
  }

  @override
  Future<void> open(DeviceSetting setting) =>
      _channel.invokeMethod<void>('openSetting', {'setting': setting.name});
}
