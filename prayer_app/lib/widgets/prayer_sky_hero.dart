import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/home_artwork_settings.dart';
import '../data/hijri_date.dart';
import '../data/sky_cycle.dart';
import '../state/home_controller.dart';
import '../theme/prayer_theme.dart';
import '../theme/home_palette.dart';
import 'prayer_components.dart';

/// Open Kaaba artwork with a time-driven, schematic day/night journey.
class PrayerSkyHero extends StatelessWidget {
  const PrayerSkyHero({
    required this.now,
    required this.asset,
    required this.prayer,
    required this.cycle,
    super.key,
  });
  final DateTime now;
  final String asset;
  final HomePrayer? prayer;
  final SkyCycle cycle;

  String get countdown {
    final due = prayer?.displayedAlarmTime;
    if (due == null) return 'Set your location in Settings';
    final seconds = due.difference(now).inSeconds;
    if (seconds <= 0) return 'Time to pause and pray';
    // Round up so the last minute never reads "In 0m".
    final minutes = (seconds / 60).ceil();
    final hours = minutes ~/ 60;
    return hours > 0 ? 'In ${hours}h ${minutes % 60}m' : 'In ${minutes}m';
  }

  @override
  Widget build(BuildContext context) {
    final artworkAsset = asset;
    final palette = HomePalette.of(context);
    final artworkLayout = HomeArtworkSettings.forAsset(artworkAsset);
    final hijri = HijriDate.fromLocalDate(now, sunset: cycle.sunsetToday);
    final nextAt = prayer?.displayedAlarmTime;
    final tomorrow =
        nextAt != null &&
        DateTime(
          nextAt.year,
          nextAt.month,
          nextAt.day,
        ).isAfter(DateTime(now.year, now.month, now.day));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.systemOverlayStyle.copyWith(
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: ColoredBox(
        color: palette.background,
        child: Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: ClipRect(
                  child: Transform.translate(
                    offset: Offset(0, -artworkLayout.moveUp),
                    child: Transform.scale(
                      scale: artworkLayout.scale,
                      alignment: Alignment.bottomCenter,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (bounds) {
                          final imageSide = math.max(
                            bounds.width,
                            bounds.height,
                          );
                          final groundHeight = imageSide * .14;
                          final fadeHeight = HomeArtworkSettings
                              .bottomFadeHeight
                              .clamp(
                                0.0,
                                math.min(groundHeight, bounds.height),
                              );
                          final fadeStart = bounds.height > 0
                              ? 1 - fadeHeight / bounds.height
                              : 1.0;
                          final fadeSpan = 1 - fadeStart;
                          return LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white,
                              Colors.white.withValues(alpha: .84375),
                              Colors.white.withValues(alpha: .5),
                              Colors.white.withValues(alpha: .15625),
                              fadeHeight > 0
                                  ? Colors.transparent
                                  : Colors.white,
                            ],
                            stops: [
                              fadeStart,
                              fadeStart + fadeSpan * .25,
                              fadeStart + fadeSpan * .5,
                              fadeStart + fadeSpan * .75,
                              1.0,
                            ],
                          ).createShader(bounds);
                        },
                        child: Image.asset(
                          artworkAsset,
                          key: const Key('home-artwork'),
                          fit: BoxFit.cover,
                          alignment: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: .30),
                      Colors.black.withValues(alpha: .18),
                      Colors.transparent,
                      Colors.transparent,
                    ],
                    stops: const [0, .40, .58, 1],
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    MediaQuery.paddingOf(context).top + 20,
                    24,
                    0,
                  ),
                  child: Column(
                    children: [
                      PrayerEyebrow(
                        tomorrow ? 'Next prayer, tomorrow' : 'Next prayer',
                        color: HomePalette.heroText,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        prayer?.name.storedValue ?? 'Welcome',
                        key: const Key('next-prayer-name'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(
                              fontSize: 32,
                              color: HomePalette.heroText,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.end,
                        spacing: 6,
                        children: [
                          Text(
                            _time(nextAt),
                            key: const Key('next-prayer-time'),
                            style: const TextStyle(
                              fontSize: 36,
                              height: 1.15,
                              letterSpacing: -1,
                              fontWeight: FontWeight.w300,
                              color: HomePalette.heroText,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              nextAt == null
                                  ? ''
                                  : nextAt.hour < 12
                                  ? 'AM'
                                  : 'PM',
                              style: const TextStyle(
                                color: HomePalette.heroText,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: HomePalette.heroSurface,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const ExcludeSemantics(
                              child: Icon(
                                Icons.schedule_outlined,
                                size: 15,
                                color: PrayerColors.gold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                countdown,
                                key: const Key('next-prayer-countdown'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: HomePalette.heroText,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) => SizedBox(
                    height: math.max(172, constraints.maxWidth * .44),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 620),
                          child: _SkyOrbit(cycle: cycle),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Divider(color: palette.accent),
                      ),
                      const SizedBox(height: 10),
                      Tooltip(
                        message: 'Calculated Hijri date. Local moon-sighting dates may differ.',
                        child: Text(
                          hijri.label,
                          key: const Key('home-hijri-date'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.text,
                            fontSize: 14,
                            letterSpacing: .3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _time(DateTime? date) => date == null
    ? '--:--'
    : '${date.hour % 12 == 0 ? 12 : date.hour % 12}:${date.minute.toString().padLeft(2, '0')}';

class _SkyOrbit extends StatelessWidget {
  const _SkyOrbit({required this.cycle});
  final SkyCycle cycle;

  @override
  Widget build(BuildContext context) => Semantics(
    label: cycle.isNight
        ? 'Moon on the night path'
        : 'Sun on the daylight path',
    value:
        '${(cycle.progress * 100).round()} percent through ${cycle.isNight ? 'the night' : 'daylight'}${cycle.isEstimated ? ', approximate until location is set' : ''}',
    excludeSemantics: true,
    child: TweenAnimationBuilder<double>(
      key: ValueKey(cycle.isNight),
      tween: Tween(begin: cycle.progress, end: cycle.progress),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: Curves.easeInOutCubic,
      builder: (context, progress, _) => SizedBox(
        height: 112,
        width: double.infinity,
        child: CustomPaint(
          key: const Key('home-sky-path'),
          painter: SkyPathPainter(progress: progress, isNight: cycle.isNight),
        ),
      ),
    ),
  );
}

/// Progress is a clock fraction. Both markers use the same visible trajectory.
class SkyPathPainter extends CustomPainter {
  const SkyPathPainter({required this.progress, required this.isNight});
  final double progress;
  final bool isNight;

  Path trajectory(Size size) => Path()
    ..moveTo(14, size.height - 18)
    ..cubicTo(
      size.width * .24,
      -14,
      size.width * .76,
      -14,
      size.width - 14,
      size.height - 18,
    );

  @override
  void paint(Canvas canvas, Size size) {
    final path = trajectory(size);
    final metric = path.computeMetrics().first;
    final color = isNight ? PrayerColors.text : PrayerColors.gold;
    canvas.drawPath(
      path,
      Paint()
        ..color = PrayerColors.text.withValues(alpha: .32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = color.withValues(alpha: .82)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
    for (final fraction in [0.0, .25, .5, .75, 1.0]) {
      final point = metric
          .getTangentForOffset(metric.length * fraction)!
          .position;
      canvas.drawCircle(point, 2, Paint()..color = color.withValues(alpha: .7));
    }
    final center = metric
        .getTangentForOffset(metric.length * progress.clamp(0.0, 1.0))!
        .position;
    canvas.drawCircle(
      center,
      24,
      Paint()..color = color.withValues(alpha: .10),
    );
    canvas.drawCircle(
      center,
      17,
      Paint()..color = PrayerColors.background.withValues(alpha: .46),
    );
    if (isNight) {
      final moon = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: center, radius: 10)),
        Path()..addOval(
          Rect.fromCircle(center: center + const Offset(5, -4), radius: 9),
        ),
      );
      canvas.drawPath(moon, Paint()..color = color);
    } else {
      canvas.drawCircle(center, 7, Paint()..color = color);
      final rays = Paint()
        ..color = color
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      for (var index = 0; index < 8; index++) {
        final angle = index * math.pi / 4;
        final direction = Offset(math.cos(angle), math.sin(angle));
        canvas.drawLine(center + direction * 10, center + direction * 13, rays);
      }
    }
  }

  @override
  bool shouldRepaint(SkyPathPainter oldDelegate) =>
      progress != oldDelegate.progress || isNight != oldDelegate.isNight;
}
