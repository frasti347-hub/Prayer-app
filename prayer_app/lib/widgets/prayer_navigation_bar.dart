import 'package:flutter/material.dart';

import '../navigation/prayer_tab_route.dart';
import '../theme/prayer_theme.dart';
import '../screens/alarms_screen.dart';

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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: PrayerColors.background,
      border: Border(top: BorderSide(color: PrayerColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                _item(
                  PrayerTab.home,
                  Icons.home_outlined,
                  'Today',
                  'Home',
                  onHome,
                ),
                _item(
                  PrayerTab.grid,
                  Icons.grid_view_rounded,
                  'History',
                  'Prayer grid',
                  onGrid,
                ),
                _item(
                  PrayerTab.alarms,
                  Icons.alarm_outlined,
                  'Alarms',
                  'Alarms',
                  onAlarms ??
                      () => Navigator.of(context).push(
                        PrayerTabRoute<void>(
                          builder: (_) => const AlarmsScreen(),
                        ),
                      ),
                ),
                _item(
                  PrayerTab.settings,
                  Icons.settings_outlined,
                  'Settings',
                  'Settings',
                  onSettings,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _item(
    PrayerTab tab,
    IconData icon,
    String label,
    String semanticLabel,
    VoidCallback? action,
  ) {
    final selected = activeTab == tab;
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
              ? PrayerColors.gold.withValues(alpha: .10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: action,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 23,
                    color: selected
                        ? PrayerColors.gold
                        : PrayerColors.secondary,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected
                          ? PrayerColors.gold
                          : PrayerColors.secondary,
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
