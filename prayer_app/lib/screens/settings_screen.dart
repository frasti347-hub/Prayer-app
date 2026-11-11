import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../services/device_settings_service.dart';
import '../data/prayer_calculation_settings.dart';
import '../services/prayer_schedule_service.dart';
import '../services/backend_services.dart';
import '../services/perf_trace.dart';
import '../state/settings_controller.dart';
import '../theme/prayer_theme.dart';
import '../widgets/prayer_navigation_bar.dart';
import '../widgets/prayer_components.dart';
import 'intro_screen.dart';
import 'alarm_test_screen.dart';
import '../services/prayer_alarm_service.dart';
import '../widgets/alarm_settings.dart';
import '../services/social_blocker_repository.dart';
import '../widgets/social_blocker_settings.dart';
import '../widgets/social_blocker_permissions.dart';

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
  // The last values read from the phone, shown at once when the tab reopens.
  static DeviceSettingsSnapshot? _lastSnapshot;
  static PrayerCalculationSettings? _lastCalculation;

  late final SettingsController _controller;

  @override
  void initState() {
    super.initState();
    final shared = widget.controller;
    final remembered = shared == null && _lastSnapshot != null;
    _controller =
        shared ??
        (SettingsController(
            scheduleService: PrayerScheduleService.instance,
            signOut: BackendServices.auth?.signOut,
          )
          ..snapshot = _lastSnapshot ?? const DeviceSettingsSnapshot()
          ..calculationSettings = _lastCalculation
          ..addListener(_remember));
    WidgetsBinding.instance.addObserver(this);
    PerfTrace.markDrawn(remembered ? 'settings_ready' : 'settings_first_frame');
    unawaited(
      _controller.refresh().whenComplete(
        () => PerfTrace.markDrawn('settings_ready'),
      ),
    );
  }

  void _remember() {
    _lastSnapshot = _controller.snapshot;
    _lastCalculation = _controller.calculationSettings;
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
    if (BackendServices.auth != null) return;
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
          onPressed: () =>
              showLicensePage(context: context, applicationName: 'PrayerApp'),
          child: const Text('Licenses'),
        ),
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
      body: SafeArea(
        bottom: false,
        child: PrayerContent(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PrayerPageHeader(
                  eyebrow: 'Make it your own',
                  title: 'Settings',
                  subtitle: 'Your prayer routine, on your terms.',
                ),
                if (_controller.scheduleService != null)
                  _section('Prayer calculation', [
                    ListTile(
                      key: const Key('update-prayer-location'),
                      leading: const Icon(
                        Icons.my_location_outlined,
                        color: PrayerColors.gold,
                      ),
                      title: const Text('Use current location'),
                      subtitle: Text(
                        _controller.calculationSettings?.timeZone ??
                            'Allow location access to calculate prayer times',
                      ),
                      trailing: _controller.isUpdatingSchedule
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                      onTap: _controller.isUpdatingSchedule
                          ? null
                          : () async {
                              await _controller.updatePrayerLocation();
                              if (mounted) _showError();
                            },
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          DropdownButtonFormField<PrayerCalculationMethod>(
                            key: ValueKey(
                              'calculation-${_controller.calculationSettings?.method.name}',
                            ),
                            initialValue:
                                _controller.calculationSettings?.method ??
                                PrayerCalculationMethod.muslimWorldLeague,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Calculation method',
                            ),
                            items: [
                              for (final method
                                  in PrayerCalculationMethod.values)
                                DropdownMenuItem(
                                  value: method,
                                  child: Text(
                                    method.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged:
                                _controller.isUpdatingSchedule ||
                                    _controller.calculationSettings == null
                                ? null
                                : (method) async {
                                    if (method == null) return;
                                    await _controller.setCalculation(
                                      method,
                                      _controller.calculationSettings!.madhab,
                                    );
                                    if (mounted) _showError();
                                  },
                          ),
                          const SizedBox(height: 20),
                          DropdownButtonFormField<PrayerMadhab>(
                            key: ValueKey(
                              'madhab-${_controller.calculationSettings?.madhab.name}',
                            ),
                            initialValue:
                                _controller.calculationSettings?.madhab ??
                                PrayerMadhab.shafi,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Asr calculation',
                            ),
                            items: [
                              for (final madhab in PrayerMadhab.values)
                                DropdownMenuItem(
                                  value: madhab,
                                  child: Text(madhab.label),
                                ),
                            ],
                            onChanged:
                                _controller.isUpdatingSchedule ||
                                    _controller.calculationSettings == null
                                ? null
                                : (madhab) async {
                                    if (madhab == null) return;
                                    await _controller.setCalculation(
                                      _controller.calculationSettings!.method,
                                      madhab,
                                    );
                                    if (mounted) _showError();
                                  },
                          ),
                        ],
                      ),
                    ),
                  ]),
                if (PrayerAlarmService.supported)
                  AlarmSettings(onChanged: _controller.refresh),
                if (SocialBlockerRepository.supported)
                  _section('Block Apps', [const SocialBlockerSettings()]),
                _section('Prayer & alarms', [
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
                  if (SocialBlockerRepository.supported)
                    const SocialBlockerPermissions(),
                  _setting(
                    DeviceSetting.locationPermission,
                    Icons.location_on_outlined,
                    'Location access',
                    'Allow location access to calculate prayer times',
                  ),
                  _setting(
                    DeviceSetting.locationServices,
                    Icons.my_location_outlined,
                    'Location services',
                    'Manage the phone’s location services',
                  ),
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
                    DeviceSetting.displayOverApps,
                    Icons.layers_outlined,
                    'Display over other apps',
                    'Show the alarm screen while using another app',
                  ),
                  _setting(
                    DeviceSetting.batteryOptimisation,
                    Icons.battery_saver_outlined,
                    'Background battery access',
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
                  if (kDebugMode)
                    ListTile(
                      key: const Key('open-alarm-test-tools'),
                      leading: const Icon(
                        Icons.science_outlined,
                        color: PrayerColors.gold,
                      ),
                      title: const Text('Alarm test tools'),
                      subtitle: const Text(
                        'Password required. Separate test history.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AlarmTestScreen(),
                        ),
                      ),
                    ),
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
    padding: const EdgeInsets.only(bottom: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: PrayerEyebrow(title),
        ),
        Material(
          color: PrayerColors.surface,
          borderRadius: BorderRadius.circular(22),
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
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: PrayerColors.raised,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 22, color: PrayerColors.gold),
      ),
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
