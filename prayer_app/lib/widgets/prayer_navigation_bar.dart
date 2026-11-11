import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../navigation/prayer_tab_route.dart';
import '../theme/prayer_theme.dart';
import '../theme/home_palette.dart';
import '../screens/alarms_screen.dart';
import '../services/perf_trace.dart';

enum PrayerTab { home, grid, alarms, settings }

class PrayerNavigationBar extends StatelessWidget {
  const PrayerNavigationBar({
    required this.activeTab,
    required this.onHome,
    required this.onGrid,
    this.onSettings,
    this.onAlarms,
    super.key,
  });
  final PrayerTab activeTab;
  final VoidCallback onHome;
  final VoidCallback onGrid;
  final VoidCallback? onSettings;
  final VoidCallback? onAlarms;

  static const heroTag = 'prayer-navigation-bar';

  /// The bar is a hero, so it stays still while the page under it changes and
  /// its highlight slides to the new tab.
  @override
  Widget build(BuildContext context) => Hero(
    tag: heroTag,
    flightShuttleBuilder: _flight,
    child: _bar(context, activeTab.index.toDouble()),
  );

  static Widget _flight(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromContext,
    BuildContext toContext,
  ) {
    final from = fromContext
        .findAncestorWidgetOfExactType<PrayerNavigationBar>();
    final to = toContext.findAncestorWidgetOfExactType<PrayerNavigationBar>();
    if (from == null || to == null) return (toContext.widget as Hero).child;
    // A pop runs the leaving page's animation backwards, from 1 to 0.
    final push = direction == HeroFlightDirection.push;
    final start = (push ? from : to).activeTab.index.toDouble();
    final end = (push ? to : from).activeTab.index.toDouble();
    return InheritedTheme.captureAll(
      toContext,
      AnimatedBuilder(
        animation: animation,
        builder: (context, _) =>
            to._bar(context, lerpDouble(start, end, animation.value)!),
      ),
    );
  }

  Widget _bar(BuildContext context, double position) {
    final palette = Theme.of(context).extension<HomePalette>();
    final items = <Widget>[
      _item(
        context,
        PrayerTab.home,
        Icons.home_outlined,
        'Today',
        'Home',
        onHome,
        position,
      ),
      _item(
        context,
        PrayerTab.grid,
        Icons.grid_view_rounded,
        'History',
        'Prayer grid',
        onGrid,
        position,
      ),
      _item(
        context,
        PrayerTab.alarms,
        Icons.alarm_outlined,
        'Alarms',
        'Alarms',
        onAlarms ??
            () => Navigator.of(
              context,
            ).push(PrayerTabRoute<void>(builder: (_) => const AlarmsScreen())),
        position,
      ),
      _item(
        context,
        PrayerTab.settings,
        Icons.settings_outlined,
        'Settings',
        'Settings',
        onSettings,
        position,
      ),
    ];
    final largeLabels =
        palette != null && MediaQuery.textScalerOf(context).scale(12) > 24;
    final pill = palette?.surface ?? PrayerColors.gold.withValues(alpha: .10);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette?.background ?? PrayerColors.background,
        border: palette == null
            ? const Border(top: BorderSide(color: PrayerColors.border))
            : null,
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: largeLabels
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(children: items.sublist(0, 2)),
                        const SizedBox(height: 8),
                        Row(children: items.sublist(2)),
                      ],
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth / items.length;
                        return Stack(
                          children: [
                            Positioned(
                              left: position * width,
                              width: width,
                              top: 0,
                              bottom: 0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: pill,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                            Row(children: items),
                          ],
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(
    BuildContext context,
    PrayerTab tab,
    IconData icon,
    String label,
    String semanticLabel,
    VoidCallback? action,
    double position,
  ) {
    final selected = activeTab == tab;
    // 1 under the highlight, 0 a tab or more away.
    final near = (1 - (position - tab.index).abs()).clamp(0.0, 1.0);
    final palette = Theme.of(context).extension<HomePalette>();
    final accent = palette?.accent ?? PrayerColors.gold;
    final secondary = palette?.secondary ?? PrayerColors.secondary;
    return Expanded(
      child: Semantics(
        label: semanticLabel,
        button: true,
        selected: selected,
        enabled: action != null,
        onTap: action,
        excludeSemantics: true,
        child: Material(
          color:
              selected &&
                  palette != null &&
                  MediaQuery.textScalerOf(context).scale(12) > 24
              ? palette.surface
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: action == null || !PerfTrace.enabled
                ? action
                : () {
                    PerfTrace.mark('nav_tap_${tab.name}');
                    action();
                  },
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 23,
                    color: Color.lerp(secondary, accent, near),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: near > .5 ? FontWeight.w600 : FontWeight.w400,
                      color: Color.lerp(secondary, accent, near),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
