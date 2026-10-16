import 'dart:async';

import 'package:flutter/material.dart';

import '../services/device_settings_service.dart';
import '../state/settings_controller.dart';
import '../theme/prayer_theme.dart';
import '../widgets/prayer_navigation_bar.dart';
import 'intro_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    this.controller,
    this.onOpenHome,
    this.onOpenGrid,
    super.key,
  });

  final SettingsController? controller;
  final VoidCallback? onOpenHome;
  final VoidCallback? onOpenGrid;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  late final SettingsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? SettingsController();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_controller.refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_controller.refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _showError() {
    final error = _controller.errorMessage;
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _open(DeviceSetting setting) async {
    final opened = await _controller.open(setting);
    if (mounted && !opened) _showError();
  }

  Future<void> _logOut() async {
    final completed = await _controller.logOut();
    if (!mounted) return;
    if (!completed) {
      _showError();
      return;
    }
    // Remove private screens from the back stack without deleting prayer data
    // or the onboarding completion flag.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const IntroScreen()),
      (_) => false,
    );
  }

  void _about() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('About PrayerApp'),
      content: Text(
        'PrayerApp${_controller.snapshot.appVersion == null ? '' : '\nVersion ${_controller.snapshot.appVersion}'}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
        ),
        backgroundColor: PrayerColors.background,
        foregroundColor: PrayerColors.text,
        scrolledUnderElevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _section('Prayer & alarms', [
              _setting(
                DeviceSetting.locationServices,
                Icons.location_on_outlined,
                'Location services',
                'Manage the phone’s location services',
              ),
              _setting(
                DeviceSetting.alarmVolume,
                Icons.volume_up_outlined,
                'Alarm volume',
                'Adjust the phone’s alarm volume',
              ),
              _setting(
                DeviceSetting.dateTime,
                Icons.schedule_outlined,
                'Date & time',
                'Manage automatic time and timezone',
              ),
            ]),
            _section('Permissions', [
              _setting(
                DeviceSetting.notifications,
                Icons.notifications_outlined,
                'Notifications',
                'Allow prayer reminder notifications',
              ),
              _setting(
                DeviceSetting.exactAlarms,
                Icons.alarm_outlined,
                'Exact alarms',
                'Allow alarms at their scheduled times',
              ),
              _setting(
                DeviceSetting.fullScreenAlarms,
                Icons.fullscreen_outlined,
                'Full-screen alarms',
                'Allow alarms over the lock screen',
              ),
              _setting(
                DeviceSetting.batteryOptimisation,
                Icons.battery_saver_outlined,
                'Battery optimisation',
                'Review background battery restrictions',
              ),
              _setting(
                DeviceSetting.appPermissions,
                Icons.shield_outlined,
                'App permissions',
                'Review this app’s permissions',
              ),
            ]),
            _section('App', [
              ListTile(
                leading: const Icon(
                  Icons.info_outline,
                  color: PrayerColors.gold,
                ),
                title: const Text('About'),
                subtitle: _controller.snapshot.appVersion == null
                    ? null
                    : Text('Version ${_controller.snapshot.appVersion}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _about,
              ),
            ]),
            _section('Account', [
              ListTile(
                key: const Key('settings-logout'),
                leading: const Icon(
                  Icons.logout_outlined,
                  color: PrayerColors.gold,
                ),
                title: const Text('Log out'),
                trailing: _controller.isLoggingOut
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: _controller.isLoggingOut ? null : _logOut,
              ),
            ]),
          ],
        ),
      ),
      bottomNavigationBar: PrayerNavigationBar(
        activeTab: PrayerTab.settings,
        onHome: widget.onOpenHome ?? () => Navigator.of(context).maybePop(),
        onGrid: widget.onOpenGrid ?? () {},
        onSettings: () {},
      ),
    ),
  );

  Widget _section(String title, List<Widget> rows) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              color: PrayerColors.secondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Material(
          color: PrayerColors.surface,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: PrayerColors.border,
                  ),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    ),
  );

  Widget _setting(
    DeviceSetting setting,
    IconData icon,
    String title,
    String hint,
  ) {
    final status = _controller.snapshot.statuses[setting];
    return ListTile(
      key: Key('setting-${setting.name}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      leading: Icon(icon, color: PrayerColors.gold),
      title: Text(
        title,
        style: const TextStyle(fontSize: 16, color: PrayerColors.text),
      ),
      subtitle: Text(
        status == null ? hint : '$hint\n$status',
        style: const TextStyle(fontSize: 13, color: PrayerColors.secondary),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(setting),
    );
  }
}
