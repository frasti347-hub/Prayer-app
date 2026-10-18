import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/prayer_history.dart';
import '../data/prayer_values.dart';
import '../state/heatmap_controller.dart';
import '../services/backend_services.dart';
import '../theme/prayer_response_colors.dart';
import '../theme/prayer_theme.dart';
import '../widgets/prayer_navigation_bar.dart';
import 'settings_screen.dart';

class HeatmapScreen extends StatefulWidget {
  const HeatmapScreen({this.controller, this.onOpenSettings, super.key});

  final HeatmapController? controller;
  final VoidCallback? onOpenSettings;

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen>
    with WidgetsBindingObserver {
  late final HeatmapController _controller;
  final ScrollController _scroll = ScrollController();
  static const _columnGap = 8.0;

  void _openSettings() {
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
      return;
    }
    final navigator = Navigator.of(context);
    final gridRoute = ModalRoute.of(context)!;
    navigator.push(
      MaterialPageRoute<void>(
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
    final history = BackendServices.history;
    _controller =
        widget.controller ??
        HeatmapController(
          loadPage: history?.loadPage,
          loadMissedCounts: history?.missedCounts,
        );
    _scroll.addListener(_loadOlderNearTop);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_controller.refresh());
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
      bottomSheet: _controller.loadError == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Could not load prayer history. Please try again.',
                      ),
                    ),
                    TextButton(
                      onPressed: _controller.isLoading ? null : _reload,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              key: const Key('history-content'),
              children: [
                if (_controller.loadPage != null &&
                    _controller.loadError == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _controller.isLoading
                          ? 'Loading prayer history...'
                          : !_controller.hasRecords
                          ? 'No prayer history yet'
                          : '',
                      style: const TextStyle(color: PrayerColors.secondary),
                    ),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      children: [
                        Expanded(flex: 3, child: _headedGrid()),
                        const SizedBox(width: 16),
                        const Expanded(
                          flex: 2,
                          child: SizedBox.expand(
                            key: Key('history-graphic-space'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: constraints.maxHeight / 5,
                  child: _MissedPrayerMeters(counts: _controller.missedCounts),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: PrayerNavigationBar(
        activeTab: PrayerTab.grid,
        onHome: () => Navigator.of(context).maybePop(),
        onGrid: () {},
        onSettings: _openSettings,
      ),
    ),
  );

  Widget _headedGrid() => Column(
    children: [
      SizedBox(
        key: const Key('history-column-headings'),
        height: 28,
        child: Row(
          children: [
            for (final prayer in PrayerName.values) ...[
              if (prayer.index > 0) const SizedBox(width: _columnGap),
              Expanded(
                child: Center(
                  child: Semantics(
                    header: true,
                    label: prayer.storedValue,
                    excludeSemantics: true,
                    child: Text(
                      prayer.storedValue[0],
                      key: Key('history-column-${prayer.name}'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: PrayerColors.text,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 8),
      Expanded(child: ClipRect(child: _grid())),
    ],
  );

  Widget _grid() {
    final days = _controller.days;
    return GridView.builder(
      key: const Key('history-grid'),
      controller: _scroll,
      reverse: true,
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        crossAxisSpacing: _columnGap,
        mainAxisSpacing: _columnGap,
      ),
      itemCount: days.length * PrayerName.values.length,
      itemBuilder: (context, index) {
        final day = days[index ~/ PrayerName.values.length];
        final prayer = PrayerName.values[index % PrayerName.values.length];
        final bucket = _controller.bucketFor(day, prayer);
        final color = PrayerResponseColors.forBucket(bucket);
        return Semantics(
          label: '${historyDateKey(day)}, ${prayer.storedValue}',
          value: bucket?.storedValue ?? 'No recorded outcome',
          child: Container(
            key: Key('history-cell-${historyDateKey(day)}-${prayer.name}'),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: color ?? PrayerColors.secondary,
                width: 1.5,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MissedPrayerMeters extends StatelessWidget {
  const _MissedPrayerMeters({required this.counts});

  final Map<PrayerName, int> counts;

  @override
  Widget build(BuildContext context) {
    final largest = counts.values.fold<int>(0, math.max);
    return LayoutBuilder(
      builder: (context, pillConstraints) => Container(
        key: const Key('missed-prayer-meters'),
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: math.min(12, pillConstraints.maxHeight * .07),
        ),
        decoration: BoxDecoration(
          color: PrayerColors.surface,
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: PrayerColors.border, width: 1.5),
        ),
        child: Column(
          children: [
            SizedBox(
              height: math.min(22, pillConstraints.maxHeight * .18),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'most missed prayers',
                  style: TextStyle(
                    fontSize: 16,
                    color: PrayerColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            SizedBox(height: math.min(8, pillConstraints.maxHeight * .035)),
            Expanded(
              child: Row(
                children: [
                  for (final prayer in PrayerName.values)
                    Expanded(
                      child: Semantics(
                        label: '${prayer.storedValue}, missed prayers',
                        value: '${counts[prayer] ?? 0}',
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Column(
                            children: [
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, constraints) => Container(
                                    width: math.min(12, constraints.maxWidth),
                                    decoration: BoxDecoration(
                                      color: PrayerColors.background,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    alignment: Alignment.bottomCenter,
                                    child: Container(
                                      key: Key('missed-bar-${prayer.name}'),
                                      height: largest == 0
                                          ? 0
                                          : constraints.maxHeight *
                                                (counts[prayer] ?? 0) /
                                                largest,
                                      decoration: BoxDecoration(
                                        color: PrayerResponseColors.forBucket(
                                          ResponseBucket.red,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                height: math.min(
                                  6,
                                  pillConstraints.maxHeight * .03,
                                ),
                              ),
                              SizedBox(
                                height: math.min(
                                  20,
                                  pillConstraints.maxHeight * .2,
                                ),
                                child: FittedBox(
                                  child: Text(
                                    prayer.storedValue[0],
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: PrayerColors.text,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
