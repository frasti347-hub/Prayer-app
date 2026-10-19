import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/database_helper.dart';
import '../data/prayer_alarm.dart';
import '../data/prayer_calculation_settings.dart';
import '../data/prayer_values.dart';
import '../services/prayer_alarm_service.dart';
import '../services/prayer_schedule_service.dart';
import '../theme/prayer_theme.dart';
import '../widgets/prayer_components.dart';
import '../widgets/prayer_navigation_bar.dart';
import 'heatmap_screen.dart';
import 'settings_screen.dart';

class AlarmsScreen extends StatefulWidget {
  const AlarmsScreen({this.load, this.save, super.key});
  final Future<AlarmOverview> Function()? load;
  final Future<void> Function(PrayerAlarmConfig)? save;
  @override
  State<AlarmsScreen> createState() => _AlarmsScreenState();
}

class _AlarmsScreenState extends State<AlarmsScreen>
    with WidgetsBindingObserver {
  AlarmOverview? _overview;
  PrayerCalculationSettings? _location;
  String? _error;
  bool _loading = false;
  PrayerName? _saving;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      if (widget.load == null && PrayerAlarmService.supported) {
        await PrayerScheduleService.instance.refresh(DateTime.now());
        await PrayerAlarmService.instance.reconcile();
        _location = await DatabaseHelper.instance.getCalculationSettings();
      }
      final overview =
          await (widget.load?.call() ?? PrayerAlarmService.instance.overview());
      if (mounted) {
        setState(() {
          _overview = overview;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not load alarms. Check your prayer location in Settings, then retry.',
        );
      }
    } finally {
      _loading = false;
    }
  }

  DateTime _local(DateTime time) =>
      _location?.atLocation(time) ?? time.toLocal();
  String _time(DateTime time) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(_local(time)),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
  String _date(DateTime time) =>
      MaterialLocalizations.of(context).formatFullDate(_local(time));
  bool _sameDay(DateTime a, DateTime b) =>
      DateUtils.isSameDay(_local(a), _local(b));
  String _nextLabel(UpcomingPrayerAlarm alarm) {
    final now = DateTime.now();
    if (alarm.due.isBefore(now) && alarm.scheduled) return 'Due now';
    final local = _local(alarm.due);
    final today = _local(now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final day = DateUtils.isSameDay(local, today)
        ? 'Today'
        : DateUtils.isSameDay(local, tomorrow)
        ? 'Tomorrow'
        : MaterialLocalizations.of(context).formatShortDate(local);
    return '${alarm.scheduled ? '' : 'Planned · '}$day at ${_time(alarm.due)}';
  }

  UpcomingPrayerAlarm? _next(PrayerName prayer) {
    for (final alarm in _overview?.upcoming ?? <UpcomingPrayerAlarm>[]) {
      if (alarm.prayer == prayer && !alarm.followup) return alarm;
    }
    return null;
  }

  Future<void> _save(PrayerAlarmConfig config) async {
    setState(() => _saving = config.prayer);
    try {
      await (widget.save?.call(config) ??
          PrayerAlarmService.instance.savePrayerAlarm(config));
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save this alarm. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  Future<void> _edit(PrayerAlarmConfig config) async {
    final value = await Navigator.of(context).push<PrayerAlarmConfig>(
      MaterialPageRoute(
        builder: (_) => PrayerAlarmEditor(
          config: config,
          next: _next(config.prayer),
          formatTime: _time,
          save: widget.save ?? PrayerAlarmService.instance.savePrayerAlarm,
        ),
      ),
    );
    if (value != null) await _refresh();
  }

  void _openHistory() {
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const HeatmapScreen()),
    );
  }

  void _openSettings() {
    final navigator = Navigator.of(context);
    void home() => navigator.popUntil((route) => route.isFirst);
    void history() {
      home();
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const HeatmapScreen()),
      );
    }

    home();
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(onOpenHome: home, onOpenGrid: history),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overview = _overview;
    final queued = overview?.upcoming.where((a) => a.scheduled).toList() ?? [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alarms'),
        actions: [
          IconButton(
            onPressed: _refresh,
            tooltip: 'Refresh alarms',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: PrayerContent(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              children: [
                Text(
                  'Your prayer alarms',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Ring times follow your prayer schedule every day. Tap a namaz to change its timing, snooze or sound.',
                ),
                if (_location != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Times in ${_location!.timeZone}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 24),
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: const TextStyle(color: PrayerColors.error),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _refresh,
                      child: const Text('Retry'),
                    ),
                  ),
                ],
                if (overview == null && _error == null)
                  const Center(child: CircularProgressIndicator()),
                if (overview != null) ...[
                  for (final config in overview.preferences) _prayerRow(config),
                  const SizedBox(height: 32),
                  Text(
                    'Upcoming alarms',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  if (queued.isEmpty) ...[
                    const Text(
                      'No alarms are queued. Turn on a namaz above and check alarm permissions and your prayer location in Settings.',
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _openSettings,
                        child: const Text('Open Settings'),
                      ),
                    ),
                  ] else ...[
                    const Text(
                      'Your saved schedule covers the coming week and renews automatically.',
                    ),
                    const SizedBox(height: 16),
                    for (var i = 0; i < queued.length; i++) ...[
                      if (i == 0 || !_sameDay(queued[i].due, queued[i - 1].due))
                        Padding(
                          padding: const EdgeInsets.only(top: 16, bottom: 8),
                          child: Text(
                            _date(queued[i].due),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${queued[i].prayer.storedValue}${queued[i].followup ? ' follow-up' : ''} · ${_time(queued[i].due)}',
                        ),
                        subtitle: Text(
                          queued[i].followup
                              ? 'After your prayer confirmation'
                              : queued[i].snoozed
                              ? 'Snoozed alarm'
                              : queued[i].adjusted
                              ? 'Adjusted to stay before the prayer window ends'
                              : 'Prayer at ${_time(queued[i].prayerTime)}',
                        ),
                      ),
                      const Divider(),
                    ],
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: PrayerNavigationBar(
        activeTab: PrayerTab.alarms,
        onAlarms: () {},
        onHome: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onGrid: _openHistory,
        onSettings: _openSettings,
      ),
    );
  }

  Widget _prayerRow(PrayerAlarmConfig config) {
    final next = _next(config.prayer);
    final enabled = _saving == null;
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                title: Text(
                  config.prayer.storedValue,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${!config.enabled
                        ? 'Off'
                        : next == null
                        ? 'No upcoming time'
                        : _nextLabel(next)}\n${config.timingLabel} · ${config.snooze} min snooze',
                  ),
                ),
                onTap: enabled ? () => _edit(config) : null,
              ),
            ),
            if (_saving == config.prayer)
              const Padding(
                padding: EdgeInsets.all(16),
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              Semantics(
                label: '${config.prayer.storedValue} alarm',
                child: Switch(
                  value: config.enabled,
                  onChanged: enabled
                      ? (value) => _save(config.copyWith(enabled: value))
                      : null,
                ),
              ),
            IconButton(
              onPressed: enabled ? () => _edit(config) : null,
              tooltip: 'Edit ${config.prayer.storedValue} alarm',
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const Divider(),
      ],
    );
  }
}

