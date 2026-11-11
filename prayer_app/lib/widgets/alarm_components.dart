import 'package:flutter/material.dart';

import '../data/prayer_values.dart';
import '../theme/home_palette.dart';
import '../theme/prayer_theme.dart';
import 'artwork_page.dart';

/// Alarm screens use the artwork page boxes and headings.
class AlarmPanel extends StatelessWidget {
  const AlarmPanel({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.highlighted = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;

  @override
  Widget build(BuildContext context) =>
      PagePanel(padding: padding, highlighted: highlighted, child: child);
}

class AlarmSectionHeading extends StatelessWidget {
  const AlarmSectionHeading(this.title, {this.detail, super.key});
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => PageSectionHeading(
    title,
    detail: detail,
    padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
  );
}

class AlarmTag extends StatelessWidget {
  const AlarmTag(this.label, {this.active = false, super.key});
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.maybeOf(context) ?? HomePalette.highlight;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: active ? palette.accent.withValues(alpha: .16) : palette.track,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: active ? palette.accent : palette.secondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class AlarmPrayerIcon extends StatelessWidget {
  const AlarmPrayerIcon(this.prayer, {this.active = true, super.key});
  final PrayerName prayer;
  final bool active;

  static IconData iconFor(PrayerName prayer) => switch (prayer) {
    PrayerName.fajr => Icons.wb_twilight_outlined,
    PrayerName.dhuhr => Icons.light_mode_outlined,
    PrayerName.asr => Icons.wb_sunny_outlined,
    PrayerName.maghrib => Icons.nights_stay_outlined,
    PrayerName.isha => Icons.bedtime_outlined,
  };

  @override
  Widget build(BuildContext context) =>
      PageIconTile(iconFor(prayer), size: 44, active: active);
}

class AlarmNotice extends StatelessWidget {
  const AlarmNotice(this.message, {this.error = false, super.key});
  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.maybeOf(context);
    final color = error
        ? palette?.error ?? PrayerColors.error
        : palette?.secondary ?? PrayerColors.secondary;
    return Semantics(
      liveRegion: error,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                error ? Icons.error_outline : Icons.info_outline,
                size: 20,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
