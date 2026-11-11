import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/prayer_alarm.dart';
import '../data/prayer_calculation_settings.dart';
import '../data/prayer_values.dart';
import '../navigation/prayer_tab_route.dart';
import '../services/prayer_alarm_service.dart';
import '../services/debug_alarm_service.dart';
import '../services/perf_trace.dart';
import '../services/prayer_schedule_service.dart';
import '../theme/prayer_theme.dart';
import '../widgets/prayer_components.dart';
import '../widgets/prayer_navigation_bar.dart';
import '../widgets/alarm_time_picker.dart';
import '../widgets/alarm_components.dart';
import '../widgets/debug_alarm_card.dart';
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
  // The last alarms read from the phone, shown at once when the tab reopens.
  static AlarmOverview? _lastOverview;
  static PrayerCalculationSettings? _lastLocation;

  bool get _live => widget.load == null && PrayerAlarmService.supported;
  late AlarmOverview? _overview = _live ? _lastOverview : null;
  late PrayerCalculationSettings? _location = _live ? _lastLocation : null;
  String? _error;
  bool _loading = false;
  PrayerName? _saving;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PerfTrace.markDrawn(
      _overview == null ? 'alarms_first_frame' : 'alarms_ready',
    );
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
      if (_live) {
        if (_overview == null) {
          // Show what is already scheduled without waiting for the reconcile.
          try {
            _location = await PrayerScheduleService.instance.database
                .getCalculationSettings();
            await _show();
          } catch (_) {
            // The reconciled read below reports what went wrong.
          }
        }
        // Building schedules reconciles alarms through onSchedulesChanged.
        _location = await PrayerScheduleService.instance.refresh(
          DateTime.now(),
        );
        if (_location == null) await PrayerAlarmService.instance.reconcile();
      }
      await _show();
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

  Future<void> _show() async {
    final overview =
        await (widget.load?.call() ?? PrayerAlarmService.instance.overview());
    if (_live) {
      _lastOverview = overview;
      _lastLocation = _location;
    }
    if (!mounted) return;
    setState(() {
      _overview = overview;
      _error = null;
    });
    PerfTrace.markDrawn('alarms_ready');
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
          toLocal: _local,
          save: widget.save ?? PrayerAlarmService.instance.savePrayerAlarm,
        ),
      ),
    );
    if (value != null) await _refresh();
  }

  void _openHistory() {
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    navigator.push(PrayerTabRoute<void>(builder: (_) => const HeatmapScreen()));
  }

  void _openSettings() {
    final navigator = Navigator.of(context);
    void home() => navigator.popUntil((route) => route.isFirst);
    void history() {
      home();
      navigator.push(
        PrayerTabRoute<void>(builder: (_) => const HeatmapScreen()),
      );
    }

    home();
    navigator.push(
      PrayerTabRoute<void>(
        builder: (_) => SettingsScreen(onOpenHome: home, onOpenGrid: history),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overview = _overview;
    final queued = overview?.upcoming.where((a) => a.scheduled).toList() ?? [];
    queued.sort((a, b) => a.due.compareTo(b.due));
    final active = overview?.preferences.where((p) => p.enabled).length ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alarms'),
        actions: [
          IconButton(
            onPressed: _refresh,
            tooltip: 'Refresh alarms',
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: PrayerContent(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                const PrayerPageHeader(
                  eyebrow: 'YOUR DAILY SCHEDULE',
                  title: 'Prayer alarms',
                ),
                if (_error != null) ...[
                  AlarmPanel(child: AlarmNotice(_error!, error: true)),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _refresh,
                      child: const Text('Retry'),
                    ),
                  ),
                ],
                if (overview == null && _error == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Loading alarms',
                      ),
                    ),
                  ),
                if (overview != null) ...[
                  _nextAlarmPanel(queued),
                  AlarmSectionHeading(
                    'Daily alarms',
                    detail:
                        '$active of ${overview.preferences.length} enabled. Tap a prayer to edit.',
                  ),
                  for (final config in overview.preferences) _prayerRow(config),
                  const AlarmSectionHeading('Upcoming alarms'),
                  if (queued.isEmpty)
                    AlarmPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.event_available_outlined,
                            color: PrayerColors.gold,
                            size: 28,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No alarms queued',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Turn on a prayer alarm and check alarm permissions and your prayer location in Settings.',
                          ),
                          const SizedBox(height: 12),
                          TextButton.icon(
                            onPressed: _openSettings,
                            icon: const Icon(Icons.settings_outlined, size: 20),
                            label: const Text('Open Settings'),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    for (var i = 0; i < queued.length; i++)
                      if (i == 0 || !_sameDay(queued[i].due, queued[i - 1].due))
                        _upcomingDay(
                          queued
                              .where((a) => _sameDay(a.due, queued[i].due))
                              .toList(),
                          expanded: i == 0,
                        ),
                  ],
                ],
                if (DebugAlarmService.available)
                  DebugAlarmCard(onOpenSettings: _openSettings),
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

  Widget _nextAlarmPanel(List<UpcomingPrayerAlarm> queued) {
    final next = queued.isEmpty ? null : queued.first;
    return AlarmPanel(
      highlighted: next != null,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PrayerEyebrow('NEXT ALARM'),
                    const SizedBox(height: 12),
                    Text(
                      next == null ? 'No alarm set' : _time(next.due),
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(
                            fontSize: next == null ? 30 : 44,
                            color: next == null
                                ? PrayerColors.text
                                : PrayerColors.gold,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ExcludeSemantics(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: PrayerColors.gold.withValues(alpha: .3),
                    ),
                    color: PrayerColors.gold.withValues(alpha: .08),
                  ),
                  child: const Icon(
                    Icons.alarm_outlined,
                    color: PrayerColors.gold,
                    size: 28,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (next == null)
            const Text(
              'Your next reminder will appear here once an alarm is queued.',
            )
          else ...[
            Text(
              '${next.prayer.storedValue}${next.followup ? ' follow-up' : ''}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(_nextLabel(next)),
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AlarmTag(
                  next.snoozed
                      ? 'Reminder'
                      : next.followup
                      ? 'Follow-up'
                      : 'Scheduled',
                  active: true,
                ),
                if (next.adjusted) const AlarmTag('Window adjusted'),
                AlarmTag('Prayer at ${_time(next.prayerTime)}'),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _upcomingDay(
    List<UpcomingPrayerAlarm> alarms, {
    required bool expanded,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: AlarmPanel(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        initiallyExpanded: expanded,
        minTileHeight: 56,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        title: Text(
          _date(alarms.first.due),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: Text('${alarms.length} queued'),
        children: [
          for (final alarm in alarms)
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 64,
              leading: AlarmPrayerIcon(alarm.prayer),
              title: Text(
                '${alarm.prayer.storedValue}${alarm.followup ? ' follow-up' : ''} · ${_time(alarm.due)}',
              ),
              subtitle: Text(
                alarm.followup
                    ? 'After your prayer confirmation'
                    : alarm.snoozed
                    ? 'Chosen reminder time'
                    : alarm.adjusted
                    ? 'Adjusted to stay before the prayer window ends'
                    : 'Prayer at ${_time(alarm.prayerTime)}',
              ),
            ),
        ],
      ),
    ),
  );

  Widget _prayerRow(PrayerAlarmConfig config) {
    final next = _next(config.prayer);
    final enabled = _saving == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AlarmPanel(
        padding: EdgeInsets.zero,
        child: Tooltip(
          message: 'Edit ${config.prayer.storedValue} alarm',
          child: InkWell(
            onTap: enabled ? () => _edit(config) : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 0),
                  child: Row(
                    children: [
                      AlarmPrayerIcon(config.prayer, active: config.enabled),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          config.prayer.storedValue,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_saving == config.prayer)
                        const SizedBox(
                          width: 60,
                          height: 48,
                          child: Center(
                            child: SizedBox.square(
                              dimension: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        )
                      else
                        Semantics(
                          label: '${config.prayer.storedValue} alarm',
                          child: Switch(
                            value: config.enabled,
                            onChanged: enabled
                                ? (value) =>
                                      _save(config.copyWith(enabled: value))
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              !config.enabled
                                  ? 'Alarm off'
                                  : next == null
                                  ? 'Time not available'
                                  : _time(next.due),
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    fontSize: 28,
                                    color: config.enabled
                                        ? PrayerColors.text
                                        : PrayerColors.secondary,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(config.timingLabel),
                            if (config.enabled && next != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                _nextLabel(next),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const ExcludeSemantics(
                        child: Icon(
                          Icons.chevron_right_rounded,
                          color: PrayerColors.secondary,
                        ),
                      ),
                    ],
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

class PrayerAlarmEditor extends StatefulWidget {
  const PrayerAlarmEditor({
    required this.config,
    required this.save,
    this.next,
    required this.formatTime,
    this.toLocal,
    super.key,
  });
  final PrayerAlarmConfig config;
  final UpcomingPrayerAlarm? next;
  final String Function(DateTime) formatTime;
  final DateTime Function(DateTime)? toLocal;
  final Future<void> Function(PrayerAlarmConfig) save;
  @override
  State<PrayerAlarmEditor> createState() => _PrayerAlarmEditorState();
}

class _PrayerAlarmEditorState extends State<PrayerAlarmEditor> {
  late PrayerAlarmConfig _value = widget.config;
  bool _busy = false;
  String? _error;

  Future<void> _changeTime() async {
    final next = widget.next;
    if (next == null) return;
    final prayerTime =
        widget.toLocal?.call(next.prayerTime) ?? next.prayerTime.toLocal();
    final alarmTime = prayerTime.add(Duration(minutes: _value.offset));
    final offset = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: PrayerColors.surface,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .9,
      ),
      builder: (_) => AlarmTimePicker(
        prayerTime: prayerTime,
        initialOffset: _value.offset,
        initialTime: TimeOfDay.fromDateTime(alarmTime),
      ),
    );
    if (offset != null && mounted) {
      setState(() {
        _value = _value.copyWith(offset: offset);
        _error = null;
      });
    }
  }

  String get _preview {
    final next = widget.next;
    if (next == null) {
      return 'A preview will appear after your prayer location is set.';
    }
    final requested = next.prayerTime.add(Duration(minutes: _value.offset));
    final limit = next.end?.subtract(const Duration(minutes: 1));
    final due = limit != null && requested.isAfter(limit) ? limit : requested;
    return 'Prayer at ${widget.formatTime(next.prayerTime)}\nAlarm at ${widget.formatTime(due)}${next.sunrise == null ? '' : '\nSunrise at ${widget.formatTime(next.sunrise!)}'}${due != requested ? '\nThis delay reaches the end of the window. The alarm will ring one minute before it ends.' : ''}${next.snoozed ? '\nThe current reminder keeps its chosen time. These timing changes apply to alarms that have not rung yet.' : ''}';
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final value = _value;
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

  Future<void> _chooseSound() async {
    final sound = await Navigator.of(context).push<AlarmRingtone>(
      MaterialPageRoute(
        builder: (_) => AlarmRingtoneScreen(selected: _value.ringtone),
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
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${_value.prayer.storedValue} alarm')),
    body: SafeArea(
      child: PrayerContent(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            AlarmPanel(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: SwitchListTile.adaptive(
                title: const Text('Alarm enabled'),
                subtitle: Text(
                  _value.enabled ? 'Repeats every day' : 'Off, settings kept',
                ),
                value: _value.enabled,
                onChanged: _busy
                    ? null
                    : (v) =>
                          setState(() => _value = _value.copyWith(enabled: v)),
              ),
            ),
            const AlarmSectionHeading(
              'When to ring',
              detail: 'Follows your prayer schedule automatically.',
            ),
            AlarmPanel(
              highlighted: _value.enabled,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AlarmPrayerIcon(_value.prayer, active: _value.enabled),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _value.timingLabel,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  for (final line in _preview.split('\n'))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        line,
                        style: line.startsWith('Alarm at ')
                            ? Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    color: PrayerColors.gold,
                                    fontSize: 28,
                                  )
                            : Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _busy || widget.next == null
                        ? null
                        : _changeTime,
                    icon: const Icon(Icons.schedule_outlined, size: 20),
                    label: const Text('Change alarm time'),
                  ),
                ],
              ),
            ),
            if (_value.prayer == PrayerName.fajr)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: AlarmNotice(
                  'Fajr alarms and reminders stay before sunrise. Longer delays adjust as the window changes.',
                ),
              ),
            const AlarmSectionHeading(
              'Sound',
              detail: 'Choose what you hear when it is time.',
            ),
            AlarmPanel(
              padding: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                leading: const ExcludeSemantics(
                  child: Icon(
                    Icons.music_note_outlined,
                    color: PrayerColors.gold,
                  ),
                ),
                title: const Text('Ringtone'),
                subtitle: Text(_value.ringtoneName),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _busy ? null : _chooseSound,
              ),
            ),
            if (_value.offset < 0)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: AlarmNotice(
                  'This is an early reminder. The prayer itself still starts at its scheduled time.',
                ),
              ),
            if (!_value.enabled)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: AlarmNotice(
                  'This alarm is off. Your settings will be kept for when you turn it on.',
                ),
              ),
          ],
        ),
      ),
    ),
    bottomNavigationBar: DecoratedBox(
      decoration: const BoxDecoration(
        color: PrayerColors.background,
        border: Border(top: BorderSide(color: PrayerColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    AlarmNotice(_error!, error: true),
                    const SizedBox(height: 12),
                  ],
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: Text(_busy ? 'Saving...' : 'Save alarm'),
                  ),
                ],
              ),
            ),
          ),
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
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const PrayerPageHeader(
              eyebrow: 'ALARM SOUND',
              title: 'Find your sound',
              subtitle: 'Tap to select. Use play to listen before choosing.',
            ),
            if (_error != null) ...[
              AlarmPanel(child: AlarmNotice(_error!, error: true)),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ],
            if (_sounds == null && _error == null)
              const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Loading sounds',
                ),
              ),
            if (_sounds != null && _sounds!.isEmpty)
              const AlarmPanel(
                child: AlarmNotice(
                  'No alarm sounds are available on this device.',
                ),
              ),
            for (final sound in _sounds ?? <AlarmRingtone>[])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AlarmPanel(
                  highlighted: sound.uri == widget.selected,
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                    leading: ExcludeSemantics(
                      child: Icon(
                        sound.uri == widget.selected
                            ? Icons.check_circle_outline
                            : Icons.music_note_outlined,
                        color: sound.uri == widget.selected
                            ? PrayerColors.gold
                            : PrayerColors.secondary,
                      ),
                    ),
                    selected: sound.uri == widget.selected,
                    title: Text(sound.name),
                    subtitle: Text(
                      _playing == sound.uri
                          ? 'Playing preview'
                          : sound.uri == widget.selected
                          ? 'Selected sound'
                          : 'Tap to choose',
                    ),
                    onTap: () async {
                      await _stop();
                      if (context.mounted) Navigator.of(context).pop(sound);
                    },
                    trailing: IconButton(
                      tooltip: _playing == sound.uri
                          ? 'Stop preview'
                          : 'Preview ${sound.name}',
                      color: _playing == sound.uri
                          ? PrayerColors.gold
                          : PrayerColors.secondary,
                      icon: Icon(
                        _playing == sound.uri
                            ? Icons.stop_circle_outlined
                            : Icons.play_circle_outline,
                      ),
                      onPressed: () => _preview(sound),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