class PrayerAlarmEditor extends StatefulWidget {
  const PrayerAlarmEditor({
    required this.config,
    required this.save,
    this.next,
    required this.formatTime,
    super.key,
  });
  final PrayerAlarmConfig config;
  final UpcomingPrayerAlarm? next;
  final String Function(DateTime) formatTime;
  final Future<void> Function(PrayerAlarmConfig) save;
  @override
  State<PrayerAlarmEditor> createState() => _PrayerAlarmEditorState();
}

class _PrayerAlarmEditorState extends State<PrayerAlarmEditor> {
  final _form = GlobalKey<FormState>();
  late PrayerAlarmConfig _value = widget.config;
  late int _direction = _value.offset.sign;
  late final _minutes = TextEditingController(
    text: '${_value.offset == 0 ? 10 : _value.offset.abs()}',
  );
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  int get _offset => _direction * (int.tryParse(_minutes.text) ?? 0);
  String get _preview {
    final next = widget.next;
    if (next == null) {
      return 'A preview will appear after your prayer location is set.';
    }
    final requested = next.prayerTime.add(Duration(minutes: _offset));
    final limit = next.end?.subtract(const Duration(minutes: 1));
    final due = limit != null && requested.isAfter(limit) ? limit : requested;
    return 'Prayer at ${widget.formatTime(next.prayerTime)}\nAlarm at ${widget.formatTime(due)}${next.sunrise == null ? '' : '\nSunrise at ${widget.formatTime(next.sunrise!)}'}${due != requested ? '\nThis delay reaches the end of the window. The alarm will ring one minute before it ends.' : ''}${next.snoozed ? '\nThe current snooze keeps its saved ring time. These timing changes apply to alarms that have not rung yet.' : ''}';
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final value = _value.copyWith(offset: _offset);
      await widget.save(value);
      if (mounted) Navigator.of(context).pop(value);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _error =
              error.message ?? 'Could not save this alarm. Please try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save this alarm. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${_value.prayer.storedValue} alarm')),
    body: SafeArea(
      child: PrayerContent(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Alarm enabled'),
                value: _value.enabled,
                onChanged: _busy
                    ? null
                    : (v) =>
                          setState(() => _value = _value.copyWith(enabled: v)),
              ),
              const SizedBox(height: 24),
              Text(
                'When to ring',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Choose minutes before or after prayer time. This difference stays the same when prayer times change.',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: _direction,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ring time'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('At prayer time')),
                  DropdownMenuItem(
                    value: -1,
                    child: Text('Before prayer time'),
                  ),
                  DropdownMenuItem(value: 1, child: Text('After prayer time')),
                ],
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _direction = v!),
              ),
              if (_direction != 0)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: TextFormField(
                    controller: _minutes,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Minutes',
                      helperText: '1 to 120 minutes',
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (v) =>
                        _direction == 0 ||
                            ((int.tryParse(v ?? '') ?? 0) >= 1 &&
                                (int.tryParse(v ?? '') ?? 999) <= 120)
                        ? null
                        : 'Enter 1 to 120 minutes.',
                  ),
                ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: PrayerColors.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_preview),
              ),
              if (_value.prayer == PrayerName.fajr)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Fajr delays and snoozes stay before sunrise. Longer delays adjust as the window changes.',
                  ),
                ),
              const SizedBox(height: 28),
              DropdownButtonFormField<int>(
                initialValue: _value.snooze,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Snooze duration'),
                items:
                    ({
                          1,
                          5,
                          10,
                          15,
                          20,
                          30,
                          40,
                          60,
                          90,
                          120,
                          _value.snooze,
                        }.toList()..sort())
                        .map(
                          (v) => DropdownMenuItem(
                            value: v,
                            child: Text('$v minutes'),
                          ),
                        )
                        .toList(),
                onChanged: _busy
                    ? null
                    : (v) =>
                          setState(() => _value = _value.copyWith(snooze: v)),
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ringtone'),
                subtitle: Text(_value.ringtoneName),
                trailing: const Icon(Icons.chevron_right),
                onTap: _busy
                    ? null
                    : () async {
                        final sound = await Navigator.of(context)
                            .push<AlarmRingtone>(
                              MaterialPageRoute(
                                builder: (_) => AlarmRingtoneScreen(
                                  selected: _value.ringtone,
                                ),
                              ),
                            );
                        if (mounted && sound != null) {
                          setState(
                            () => _value = _value.copyWith(
                              ringtone: sound.uri,
                              ringtoneName: sound.name,
                            ),
                          );
                        }
                      },
              ),
              if (_direction < 0)
                const Text(
                  'This is an early reminder. The prayer itself still starts at its scheduled time.',
                ),
              if (!_value.enabled)
                const Text(
                  'This alarm is off. Your settings will be kept for when you turn it on.',
                ),
            ],
          ),
        ),
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: const TextStyle(color: PrayerColors.error),
                  ),
                ),
              ),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving...' : 'Save alarm'),
            ),
          ],
        ),
      ),
    ),
  );
}

