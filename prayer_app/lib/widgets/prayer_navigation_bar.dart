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

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<HomePalette>();
    final items = <Widget>[
      _item(
        context,
        PrayerTab.home,
        Icons.home_outlined,
        'Today',
        'Home',
        onHome,
      ),
      _item(
        context,
        PrayerTab.grid,
        Icons.grid_view_rounded,
        'History',
        'Prayer grid',
        onGrid,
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
      ),
      _item(
        context,
        PrayerTab.settings,
        Icons.settings_outlined,
        'Settings',
        'Settings',
        onSettings,
      ),
    ];
    final largeLabels =
        palette != null && MediaQuery.textScalerOf(context).scale(12) > 24;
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
                  : Row(children: items),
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
  ) {
    final selected = activeTab == tab;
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
          color: selected
              ? palette?.surface ?? accent.withValues(alpha: .10)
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
                  Icon(icon, size: 23, color: selected ? accent : secondary),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? accent : secondary,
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
