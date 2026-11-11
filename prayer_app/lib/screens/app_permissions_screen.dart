import 'package:flutter/material.dart';

import '../services/device_settings_service.dart';
import '../services/social_blocker_repository.dart';
import '../state/settings_controller.dart';
import '../widgets/artwork_page.dart';
import '../widgets/social_blocker_permissions.dart';

typedef _Permission = ({DeviceSetting setting, IconData icon, String title});

/// Everything PrayerApp asks the phone for. Each row opens its page in the
/// phone's settings, where the user turns it on or off.
class AppPermissionsScreen extends StatelessWidget {
  const AppPermissionsScreen({required this.controller, super.key});

  /// Shared with Settings, which rereads the statuses when the app resumes.
  final SettingsController controller;

  static const List<_Permission> _location = [
    (
      setting: DeviceSetting.locationPermission,
      icon: Icons.location_on_outlined,
      title: 'Location access',
    ),
    (
      setting: DeviceSetting.locationServices,
      icon: Icons.my_location_outlined,
      title: 'Location services',
    ),
  ];

  static const List<_Permission> _alarms = [
    (
      setting: DeviceSetting.notifications,
      icon: Icons.notifications_outlined,
      title: 'Notifications',
    ),
    (
      setting: DeviceSetting.exactAlarms,
      icon: Icons.alarm_outlined,
      title: 'Exact alarms',
    ),
    (
      setting: DeviceSetting.fullScreenAlarms,
      icon: Icons.fullscreen_outlined,
      title: 'Full-screen alarms',
    ),
    (
      setting: DeviceSetting.displayOverApps,
      icon: Icons.layers_outlined,
      title: 'Display over other apps',
    ),
    (
      setting: DeviceSetting.batteryOptimisation,
      icon: Icons.battery_saver_outlined,
      title: 'Background battery access',
    ),
  ];

  /// How many permissions are off, when the phone has said.
  static int missing(DeviceSettingsSnapshot snapshot) => [
    ..._location,
    ..._alarms,
  ].where((p) => _isOff(snapshot.statuses[p.setting])).length;

  static bool _isOff(String? status) =>
      status == 'Not allowed' || status == 'Off';

  Future<void> _open(BuildContext context, DeviceSetting setting) async {
    final opened = await controller.open(setting);
    final error = controller.errorMessage;
    if (!opened && error != null && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Widget _row(BuildContext context, _Permission permission) {
    final status = controller.snapshot.statuses[permission.setting];
    return PageTile(
      key: Key('setting-${permission.setting.name}'),
      icon: permission.icon,
      iconActive: !_isOff(status),
      title: permission.title,
      subtitle: status ?? 'Checking...',
      onTap: () => _open(context, permission.setting),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => ArtworkPage(
      title: 'App permissions',
      subtitle: 'Tap one to change it in your phone’s settings',
      showBack: true,
      body: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageSection(
            title: 'Location',
            children: [for (final p in _location) _row(context, p)],
          ),
          PageSection(
            title: 'Prayer alarms',
            children: [for (final p in _alarms) _row(context, p)],
          ),
          if (SocialBlockerRepository.supported)
            const SocialBlockerPermissions(),
          PageSection(
            title: 'Everything else',
            children: [
              PageTile(
                key: const Key('setting-appPermissions'),
                icon: Icons.shield_outlined,
                title: 'All app permissions',
                subtitle: 'Open PrayerApp in your phone’s settings',
                onTap: () => _open(context, DeviceSetting.appPermissions),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
