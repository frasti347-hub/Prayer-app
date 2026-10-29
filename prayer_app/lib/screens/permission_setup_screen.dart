import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/device_settings_service.dart';
import '../services/permission_setup_service.dart';
import '../theme/prayer_theme.dart';
import '../widgets/auth_components.dart';
import '../widgets/social_blocker_disclosure.dart';

class _PermissionStep {
  const _PermissionStep(this.setting, this.title, this.reason, this.icon);
  final DeviceSetting setting;
  final String title;
  final String reason;
  final IconData icon;
}

const _steps = [
  _PermissionStep(
    DeviceSetting.locationPermission,
    'Location access',
    'Allow location access while using PrayerApp to calculate prayer times for where you are.',
    Icons.location_on_outlined,
  ),
  _PermissionStep(
    DeviceSetting.locationServices,
    'Location services',
    'Turn on your phone’s location services so PrayerApp can find your location.',
    Icons.my_location_outlined,
  ),
  _PermissionStep(
    DeviceSetting.notifications,
    'Notifications',
    'Allow notifications so PrayerApp can show prayer reminders.',
    Icons.notifications_outlined,
  ),
  _PermissionStep(
    DeviceSetting.exactAlarms,
    'Exact alarms',
    'Allow alarms and reminders so prayers can ring at their scheduled times.',
    Icons.alarm_outlined,
  ),
  _PermissionStep(
    DeviceSetting.fullScreenAlarms,
    'Full-screen alarms',
    'Allow full-screen alerts so you can see and respond to prayer alarms while your phone is locked.',
    Icons.fullscreen_outlined,
  ),
  _PermissionStep(
    DeviceSetting.displayOverApps,
    'Display over other apps',
    'Allow PrayerApp to show its alarm screen while you are using another app.',
    Icons.layers_outlined,
  ),
  _PermissionStep(
    DeviceSetting.blockerAccessibility,
    'Social app blocking',
    'Allow Accessibility access to cover selected social apps until the current prayer is confirmed. This access does not turn the blocker on; choose apps and enable it in Settings.',
    Icons.accessibility_new,
  ),
  _PermissionStep(
    DeviceSetting.blockerAudioAccess,
    'Social app audio pausing',
    'Allow Notification Access to pause supported media sessions from blocked apps, including background playback. Audio pausing is included with the blocker; without this access audio may continue.',
    Icons.volume_off_outlined,
  ),
  _PermissionStep(
    DeviceSetting.batteryOptimisation,
    'Background battery access',
    'Review battery restrictions and allow PrayerApp to run in the background for reliable reminders.',
    Icons.battery_saver_outlined,
  ),
];

/// One first-install flow; each special grant is still controlled by Android.
class PermissionSetupScreen extends StatefulWidget {
  const PermissionSetupScreen({
    required this.onCompleted,
    this.service,
    super.key,
  });
  final Future<void> Function() onCompleted;
  final PermissionSetupService? service;

  @override
  State<PermissionSetupScreen> createState() => _PermissionSetupScreenState();
}

