import 'package:flutter/material.dart';

import '../navigation/prayer_tab_route.dart';
import '../services/device_settings_service.dart';
import '../services/perf_trace.dart';
import '../services/prayer_alarm_service.dart';
import '../screens/alarms_screen.dart';
import 'artwork_page.dart';

class AlarmSettings extends StatefulWidget {
  const AlarmSettings({this.onChanged, super.key});
  final Future<void> Function()? onChanged;
  @override
  State<AlarmSettings> createState() => _AlarmSettingsState();
}

class _AlarmSettingsState extends State<AlarmSettings>
    with WidgetsBindingObserver {
  // The last status read, shown at once when Settings reopens.
  static AlarmDeliveryStatus? _lastStatus;
  AlarmDeliveryStatus? _status = _lastStatus;
  String? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      if (_status == null) {
        // Show the current access first; reconciling can only add alarms.
        final current = await PrayerAlarmService.instance.status();
        if (mounted) setState(() => _status = current);
      }
      PerfTrace.markDrawn('settings_reminders_ready');
      await PrayerAlarmService.instance.reconcile();
      final value = _lastStatus = await PrayerAlarmService.instance.status();
      await widget.onChanged?.call();
      if (mounted) {
        setState(() {
          _status = value;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not check reminders. Tap to retry.');
      }
    }
  }

  Future<void> _enable() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final status = await PrayerAlarmService.instance.status();
      if (!status.notifications) {
        await PrayerAlarmService.instance.requestNotifications();
      } else if (!status.exact) {
        await AndroidDeviceSettingsService().open(DeviceSetting.exactAlarms);
      } else if (!status.fullScreen) {
        await AndroidDeviceSettingsService().open(
          DeviceSetting.fullScreenAlarms,
        );
      } else if (!status.overlay) {
        await AndroidDeviceSettingsService().open(
          DeviceSetting.displayOverApps,
        );
      }
      await _refresh();
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'Could not enable reminders. Review Permissions below.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static final _inline = TextButton.styleFrom(
    padding: EdgeInsets.zero,
    minimumSize: const Size(0, 40),
    alignment: Alignment.centerLeft,
  );

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final message =
        _error ??
        (status == null
            ? 'Checking reminders...'
            : !status.notifications
            ? 'Allow notifications to see prayer alarms.'
            : !status.exact
            ? 'Allow exact alarms to ring at prayer time.'
            : status.error ??
                  (status.scheduled == 0
                      ? 'No prayer alarms queued. Review your alarms and prayer location.'
                      : status.fullScreen
                      ? 'Reminders ready. The alarm screen can appear when your phone is locked.'
                      : 'Reminders ready. Enable full-screen alarms for the lock-screen alarm view.'));
    final ready = _error == null && status != null && status.ready;
    final needsAction =
        status != null &&
        (!status.ready || !status.fullScreen || !status.overlay);
    // The same heading and panel as the other Settings sections.
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageSectionHeading(
            'Prayer reminders',
            padding: EdgeInsets.fromLTRB(4, 18, 4, 10),
          ),
          PagePanel(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 7,
                  ),
                  leading: PageIconTile(
                    ready
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    active: ready,
                  ),
                  title: const Text('Alarm status'),
                  subtitle: Text(message),
                ),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: LinearProgressIndicator(
                      semanticsLabel: 'Enabling reminders',
                    ),
                  ),
                if (needsAction || _error != null)
                  Padding(
                    // Lines up with the row's text, after the icon.
                    padding: const EdgeInsets.fromLTRB(68, 0, 16, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (status != null && !status.overlay)
                          Text(
                            'Allow display over other apps for the alarm screen to appear while you are using another app.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        if (needsAction)
                          TextButton(
                            style: _inline,
                            onPressed: _busy ? null : _enable,
                            child: Text(
                              !status.notifications
                                  ? 'Allow notifications'
                                  : !status.exact
                                  ? 'Allow exact alarms'
                                  : !status.fullScreen
                                  ? 'Allow full-screen alarms'
                                  : !status.overlay
                                  ? 'Allow display over other apps'
                                  : 'Refresh reminders',
                            ),
                          ),
                        if (_error != null)
                          TextButton(
                            style: _inline,
                            onPressed: _refresh,
                            child: const Text('Retry'),
                          ),
                      ],
                    ),
                  ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 7,
                  ),
                  leading: const PageIconTile(Icons.alarm_outlined),
                  title: const Text('Manage prayer alarms'),
                  subtitle: const Text(
                    'Upcoming alarms, timing and ringtone for each namaz',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    PrayerTabRoute<void>(builder: (_) => const AlarmsScreen()),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
