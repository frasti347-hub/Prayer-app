import 'package:flutter/material.dart';

import '../data/prayer_values.dart';
import '../theme/prayer_theme.dart';

/// Visual elements scoped to alarm screens. The app's shared theme is unchanged.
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
  Widget build(BuildContext context) => Material(
    color: highlighted ? PrayerColors.raised : PrayerColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: BorderSide(
        color: highlighted
            ? PrayerColors.gold.withValues(alpha: .5)
            : PrayerColors.border,
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class AlarmSectionHeading extends StatelessWidget {
  const AlarmSectionHeading(this.title, {this.detail, super.key});
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(detail!, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ],
    ),
  );
}

class AlarmTag extends StatelessWidget {
  const AlarmTag(this.label, {this.active = false, super.key});
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: active
          ? PrayerColors.gold.withValues(alpha: .12)
          : PrayerColors.background,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: active ? PrayerColors.gold : PrayerColors.secondary,
        ),
      ),
    ),
  );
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
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: active
            ? PrayerColors.gold.withValues(alpha: .10)
            : PrayerColors.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        iconFor(prayer),
        size: 24,
        color: active ? PrayerColors.gold : PrayerColors.secondary,
      ),
    ),
  );
}

class AlarmNotice extends StatelessWidget {
  const AlarmNotice(this.message, {this.error = false, super.key});
  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) => Semantics(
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
              color: error ? PrayerColors.error : PrayerColors.secondary,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: error ? PrayerColors.error : PrayerColors.secondary,
            ),
          ),
        ),
      ],
    ),
  );
}