class _PermissionSetupScreenState extends State<PermissionSetupScreen>
    with WidgetsBindingObserver {
  static const _skippedKey = 'permission_setup_skipped';
  final _preferences = SharedPreferencesAsync();
  late final PermissionSetupService _service;
  final _skipped = <String>{};
  DeviceSettingsSnapshot? _snapshot;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _generation = 0;

  bool _granted(_PermissionStep step) => const {
    'Allowed',
    'On',
    'Unrestricted',
  }.contains(_snapshot?.statuses[step.setting]);
  int get _index => _steps.indexWhere(
    (step) => !_granted(step) && !_skipped.contains(step.setting.name),
  );

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AndroidPermissionSetupService();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final skipped = await _preferences.getStringList(_skippedKey) ?? [];
      if (!mounted) return;
      _skipped.addAll(skipped);
      await _refresh();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not check permissions. Please try again.';
        });
      }
    }
  }

  Future<void> _refresh() async {
    final generation = ++_generation;
    try {
      final snapshot = await _service.read();
      if (!mounted || generation != _generation) return;
      setState(() {
        _snapshot = snapshot;
        _error = null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = 'Could not check permissions. Please try again.';
        _loading = false;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_loading) unawaited(_refresh());
  }

  Future<void> _enable([_PermissionStep? requestedStep]) async {
    if (_busy || (requestedStep == null && _index < 0)) return;
    final step = requestedStep ?? _steps[_index];
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (step.setting == DeviceSetting.blockerAccessibility ||
          step.setting == DeviceSetting.blockerAudioAccess) {
        final consent = await showSocialBlockerDisclosure(
          context,
          audio: step.setting == DeviceSetting.blockerAudioAccess,
        );
        if (!consent || !mounted) return;
      }
      await _service.request(step.setting);
      await _refresh();
      if (mounted && !_granted(step) && _error == null) {
        setState(
          () => _error =
              'Access is still off. You can enable it or choose Not now.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not open this permission. Please try again or choose Not now.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _skip() async {
    if (_busy || _index < 0) return;
    final step = _steps[_index];
    setState(() => _busy = true);
    try {
      await _preferences.setStringList(_skippedKey, [
        ..._skipped,
        step.setting.name,
      ]);
      if (mounted) {
        setState(() {
          _skipped.add(step.setting.name);
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save your choice. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onCompleted();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save setup. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = _index;
    final step = index < 0 ? null : _steps[index];
    return PopScope(
      canPop: false,
      child: AuthScaffold(
        showBack: false,
        children: [
          const SizedBox(height: 28),
          Text(
            'Set up PrayerApp',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          const Text(
            'A few permissions help prayer reminders and social app blocking work. We’ll guide you through them one at a time. You can skip any step.',
          ),
          const SizedBox(height: 32),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_snapshot == null) ...[
            Text(_error ?? 'Could not check permissions.'),
            const SizedBox(height: 16),
            PrimaryAction(label: 'Retry', onPressed: _busy ? null : _load),
          ] else if (step != null) ...[
            LinearProgressIndicator(value: index / _steps.length),
            const SizedBox(height: 16),
            Text(
              '${index + 1} of ${_steps.length}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 24),
            Icon(step.icon, color: PrayerColors.gold, size: 48),
            const SizedBox(height: 20),
            Text(step.title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text(step.reason),
            const SizedBox(height: 12),
            const Text(
              'Android may open a settings page. Enable access there, then return here to continue.',
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(_error!),
              ),
            const SizedBox(height: 24),
            PrimaryAction(label: 'Enable', onPressed: _busy ? null : _enable),
            TextButton(
              onPressed: _busy ? null : _skip,
              child: const Text('Not now'),
            ),
          ] else ...[
            const Icon(
              Icons.check_circle_outline,
              color: PrayerColors.gold,
              size: 48,
            ),
            const SizedBox(height: 20),
            Text(
              'Setup complete',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            const Text(
              'You can change these choices in Settings → Permissions or Social app blocker. Skipped access may limit reminders or blocking.',
            ),
            for (final item in _steps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Icon(
                      _granted(item)
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                      color: PrayerColors.gold,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.title),
                          Text(
                            _granted(item)
                                ? 'Enabled'
                                : _skipped.contains(item.setting.name)
                                ? 'Skipped'
                                : 'Not enabled',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (!_granted(item))
                      TextButton(
                        onPressed: _busy ? null : () => _enable(item),
                        child: const Text('Enable'),
                      ),
                  ],
                ),
              ),
            if (_error != null) Text(_error!),
            PrimaryAction(label: 'Continue', onPressed: _busy ? null : _finish),
          ],
          const SizedBox(height: 20),
          if (step != null || _snapshot == null)
            TextButton(
              onPressed: _busy || _loading ? null : _finish,
              child: const Text('Set up later'),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
