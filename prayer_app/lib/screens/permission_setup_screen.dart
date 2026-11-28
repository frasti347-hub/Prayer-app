import 'dart:async';

import 'package:flutter/material.dart';

import '../services/device_settings_service.dart';
import '../services/permission_setup_service.dart';
import '../theme/home_palette.dart';
import '../widgets/artwork_page.dart';
import '../widgets/auth_components.dart';
import '../widgets/prayer_components.dart';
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
    'Allow location access while using Praymate to calculate prayer times for where you are.',
    Icons.location_on_outlined,
  ),
  _PermissionStep(
    DeviceSetting.locationServices,
    'Location services',
    'Turn on your phone’s location services so Praymate can find your location.',
    Icons.my_location_outlined,
  ),
  _PermissionStep(
    DeviceSetting.notifications,
    'Notifications',
    'Allow notifications so Praymate can show prayer reminders.',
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
    'Allow Praymate to show its alarm screen while you are using another app.',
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

const _grantedStatuses = {'Allowed', 'On', 'Unrestricted'};

bool _isBlockerStep(_PermissionStep step) =>
    step.setting == DeviceSetting.blockerAccessibility ||
    step.setting == DeviceSetting.blockerAudioAccess;

/// Checks current Android access on each entry, without a setup prompt when ready.
class PermissionGate extends StatefulWidget {
  const PermissionGate({
    required this.child,
    this.service,
    this.granted = false,
    super.key,
  });
  final Widget child;
  final PermissionSetupService? service;

  /// A startup result from [prayerAccessGranted], which skips the first check.
  final bool granted;

  /// Whether every prayer permission is granted, so setup has nothing to ask.
  static Future<bool> prayerAccessGranted([
    PermissionSetupService? service,
  ]) async {
    try {
      final statuses =
          (await (service ?? AndroidPermissionSetupService()).read()).statuses;
      return _steps
          .where((step) => !_isBlockerStep(step))
          .every((step) => _grantedStatuses.contains(statuses[step.setting]));
    } catch (_) {
      return false;
    }
  }

  @override
  State<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends State<PermissionGate> {
  late bool _completed = widget.granted;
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

class _PermissionSetupScreenState extends State<PermissionSetupScreen> {
  late final AppLifecycleListener _lifecycle;
  late final PermissionSetupService _service;
  final _skipped = <String>{};
  DeviceSettingsSnapshot? _snapshot;
  bool _loading = true;
  bool _busy = false;
  bool _finished = false;
  String? _error;
  int _generation = 0;

  bool get _canDefer => widget.scope == PermissionScope.blocker;

  List<_PermissionStep> get _activeSteps => _steps
      .where(
        (step) =>
            _isBlockerStep(step) == (widget.scope == PermissionScope.blocker),
      )
      .toList();

  bool _granted(_PermissionStep step) =>
      _grantedStatuses.contains(_snapshot?.statuses[step.setting]);
  int get _index => _activeSteps.indexWhere(
    (step) => !_granted(step) && !_skipped.contains(step.setting.name),
  );

  @override
  void initState() {
    super.initState();
    _service =
        widget.service ??
        AndroidPermissionSetupService(
          blockerOnly: widget.scope == PermissionScope.blocker,
        );
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (!_loading) unawaited(_refresh());
      },
    );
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
      setState(() {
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
          () => _error = _canDefer
              ? 'Access is still off. You can enable it or choose Not now.'
              : 'Access is still off. Enable it to continue.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = _canDefer
              ? 'Could not open this permission. Please try again or choose Not now.'
              : 'Could not open this permission. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _continueIfReady();
      }
    }
  }

  Future<void> _skip() async {
    if (!_canDefer || _busy || _index < 0) return;
    final step = _activeSteps[_index];
    setState(() {
      _skipped.add(step.setting.name);
      _error = null;
    });
    _continueIfReady();
  }

  Future<void> _finish({bool deferred = false}) async {
    if (_busy || _finished) return;
    if (deferred ? !_canDefer : _snapshot == null || _index >= 0) return;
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
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = _index;
    final step = index < 0 ? null : _activeSteps[index];
    return PopScope(
      canPop: false,
      child: ArtworkPage(
        header: const PrayerBrand(),
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
        body: (context) {
          final text = Theme.of(context).textTheme;
          if (_loading) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.scope == PermissionScope.blocker
                    ? 'Set up social app blocking'
                    : 'Set up Praymate',
                style: text.headlineMedium,
              ),
              const SizedBox(height: 20),
              if (_snapshot == null) ...[
                Text(_error ?? 'Could not check permissions.'),
                const SizedBox(height: 16),
                PrimaryAction(label: 'Retry', onPressed: _busy ? null : _load),
              ] else if (step != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: index / _activeSteps.length,
                    minHeight: 5,
                    color: HomePalette.of(context).action,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${index + 1} of ${_activeSteps.length}',
                  style: text.bodySmall,
                ),
                const SizedBox(height: 18),
                PagePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PageIconTile(step.icon, size: 52),
                      const SizedBox(height: 16),
                      Text(step.title, style: text.headlineSmall),
                      const SizedBox(height: 10),
                      Text(step.reason, style: text.bodyMedium),
                      const SizedBox(height: 10),
                      Text(
                        'Android may open a settings page. Enable access there, then return here to continue.',
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(_error!),
                  ),
                const SizedBox(height: 22),
                PrimaryAction(
                  label: 'Enable',
                  onPressed: _busy ? null : _enable,
                ),
                if (_canDefer)
                  TextButton(
                    onPressed: _busy ? null : _skip,
                    child: const Text('Not now'),
                  ),
              ] else ...[
                PagePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const PageIconTile(Icons.check_rounded, size: 52),
                      const SizedBox(height: 16),
                      Text('Setup complete', style: text.headlineSmall),
                      const SizedBox(height: 10),
                      Text(
                        _canDefer
                            ? 'You can change these choices in Settings → Permissions or Social app blocker. Skipped access may limit reminders or blocking.'
                            : 'You can review these permissions in Settings → App permissions.',
                        style: text.bodyMedium,
                      ),
                      for (final item in _activeSteps)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Row(
                            children: [
                              PageIconTile(
                                _granted(item)
                                    ? Icons.check_rounded
                                    : Icons.info_outline,
                                active: _granted(item),
                              ),
                              const SizedBox(width: 14),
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
                                      style: text.bodySmall,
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
                    ],
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(_error!),
                  ),
                const SizedBox(height: 22),
                PrimaryAction(
                  label: 'Continue',
                  onPressed: _busy ? null : _finish,
                ),
              ],
              const SizedBox(height: 12),
              if (_canDefer && (step != null || _snapshot == null))
                TextButton(
                  onPressed: _busy || _loading
                      ? null
                      : () => _finish(deferred: true),
                  child: const Text('Set up later'),
                ),
            ],
          );
        },
      ),
    );
  }
}
