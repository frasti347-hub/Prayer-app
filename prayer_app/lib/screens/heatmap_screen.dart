import 'dart:async';

import 'package:flutter/material.dart';

import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import '../navigation/prayer_tab_route.dart';
import '../state/heatmap_controller.dart';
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

class _HeatmapScreenState extends State<HeatmapScreen>
    with WidgetsBindingObserver {
  late final HeatmapController _controller;
  final ScrollController _scroll = ScrollController();

  void _openSettings() {
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
      return;
    }
    final navigator = Navigator.of(context);
    final gridRoute = ModalRoute.of(context)!;
    navigator.push(
      PrayerTabRoute<void>(
        builder: (_) => SettingsScreen(
          onOpenHome: () {
            navigator.popUntil((route) => route == gridRoute);
            navigator.maybePop();
          },
          onOpenGrid: () => navigator.popUntil((route) => route == gridRoute),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ??
        HeatmapController(
          cache: BackendServices.historyPages,
          accountCreatedAt: () => BackendServices.auth?.accountCreatedAt,
        );
    _scroll.addListener(_loadOlderNearTop);
    WidgetsBinding.instance.addObserver(this);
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_reload());
  }

  Future<void> _reload() async {
    await _controller.refresh();
    if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
              onHome: () => Navigator.of(context).maybePop(),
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
                const SizedBox(height: 14),
                Wrap(
                  spacing: 14,
                  runSpacing: 10,
                  children: [
                    for (final bucket in ResponseBucket.values)
                      _LegendItem(bucket: bucket),
                    const _LegendItem(),
                  ],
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
                              child: Icon(
                                bucket == null
                                    ? Icons.remove_rounded
                                    : bucket == ResponseBucket.red
                                    ? Icons.close_rounded
                                    : bucket == ResponseBucket.brightGreen
                                    ? Icons.check_rounded
                                    : Icons.schedule_outlined,
                                size: 15,
                                color: bucket == null
                                    ? palette.secondary
                                    : HomePalette.deep,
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
  null => 'Not recorded',
};

class _LegendItem extends StatelessWidget {
  const _LegendItem({this.bucket});
  final ResponseBucket? bucket;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color:
              PrayerResponseColors.forBucket(bucket) ??
              HomePalette.of(context).secondary.withValues(alpha: .35),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          _bucketLabel(bucket),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );
}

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
