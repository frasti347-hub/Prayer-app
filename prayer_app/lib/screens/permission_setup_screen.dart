import 'dart:async';

import 'package:flutter/material.dart';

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
    'Open App battery usage in Android Settings and turn on Allow background usage, then return here.',
    Icons.battery_saver_outlined,
  ),
];

enum PermissionScope { prayer, blocker }

/// Checks current Android access on each entry, without a setup prompt when ready.
class PermissionGate extends StatefulWidget {
  const PermissionGate({required this.child, this.service, super.key});
  final Widget child;
  final PermissionSetupService? service;

  @override
  State<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends State<PermissionGate> {
  bool _completed = false;
  late final _service = widget.service ?? AndroidPermissionSetupService();

  @override
  Widget build(BuildContext context) => _completed || !_service.supported
      ? widget.child
      : PermissionSetupScreen(
          service: _service,
          autoComplete: true,
          onCompleted: () async {
            if (mounted) setState(() => _completed = true);
          },
        );
}

/// Each special grant remains controlled by Android.
class PermissionSetupScreen extends StatefulWidget {
  const PermissionSetupScreen({
    required this.onCompleted,
    this.service,
    this.scope = PermissionScope.prayer,
    this.autoComplete = false,
    this.onDeferred,
    super.key,
  });
  final Future<void> Function() onCompleted;
  final PermissionSetupService? service;
  final PermissionScope scope;
  final bool autoComplete;
  final Future<void> Function()? onDeferred;

  @override
  State<PermissionSetupScreen> createState() => _PermissionSetupScreenState();
}

class _PermissionSetupScreenState extends State<PermissionSetupScreen>
    with WidgetsBindingObserver {
  late final PermissionSetupService _service;
  final _skipped = <String>{};
  DeviceSettingsSnapshot? _snapshot;
  bool _loading = true;
  bool _busy = false;
  bool _finished = false;
  bool _batteryJustEnabled = false;
  String? _error;
  int _generation = 0;

  List<_PermissionStep> get _activeSteps => _steps.where((step) {
    final blocker =
        step.setting == DeviceSetting.blockerAccessibility ||
        step.setting == DeviceSetting.blockerAudioAccess;
    return blocker == (widget.scope == PermissionScope.blocker);
  }).toList();

  bool _granted(_PermissionStep step) => const {
    'Allowed',
    'On',
    'Unrestricted',
  }.contains(_snapshot?.statuses[step.setting]);
  int get _index => _activeSteps.indexWhere(
    (step) =>
        (_batteryJustEnabled &&
            step.setting == DeviceSetting.batteryOptimisation) ||
        (!_granted(step) && !_skipped.contains(step.setting.name)),
  );

  @override
  void initState() {
    super.initState();
    _service =
        widget.service ??
        AndroidPermissionSetupService(
          blockerOnly: widget.scope == PermissionScope.blocker,
        );
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  Future<void> _load() => _refresh();

  void _continueIfReady() {
    if (widget.autoComplete && _snapshot != null && _index < 0 && !_busy) {
      unawaited(_finish(deferred: _activeSteps.any((step) => !_granted(step))));
    }
  }

  Future<void> _refresh() async {
    final generation = ++_generation;
    try {
      final snapshot = await _service.read();
      if (!mounted || generation != _generation) return;
      const known = {
        'Allowed',
        'On',
        'Unrestricted',
        'Not allowed',
        'Off',
        'Optimised',
      };
      if (_activeSteps.any(
        (step) => !known.contains(snapshot.statuses[step.setting]),
      )) {
        throw StateError('Permission status unavailable');
      }
      final wasOnBattery =
          _snapshot != null &&
          _index >= 0 &&
          _activeSteps[_index].setting == DeviceSetting.batteryOptimisation;
      setState(() {
        _batteryJustEnabled =
            wasOnBattery &&
            const {
              'Allowed',
              'On',
              'Unrestricted',
            }.contains(snapshot.statuses[DeviceSetting.batteryOptimisation]);
        _snapshot = snapshot;
        _error = null;
        _loading = false;
      });
      _continueIfReady();
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _snapshot = null;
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
    final step = requestedStep ?? _activeSteps[_index];
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _refresh();
      if (!mounted || _snapshot == null || _granted(step)) return;
      if (step.setting == DeviceSetting.blockerAccessibility ||
          step.setting == DeviceSetting.blockerAudioAccess) {
        final consent = await showSocialBlockerDisclosure(
          context,
          audio: step.setting == DeviceSetting.blockerAudioAccess,
        );
        if (!consent || !mounted) return;
        await _refresh();
        if (!mounted || _snapshot == null || _granted(step)) return;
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
      if (mounted) {
        setState(() => _busy = false);
        _continueIfReady();
      }
    }
  }

  Future<void> _nextBattery() async {
    if (_busy) return;
    // Confirm access again before continuing in case it changed meanwhile.
    await _refresh();
    if (!mounted || _snapshot == null || !_batteryJustEnabled) return;
    setState(() => _batteryJustEnabled = false);
    _continueIfReady();
  }

  Future<void> _skip() async {
    if (_busy || _index < 0) return;
    final step = _activeSteps[_index];
    setState(() {
      _skipped.add(step.setting.name);
      _error = null;
    });
    _continueIfReady();
  }

  Future<void> _finish({bool deferred = false}) async {
    if (_busy || _finished) return;
    _finished = true;
    setState(() => _busy = true);
    try {
      await (deferred
          ? widget.onDeferred ?? widget.onCompleted
          : widget.onCompleted)();
    } catch (_) {
      if (mounted) {
        setState(() {
          _finished = false;
          _error = 'Could not save setup. Please try again.';
        });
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
    final step = index < 0 ? null : _activeSteps[index];
    final batteryConfirmation =
        _batteryJustEnabled &&
        step?.setting == DeviceSetting.batteryOptimisation;
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return PopScope(
      canPop: false,
      child: AuthScaffold(
        showBack: false,
        children: [
          const SizedBox(height: 28),
          Text(
            widget.scope == PermissionScope.blocker
                ? 'Set up social app blocking'
                : 'Set up PrayerApp',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          Text(
            widget.scope == PermissionScope.blocker
                ? 'Enable the access needed to block selected social apps and pause their audio.'
                : 'Enable the access needed for reliable prayer reminders. We will guide you through missing permissions one at a time.',
          ),
          const SizedBox(height: 32),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_snapshot == null) ...[
            Text(_error ?? 'Could not check permissions.'),
            const SizedBox(height: 16),
            PrimaryAction(label: 'Retry', onPressed: _busy ? null : _load),
          ] else if (step != null) ...[
            LinearProgressIndicator(value: index / _activeSteps.length),
            const SizedBox(height: 16),
            Text(
              '${index + 1} of ${_activeSteps.length}',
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
            if (batteryConfirmation) ...[
              const Text('Background battery access is enabled.'),
              const SizedBox(height: 12),
              PrimaryAction(
                label: 'Next',
                onPressed: _busy ? null : _nextBattery,
              ),
            ] else ...[
              PrimaryAction(label: 'Enable', onPressed: _busy ? null : _enable),
              TextButton(
                onPressed: _busy ? null : _skip,
                child: const Text('Not now'),
              ),
            ],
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
            for (final item in _activeSteps)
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
          if (!batteryConfirmation && (step != null || _snapshot == null))
            TextButton(
              onPressed: _busy || _loading
                  ? null
                  : () => _finish(deferred: true),
              child: const Text('Set up later'),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
