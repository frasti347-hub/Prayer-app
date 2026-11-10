import 'package:flutter/material.dart';

import '../theme/prayer_theme.dart';
import '../theme/home_palette.dart';

String clockTime(DateTime? time) => time == null
    ? '--:--'
    : '${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')}';

String clockPeriod(DateTime? time) => time == null
    ? ''
    : time.hour < 12
    ? 'AM'
    : 'PM';

class PrayerEyebrow extends StatelessWidget {
  const PrayerEyebrow(this.text, {this.color = PrayerColors.gold, super.key});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      color: color,
      fontSize: 11,
      height: 1.5,
      letterSpacing: 2,
      fontWeight: FontWeight.w600,
    ),
  );
}

class PrayerPageHeader extends StatelessWidget {
  const PrayerPageHeader({
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.trailing,
    super.key,
  });
  final String eyebrow;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PrayerEyebrow(eyebrow),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 16), trailing!],
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 10),
          Text(subtitle!, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ],
    ),
  );
}

class PrayerPanel extends StatelessWidget {
  const PrayerPanel({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    super.key,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color:
          Theme.of(context).extension<HomePalette>()?.surface ??
          PrayerColors.surface,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color:
            Theme.of(context).extension<HomePalette>()?.track ??
            PrayerColors.border,
      ),
    ),
    child: child,
  );
}

/// Bounded reading width for tablets and landscape.
class PrayerContent extends StatelessWidget {
  const PrayerContent({required this.child, this.maxWidth = 720, super.key});
  final Widget child;
  final double maxWidth;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

class PrayerBrand extends StatelessWidget {
  const PrayerBrand({super.key});
  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(
        child: Icon(
          Icons.nightlight_outlined,
          size: 22,
          color: PrayerColors.gold,
        ),
      ),
      SizedBox(width: 10),
      Text(
        'PRAYER',
        style: TextStyle(
          fontSize: 12,
          letterSpacing: 3,
          fontWeight: FontWeight.w600,
          color: PrayerColors.text,
        ),
      ),
    ],
  );
}
