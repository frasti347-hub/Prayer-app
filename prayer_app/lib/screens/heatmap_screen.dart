import 'dart:async';

import 'package:flutter/material.dart';

import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import '../navigation/prayer_tab_route.dart';
import '../state/heatmap_controller.dart';
import '../services/alarm_off_answers.dart';
import '../services/backend_services.dart';
import '../services/perf_trace.dart';
import '../theme/home_palette.dart';
import '../theme/prayer_response_colors.dart';
import '../theme/prayer_theme.dart';
import '../widgets/artwork_page.dart';
import '../widgets/prayer_navigation_bar.dart';
import '../widgets/prayer_components.dart';
import '../widgets/history_upload_notice.dart';
import '../services/prayer_alarm_service.dart';
import 'settings_screen.dart';

class HeatmapScreen extends StatefulWidget {
  const HeatmapScreen({
    this.controller,
    this.onOpenSettings,
    this.isTestHistory = false,
    super.key,
  });
  final bool isTestHistory;

  final HeatmapController? controller;
  final VoidCallback? onOpenSettings;

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen> {
  late final AppLifecycleListener _lifecycle;
  late final HeatmapController _controller;
  final ScrollController _scroll = ScrollController();

  void _openSettings() {
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
      return;
    }
    PrayerTabRoute.open(context, (_) => const SettingsScreen());
  }

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ??
        HeatmapController(
          cache: BackendServices.historyPages,
          accountCreatedAt: () => BackendServices.auth?.accountCreatedAt,
          answerAlarmOff: (date, prayer, prayed) =>
              AlarmOffAnswers.instance.answer(date, prayer, prayed: prayed),
        );
    _scroll.addListener(_loadOlderNearTop);
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_reload()));
    PerfTrace.markDrawn(
      _controller.hasSnapshot ? 'history_ready' : 'history_first_frame',
    );
    unawaited(
      _controller.refresh().whenComplete(
        () => PerfTrace.markDrawn('history_loaded'),
      ),
    );
  }

  void _loadOlderNearTop() {
    // In a reversed grid, older rows sit at the maximum scroll offset.
    if (_scroll.hasClients && _scroll.position.extentAfter < 160) {
      unawaited(_controller.loadOlder());
    }
  }

  /// A prayer that passed with its alarm off has no result until the user
  /// says whether they prayed it.
  Future<void> _askAnswer(DateTime day, PrayerName prayer) async {
    final prayed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Did you pray ${prayer.storedValue}?'),
        content: Text(
          'Your ${prayer.storedValue} alarm was off on ${_shortDate(day)}, '
          'so this prayer has no record yet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Not now'),
          ),
          TextButton(
            key: const Key('answer-missed'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Missed'),
          ),
          FilledButton(
            key: const Key('answer-prayed'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Prayed'),
          ),
        ],
      ),
    );
    if (prayed == null || !mounted) return;
    try {
      await _controller.answer(day, prayer, prayed);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not save your answer. Check your connection and try again.',
          ),
        ),
      );
    }
  }

  Future<void> _reload() async {
    await _controller.refresh();
    if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _scroll.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => ArtworkPage(
      title: widget.isTestHistory ? 'Test history' : 'History',
      subtitle: widget.isTestHistory
          ? 'Local test entries only. Your account history is unchanged.'
          : _dateRange,
      showBack: widget.isTestHistory,
      trailing: GlassIconButton(
        icon: Icons.refresh_rounded,
        tooltip: 'Refresh history',
        onPressed: _controller.isLoading ? null : _reload,
      ),
      navigationBar: widget.isTestHistory
          ? null
          : PrayerNavigationBar(
              activeTab: PrayerTab.grid,
              onHome: () => PrayerTabRoute.home(context),
              onGrid: () {},
              onSettings: _openSettings,
            ),
      body: (context) => Column(
        key: const Key('history-content'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.isTestHistory && PrayerAlarmService.supported)
            HistoryUploadNotice(onUploaded: _reload),
          if (_controller.loadError != null) ...[
            PrayerPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Could not load prayer history. Please try again.',
                    style: TextStyle(color: HomePalette.of(context).error),
                  ),
                  TextButton(
                    onPressed: _controller.isLoading ? null : _reload,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_controller.isLoading && !_controller.hasSnapshot)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(
                semanticsLabel: 'Loading prayer history',
              ),
            ),
          PrayerPanel(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _headings(context),
                const SizedBox(height: 10),
                SizedBox(height: 420, child: ClipRect(child: _grid())),
                if (_controller.hasMore)
                  TextButton(
                    onPressed: _controller.isLoading
                        ? null
                        : _controller.loadOlder,
                    child: const Text('Load earlier days'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _MissedPrayerMeters(
            title:
                'Missed prayers in the last ${_controller.days.length} '
                '${_controller.days.length == 1 ? 'day' : 'days'}',
            counts: _controller.loadedMissedCounts,
          ),
        ],
      ),
    ),
  );

  String get _dateRange {
    final days = _controller.days;
    if (days.isEmpty) return 'No history yet';
    return '${_shortDate(days.last)} to ${_shortDate(days.first)}';
  }

  Widget _headings(BuildContext context) {
    final style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: HomePalette.of(context).secondary,
    );
    return Row(
      key: const Key('history-column-headings'),
      children: [
        SizedBox(
          width: 52,
          child: Text('Day', style: style.copyWith(fontSize: 12)),
        ),
        for (final prayer in PrayerName.values)
          Expanded(
            child: Center(
              child: Semantics(
                header: true,
                child: Text(
                  prayer.storedValue,
                  key: Key('history-column-${prayer.name}'),
                  style: style,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _grid() {
    final days = _controller.days;
    return ListView.builder(
      key: const Key('history-grid'),
      controller: _scroll,
      reverse: true,
      padding: EdgeInsets.zero,
      itemCount: days.length,
      itemBuilder: (context, index) {
        final day = days[index];
        final palette = HomePalette.of(context);
        return Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                child: Text(
                  _shortDate(day),
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.secondary,
                    fontFeatures: PrayerFonts.tabular,
                  ),
                ),
              ),
              for (final prayer in PrayerName.values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Builder(
                      builder: (context) {
                        final bucket = _controller.bucketFor(day, prayer);
                        final label =
                            '${historyDateKey(day)}, ${prayer.storedValue}: ${_bucketLabel(bucket)}';
                        final color = PrayerResponseColors.forBucket(bucket);
                        if (_controller.canAnswer(day, prayer)) {
                          return Semantics(
                            label: label,
                            button: true,
                            excludeSemantics: true,
                            child: Material(
                              color: color,
                              borderRadius: BorderRadius.circular(9),
                              child: InkWell(
                                key: Key(
                                  'history-cell-${historyDateKey(day)}-${prayer.name}',
                                ),
                                borderRadius: BorderRadius.circular(9),
                                onTap: () => _askAnswer(day, prayer),
                                child: const SizedBox(height: 36),
                              ),
                            ),
                          );
                        }
                        return Semantics(
                          label: label,
                          excludeSemantics: true,
                          child: Tooltip(
                            message: label,
                            triggerMode: TooltipTriggerMode.tap,
                            child: Container(
                              key: Key(
                                'history-cell-${historyDateKey(day)}-${prayer.name}',
                              ),
                              height: 36,
                              decoration: BoxDecoration(
                                color: color ?? palette.track,
                                borderRadius: BorderRadius.circular(9),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

String _shortDate(DateTime day) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${day.day} ${months[day.month - 1]}';
}

String _bucketLabel(ResponseBucket? bucket) => switch (bucket) {
  ResponseBucket.brightGreen => 'First reminder',
  ResponseBucket.greenYellow => 'Second reminder',
  ResponseBucket.yellowGreen => 'Third reminder',
  ResponseBucket.yellow => '4+ reminders',
  ResponseBucket.red => 'Missed',
  ResponseBucket.alarmOff => 'Alarm not set, tap to answer',
  ResponseBucket.selfReported => 'Prayed, without an alarm',
  null => 'Not recorded',
};

/// The Delft Blue summary under the grid.
class _MissedPrayerMeters extends StatelessWidget {
  const _MissedPrayerMeters({required this.title, required this.counts});
  final String title;
  final Map<PrayerName, int> counts;

  @override
  Widget build(BuildContext context) {
    final largest = counts.values.fold<int>(0, (a, b) => a > b ? a : b);
    return PrayerPanel(
      key: const Key('missed-prayer-meters'),
      highlighted: true,
      child: Builder(
        builder: (context) {
          final palette = HomePalette.of(context);
          final label = Theme.of(context).textTheme.labelMedium;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 16),
              for (final prayer in PrayerName.values) ...[
                if (prayer.index > 0) const SizedBox(height: 12),
                Semantics(
                  label: '${prayer.storedValue}, missed prayers',
                  value: '${counts[prayer] ?? 0}',
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 72,
                        child: Text(prayer.storedValue, style: label),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            key: Key('missed-bar-${prayer.name}'),
                            value: largest == 0
                                ? 0
                                : (counts[prayer] ?? 0) / largest,
                            minHeight: 8,
                            color: PrayerResponseColors.forBucket(
                              ResponseBucket.red,
                            ),
                            backgroundColor: palette.track,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 32,
                        child: Text(
                          '${counts[prayer] ?? 0}',
                          textAlign: TextAlign.right,
                          style: label?.copyWith(
                            fontFeatures: PrayerFonts.tabular,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
