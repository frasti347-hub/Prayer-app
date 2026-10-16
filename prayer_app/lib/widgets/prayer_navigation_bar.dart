import 'package:flutter/material.dart';

import '../theme/prayer_theme.dart';

enum PrayerTab { home, grid, settings }

/// Shared by the home, history and settings screens.
class PrayerNavigationBar extends StatelessWidget {
  const PrayerNavigationBar({
    required this.activeTab,
    required this.onHome,
    required this.onGrid,
    this.onSettings,
    super.key,
  });

  final PrayerTab activeTab;
  final VoidCallback onHome;
  final VoidCallback onGrid;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: PrayerColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 3),
        child: Row(
          children: [
            IconButton(
              onPressed: onHome,
              icon: const Icon(Icons.home_outlined, semanticLabel: 'Home'),
              color: activeTab == PrayerTab.home
                  ? PrayerColors.gold
                  : PrayerColors.text,
            ),
            const Spacer(),
            IconButton(
              onPressed: onGrid,
              icon: const Icon(
                Icons.grid_view_rounded,
                semanticLabel: 'Prayer grid',
              ),
              color: activeTab == PrayerTab.grid
                  ? PrayerColors.gold
                  : PrayerColors.text,
            ),
            const Spacer(),
            IconButton(
              onPressed: onSettings ?? () {},
              icon: const Icon(
                Icons.settings_outlined,
                semanticLabel: 'Settings',
              ),
              color: activeTab == PrayerTab.settings
                  ? PrayerColors.gold
                  : PrayerColors.text,
            ),
          ],
        ),
      ),
    ),
  );
}
