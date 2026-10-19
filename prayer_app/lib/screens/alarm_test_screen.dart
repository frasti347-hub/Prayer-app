import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import '../services/alarm_test_service.dart';
import '../state/heatmap_controller.dart';
import '../theme/prayer_theme.dart';
import 'heatmap_screen.dart';

class AlarmTestScreen extends StatefulWidget {
  const AlarmTestScreen({this.service, super.key});
  final AlarmTestService? service;
  @override
  State<AlarmTestScreen> createState() => _AlarmTestScreenState();
}

class _AlarmTestScreenState extends State<AlarmTestScreen> {
  late final _service = widget.service ?? AlarmTestService();
  final _password = TextEditingController();
  bool _unlocked = false, _busy = false;
  String? _message;
  bool _error = false;
  DateTime _date = DateTime.now();
  PrayerName _prayer = PrayerName.fajr;
  static const _labels = [
    'First reminder',
    'Second reminder',
    'Third reminder',
    '4+ reminders',
    'Missed',
  ];
  Future<void> _act(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
      if (mounted) {
        setState(() {
          _message = success;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'Could not complete this test. Check alarm permissions and try again.';
          _error = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final allowed = await _service.unlock(_password.text);
      if (mounted) {
        setState(() {
          _unlocked = allowed;
          _error = !allowed;
          _message = allowed ? null : 'Incorrect test password.';
        });
      }
      if (allowed) {
        _password.clear();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'Could not open test tools. Please try again.';
          _error = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _history() async {
    final controller = HeatmapController(
      loadPage: _service.loadPage,
      loadMissedCounts: _service.missedCounts,
    );
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            HeatmapScreen(controller: controller, isTestHistory: true),
      ),
    );
    controller.dispose();
  }

  @override
  void dispose() {
    _password.dispose();
    unawaited(_service.lock());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return const Scaffold(
        body: Center(child: Text('Test tools are unavailable.')),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Alarm test tools')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  _unlocked ? 'Test your prayer flow' : 'Unlock test tools',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Debug build only. Test responses stay in separate history on this phone and never upload to your account.',
                ),
                const SizedBox(height: 28),
                if (!_unlocked) ...[
                  TextField(
                    key: const Key('test-password'),
                    controller: _password,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Test password',
                    ),
                    onSubmitted: _busy ? null : (_) => _unlock(),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _unlock,
                    child: const Text('Unlock'),
                  ),
                ] else ...[
                  DropdownButtonFormField<PrayerName>(
                    initialValue: _prayer,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Prayer'),
                    items: [
                      for (final prayer in PrayerName.values)
                        DropdownMenuItem(
                          value: prayer,
                          child: Text(prayer.storedValue),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _prayer = value!),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(historyDateKey(_date)),
                    onPressed: _busy
                        ? null
                        : () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now(),
                            );
                            if (date != null && mounted) {
                              setState(() => _date = date);
                            }
                          },
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    icon: const Icon(Icons.alarm_add_outlined),
                    label: const Text('Ring test alarm in 10 seconds'),
                    onPressed: _busy
                        ? null
                        : () => _act(
                            () => _service.trigger(_prayer, _date),
                            'Test alarm scheduled. Lock the phone to check the alarm screen.',
                          ),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _act(_service.cancel, 'Test alarm stopped.'),
                    child: const Text('Cancel test alarm'),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Add a test response',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Choose a result, then open test history to see its color. Choosing another result replaces only this test entry.',
                  ),
                  const SizedBox(height: 16),
                  for (
                    var index = 0;
                    index < ResponseBucket.values.length;
                    index++
                  )
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _act(
                                () => _service.record(
                                  _date,
                                  _prayer,
                                  ResponseBucket.values[index],
                                ),
                                '${_prayer.storedValue} test response saved.',
                              ),
                        child: Text(_labels[index]),
                      ),
                    ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                            () => _service.record(_date, _prayer, null),
                            'Test entry removed.',
                          ),
                    child: const Text('Remove selected test entry'),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _history,
                    child: const Text('View test history'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            final clear = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Clear test history?'),
                                content: const Text(
                                  'This removes only test entries and cancels the test alarm.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Cancel'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Clear test history'),
                                  ),
                                ],
                              ),
                            );
                            if (clear == true) {
                              await _act(
                                _service.clear,
                                'Test history cleared.',
                              );
                            }
                          },
                    child: const Text('Clear all test history'),
                  ),
                ],
                if (_busy)
                  const LinearProgressIndicator(
                    semanticsLabel: 'Updating test',
                  ),
                if (_message != null && _message!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _message!,
                        style: TextStyle(
                          color: _error
                              ? PrayerColors.error
                              : PrayerColors.green,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
