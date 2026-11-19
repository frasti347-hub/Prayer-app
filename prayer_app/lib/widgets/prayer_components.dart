import 'package:flutter/material.dart';

import '../theme/prayer_theme.dart';
import '../theme/home_palette.dart';
import 'artwork_page.dart';

String clockTime(DateTime? time) => time == null
    ? '--:--'
    : '${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')}';

String clockPeriod(DateTime? time) => time == null
    ? ''
    : time.hour < 12
    ? 'AM'
    : 'PM';

class PrayerEyebrow extends StatelessWidget {
  const PrayerEyebrow(this.text, {this.color, super.key});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      color:
          color ??
          Theme.of(context).extension<HomePalette>()?.accent ??
          PrayerColors.gold,
      fontSize: 11,
      height: 1.5,
      letterSpacing: 2,
      fontWeight: FontWeight.w600,
    ),
  );
}

class PrayerPanel extends StatelessWidget {
  const PrayerPanel({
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
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const ExcludeSemantics(
        child: Icon(
          Icons.nightlight_outlined,
          size: 22,
          color: PrayerColors.gold,
        ),
      ),
      const SizedBox(width: 10),
      Text(
        'PRAYMATE',
        // The wordmark is branding, so it stops growing at 1.5x to stay on
        // one line beside the back button on small phones.
        textScaler: MediaQuery.textScalerOf(
          context,
        ).clamp(maxScaleFactor: 1.5),
        style: const TextStyle(
          fontSize: 12,
          letterSpacing: 3,
          fontWeight: FontWeight.w600,
          color: PrayerColors.text,
        ),
      ),
    ],
  );
}