class AlarmRingtoneScreen extends StatefulWidget {
  const AlarmRingtoneScreen({required this.selected, super.key});
  final String selected;
  @override
  State<AlarmRingtoneScreen> createState() => _AlarmRingtoneScreenState();
}

class _AlarmRingtoneScreenState extends State<AlarmRingtoneScreen>
    with WidgetsBindingObserver {
  List<AlarmRingtone>? _sounds;
  String? _error, _playing;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    try {
      final sounds = await PrayerAlarmService.instance.ringtones();
      if (mounted) {
        setState(() {
          _sounds = sounds;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not load alarm sounds. Please try again.',
        );
      }
    }
  }

  Future<void> _stop() async {
    _timer?.cancel();
    try {
      await PrayerAlarmService.instance.stopRingtonePreview();
    } catch (_) {}
    if (mounted) setState(() => _playing = null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_stop());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(
      PrayerAlarmService.instance.stopRingtonePreview().catchError(
        (Object _) {},
      ),
    );
    super.dispose();
  }

  Future<void> _preview(AlarmRingtone sound) async {
    if (_playing == sound.uri) {
      await _stop();
      return;
    }
    try {
      await PrayerAlarmService.instance.previewRingtone(sound.uri);
      if (!mounted) return;
      setState(() {
        _playing = sound.uri;
        _error = null;
      });
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 8), () {
        if (mounted) setState(() => _playing = null);
      });
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.message ?? 'Could not preview this sound.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not preview this sound.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Alarm ringtone')),
    body: SafeArea(
      child: PrayerContent(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'Tap a sound to select it, then save the alarm. Use the play button to listen.',
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: PrayerColors.error)),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ],
            if (_sounds == null && _error == null)
              const Center(child: CircularProgressIndicator()),
            for (final sound in _sounds ?? <AlarmRingtone>[])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  sound.uri == widget.selected
                      ? Icons.check_circle_outline
                      : Icons.music_note_outlined,
                  color: sound.uri == widget.selected
                      ? PrayerColors.gold
                      : PrayerColors.secondary,
                ),
                selected: sound.uri == widget.selected,
                title: Text(sound.name),
                onTap: () async {
                  await _stop();
                  if (context.mounted) Navigator.of(context).pop(sound);
                },
                trailing: IconButton(
                  tooltip: _playing == sound.uri
                      ? 'Stop preview'
                      : 'Preview ${sound.name}',
                  icon: Icon(
                    _playing == sound.uri
                        ? Icons.stop_circle_outlined
                        : Icons.play_circle_outline,
                  ),
                  onPressed: () => _preview(sound),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
