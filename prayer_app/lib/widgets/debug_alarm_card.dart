import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/debug_alarm_service.dart';

class DebugAlarmCard extends StatefulWidget {
  const DebugAlarmCard({required this.onOpenSettings, super.key});
  final VoidCallback onOpenSettings;

  @override
  State<DebugAlarmCard> createState() => _DebugAlarmCardState();
}

class _DebugAlarmCardState extends State<DebugAlarmCard> {
  late final AppLifecycleListener _lifecycle;
  final _service = DebugAlarmService();
  Map<Object?, Object?> _status = {};
  String? _error;
  bool _busy = false;
  bool _loading = false;
  // Only a failed status check clears itself; action errors stay until the next action.
  static const _checkFailed = 'Could not check the test alarm.';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_refresh()));
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final status = await _service.status();
      if (mounted) {
        setState(() {
          _status = status;
          if (_error == _checkFailed) _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = _checkFailed);
    } finally {
      _loading = false;
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      await _refresh();
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.message ?? 'Could not update the test alarm.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not update the test alarm. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setTime() async {
    final due = _status['due'] as num?;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        due == null
            ? DateTime.now().add(const Duration(minutes: 1))
            : DateTime.fromMillisecondsSinceEpoch(due.toInt()),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (time == null || !mounted) return;
    final now = DateTime.now();
    var at = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (!at.isAfter(now)) {
      at = DateTime(now.year, now.month, now.day + 1, time.hour, time.minute);
    }
    await _run(() => _service.schedule(at));
  }

  String get _label {
    if (_status['status'] == 'firing') return 'Ringing';
    if (_status['status'] != 'pending') return 'Not scheduled';
    final due = _status['due'] as num?;
    if (due == null) return 'Not scheduled';
    final at = DateTime.fromMillisecondsSinceEpoch(due.toInt());
    final day = DateUtils.isSameDay(at, DateTime.now()) ? 'Today' : 'Tomorrow';
    final clock = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(at), alwaysUse24HourFormat: true);
    return '$day at $clock${_status['scheduled'] == true ? '' : ' · Not queued'}';
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(top: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Test alarm', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(_label),
          const SizedBox(height: 8),
          const Text(
            'Temporary test alarm · Uses this device’s clock. Each set time rings once.',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy || _active ? null : _setTime,
                icon: const Icon(Icons.schedule),
                label: const Text('Set time'),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : () => _run(_service.ringNow),
                icon: const Icon(Icons.alarm),
                label: const Text('Ring now'),
              ),
            ],
          ),
          if (_active)
            Text(
              'Delays: ${_status['delays'] ?? 0}. Use the alarm screen to pray or choose your next reminder.',
            ),
          if (_error != null || _status['error'] != null) ...[
            const SizedBox(height: 8),
            Text(
              _error ?? _status['error'] as String,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              onPressed: widget.onOpenSettings,
              child: const Text('Open alarm settings'),
            ),
          ],
        ],
      ),
    ),
  );

  bool get _active =>
      _status['status'] == 'firing' || _status['active'] == true;
}
