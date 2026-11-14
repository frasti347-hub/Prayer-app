import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../navigation/prayer_tab_route.dart';
import '../screens/app_permissions_screen.dart';
import '../services/device_settings_service.dart';
import '../services/prayer_alarm_service.dart';
import '../state/settings_controller.dart';
import '../theme/home_palette.dart';
import 'prayer_components.dart';

typedef AlarmAccessFix = Future<void> Function(Set<AlarmAccess> missing);

/// Tells the user on Home that prayer alarms cannot ring, and opens the
/// Android page that turns the missing access back on.
class AlarmAccessNotice extends StatefulWidget {
  const AlarmAccessNotice({
    required this.missing,
    this.fix,
    this.onFixed,
    super.key,
  });

  final Set<AlarmAccess> missing;

  /// Defaults to the Android prompt or settings page for [missing].
  final AlarmAccessFix? fix;
  final Future<void> Function()? onFixed;

  @override
  State<AlarmAccessNotice> createState() => _AlarmAccessNoticeState();
}

class _AlarmAccessNoticeState extends State<AlarmAccessNotice> {
  bool _busy = false;
  String? _error;

  @override
  void didUpdateWidget(AlarmAccessNotice old) {
    super.didUpdateWidget(old);
    // An error about the old access no longer describes this notice.
    if (!setEquals(old.missing, widget.missing)) _error = null;
  }

  bool get _notifications => widget.missing.contains(AlarmAccess.notifications);
  bool get _exact => widget.missing.contains(AlarmAccess.exactAlarms);

  String get _message {
    final what = _notifications && _exact
        ? 'Notifications and exact alarms are'
        : _notifications
        ? 'Notifications are'
        : 'Exact alarms are';
    return "Prayer alarms can't ring. $what off for PrayerApp.";
  }

  String get _action => _notifications && _exact
      ? 'Review permissions'
      : _notifications
      ? 'Allow notifications'
      : 'Allow exact alarms';

  Future<void> _openAndroid(Set<AlarmAccess> missing) async {
    if (missing.length > 1) {
      await Navigator.of(
        context,
      ).push(PrayerTabRoute<void>(builder: (_) => const _AlarmPermissions()));
    } else if (missing.contains(AlarmAccess.notifications)) {
      await PrayerAlarmService.instance.requestNotifications();
    } else {
      await AndroidDeviceSettingsService().open(DeviceSetting.exactAlarms);
    }
  }

  Future<void> _fix() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await (widget.fix ?? _openAndroid)(widget.missing);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open Android settings.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await widget.onFixed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: PrayerPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.notifications_off_outlined,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 12),
            Text(_message),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: palette.error)),
            ],
            TextButton(onPressed: _busy ? null : _fix, child: Text(_action)),
          ],
        ),
      ),
    );
  }
}

/// App permissions opened from Home, rereading Android's answers on resume.
class _AlarmPermissions extends StatefulWidget {
  const _AlarmPermissions();

  @override
  State<_AlarmPermissions> createState() => _AlarmPermissionsState();
}

class _AlarmPermissionsState extends State<_AlarmPermissions> {
  final _controller = SettingsController();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_controller.refresh()),
    );
    unawaited(_controller.refresh());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AppPermissionsScreen(controller: _controller);
}
