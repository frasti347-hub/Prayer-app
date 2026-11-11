import 'dart:async';

import 'package:flutter/material.dart';

import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import '../navigation/prayer_tab_route.dart';
import '../state/heatmap_controller.dart';
import '../services/backend_services.dart';
import '../services/perf_trace.dart';
import '../theme/prayer_response_colors.dart';
import '../theme/prayer_theme.dart';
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
    builder: (context, _) => Scaffold(
      appBar: widget.isTestHistory
          ? AppBar(title: const Text('Test history'))
          : null,
      body: SafeArea(
        bottom: false,
        child: PrayerContent(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            child: Column(
              key: const Key('history-content'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.isTestHistory)
                  PrayerPageHeader(
                    eyebrow: 'Test history',
                    title: 'Your test responses',
                    subtitle: 'Local test entries only. Your account history is unchanged.',
                    trailing: _refreshButton(),
                  )
                else
                  Align(
                    alignment: Alignment.centerRight,
                    child: _refreshButton(),
                  ),
                if (!widget.isTestHistory && PrayerAlarmService.supported)
                  HistoryUploadNotice(onUploaded: _reload),
                if (_controller.loadError != null) ...[
                  PrayerPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Could not load prayer history. Please try again.',
                          style: TextStyle(color: PrayerColors.error),
                        ),
                        TextButton(
                          onPressed: _controller.isLoading ? null : _reload,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                if (_controller.isLoading && !_controller.hasSnapshot)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: LinearProgressIndicator(
                      semanticsLabel: 'Loading prayer history',
                    ),
                  ),
                PrayerPanel(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const PrayerEyebrow('Daily record'),
                      const SizedBox(height: 8),
                      Text(
                        _dateRange,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 24),
                      _headings(),
                      const SizedBox(height: 12),
                      SizedBox(height: 480, child: ClipRect(child: _grid())),
                      if (_controller.hasMore)
                        TextButton(
                          onPressed: _controller.isLoading
                              ? null
                              : _controller.loadOlder,
                          child: const Text('Load earlier days'),
                        ),
                      const SizedBox(height: 20),
                      const Divider(),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 16,
                        runSpacing: 12,
                        children: [
                          for (final bucket in ResponseBucket.values)
                            _LegendItem(bucket: bucket),
                          const _LegendItem(),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'Missed prayers in the last ${_controller.days.length} '
                  '${_controller.days.length == 1 ? 'day' : 'days'}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                _MissedPrayerMeters(counts: _controller.loadedMissedCounts),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: widget.isTestHistory
          ? null
          : PrayerNavigationBar(
              activeTab: PrayerTab.grid,
              onHome: () => Navigator.of(context).maybePop(),
              onGrid: () {},
              onSettings: _openSettings,
            ),
    ),
  );

  Widget _refreshButton() => IconButton.outlined(
    tooltip: 'Refresh history',
    onPressed: _controller.isLoading ? null : _reload,
    icon: const Icon(Icons.refresh_rounded),
  );

  String get _dateRange {
    final days = _controller.days;
    if (days.isEmpty) return 'No history yet';
    return '${_shortDate(days.last)} to ${_shortDate(days.first)}';
  }

  Widget _headings() => Row(
    key: const Key('history-column-headings'),
    children: [
      const SizedBox(
        width: 52,
        child: Text('Day', style: TextStyle(fontSize: 12)),
      ),
      for (final prayer in PrayerName.values)
        Expanded(
          child: Center(
            child: Semantics(
              header: true,
              child: Text(
                prayer.storedValue,
                key: Key('history-column-${prayer.name}'),
                style: const TextStyle(
                  fontSize: 11,
                  color: PrayerColors.secondary,
                ),
              ),
            ),
          ),
        ),
    ],
  );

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
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                child: Text(
                  _shortDate(day),
                  style: const TextStyle(
                    fontSize: 11,
                    color: PrayerColors.secondary,
                  ),
                ),
              ),
              for (final prayer in PrayerName.values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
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
                              height: 40,
                              decoration: BoxDecoration(
                                color: color,
                                border: Border.all(
                                  color: color ?? PrayerColors.border,
                                ),
                                borderRadius: BorderRadius.circular(8),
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
                                    ? PrayerColors.muted
                                    : PrayerColors.background,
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
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: PrayerResponseColors.forBucket(bucket),
          border: Border.all(
            color: PrayerResponseColors.forBucket(bucket) ?? PrayerColors.muted,
          ),
          shape: BoxShape.circle,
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

class _MissedPrayerMeters extends StatelessWidget {
  const _MissedPrayerMeters({required this.counts});
  final Map<PrayerName, int> counts;
  @override
  Widget build(BuildContext context) {
    final largest = counts.values.fold<int>(0, (a, b) => a > b ? a : b);
    return PrayerPanel(
      key: const Key('missed-prayer-meters'),
      child: Column(
        children: [
          for (final prayer in PrayerName.values) ...[
            if (prayer.index > 0) const SizedBox(height: 18),
            Semantics(
              label: '${prayer.storedValue}, missed prayers',
              value: '${counts[prayer] ?? 0}',
              excludeSemantics: true,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          prayer.storedValue,
                          style: const TextStyle(color: PrayerColors.text),
                        ),
                      ),
                      Text(
                        '${counts[prayer] ?? 0}',
                        style: const TextStyle(color: PrayerColors.gold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      key: Key('missed-bar-${prayer.name}'),
                      value: largest == 0 ? 0 : (counts[prayer] ?? 0) / largest,
                      minHeight: 5,
                      color: PrayerColors.gold,
                      backgroundColor: PrayerColors.border,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
