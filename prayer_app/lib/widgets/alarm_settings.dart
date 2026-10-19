import 'package:flutter/material.dart';

import '../services/device_settings_service.dart';
import '../services/prayer_alarm_service.dart';
import '../screens/alarms_screen.dart';

class AlarmSettings extends StatefulWidget {
  const AlarmSettings({this.onChanged, super.key});
  final Future<void> Function()? onChanged;
  @override
  State<AlarmSettings> createState() => _AlarmSettingsState();
}

class _AlarmSettingsState extends State<AlarmSettings>
    with WidgetsBindingObserver {
  AlarmDeliveryStatus? _status;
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
      await PrayerAlarmService.instance.reconcile();
      final value = await PrayerAlarmService.instance.status();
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

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Prayer reminders',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Text(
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
                              : 'Reminders ready. Enable full-screen alarms for the lock-screen alarm view.')),
          ),
          if (_busy)
            const LinearProgressIndicator(semanticsLabel: 'Enabling reminders'),
          if (status != null && (!status.ready || !status.fullScreen))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy ? null : _enable,
                child: Text(
                  !status.notifications
                      ? 'Allow notifications'
                      : !status.exact
                      ? 'Allow exact alarms'
                      : !status.fullScreen
                      ? 'Allow full-screen alarms'
                      : 'Refresh reminders',
                ),
              ),
            ),
          if (_error != null)
            TextButton(onPressed: _refresh, child: const Text('Retry')),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Manage prayer alarms'),
            subtitle: const Text(
              'Upcoming alarms, timing, snooze and ringtone for each namaz',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AlarmsScreen()),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            isExpanded: true,
            key: ValueKey('snooze-${status?.snooze}'),
            initialValue: status?.snooze ?? 10,
            decoration: const InputDecoration(
              labelText: 'Default snooze',
              helperText: 'For prayers without their own saved setting.',
            ),
            items: [
              for (final minutes in [5, 10, 15, 20, 30, 40, 60])
                DropdownMenuItem(
                  value: minutes,
                  child: Text(
                    '$minutes minutes',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: status == null
                ? null
                : (minutes) async {
                    if (minutes == null) return;
                    try {
                      await PrayerAlarmService.instance.setSnooze(minutes);
                      await _refresh();
                    } catch (_) {
                      if (mounted) {
                        setState(
                          () => _error = 'Could not save snooze duration. Please try again.',
                        );
                      }
                    }
                  },
          ),
        ],
      ),
    );
  }
}
