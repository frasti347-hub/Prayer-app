import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/home_artwork_settings.dart';
import '../data/hijri_date.dart';
import '../data/moon_phase.dart';
import '../data/sky_cycle.dart';
import '../services/perf_trace.dart';
import '../state/home_controller.dart';
import '../theme/home_palette.dart';
import '../theme/prayer_theme.dart';
import 'prayer_components.dart';

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _heroShadow = [Shadow(color: Color(0x2E000000), blurRadius: 12)];

/// Where the Kaaba sits in every homepage artwork, as fractions of the image.
const _kaabaInImage = Rect.fromLTRB(.372, .561, .627, .805);

/// The Kaaba's on-screen box inside a hero of [size]. Mirrors the artwork's
/// cover fit, bottom alignment, scale and lift from [HomeArtworkSettings].
Rect kaabaRect(Size size, HomeArtworkLayout layout) {
  // The artwork is square, so cover fit scales it to the longer side.
  final side = math.max(size.width, size.height);
  final left = (size.width - side) / 2;
  final top = size.height - side;
  Offset place(double fx, double fy) {
    final point = Offset(left + fx * side, top + fy * side);
    // Scale about the bottom centre, then lift.
    return Offset(
      size.width / 2 + (point.dx - size.width / 2) * layout.scale,
      size.height + (point.dy - size.height) * layout.scale - layout.moveUp,
    );
  }

  return Rect.fromPoints(
    place(_kaabaInImage.left, _kaabaInImage.top),
    place(_kaabaInImage.right, _kaabaInImage.bottom),
  );
}

/// Open Kaaba artwork with the next prayer and a time-driven sun or moon.
class PrayerSkyHero extends StatelessWidget {
  const PrayerSkyHero({
    required this.now,
    required this.asset,
    required this.prayer,
    required this.cycle,
    this.previousPrayerAt,
    super.key,
  });
  final DateTime now;
  final String asset;
  final HomePrayer? prayer;
  final SkyCycle cycle;

  /// Start of the stretch the countdown bar fills towards [prayer].
  final DateTime? previousPrayerAt;

  /// The prayer list slides this far up over the faded ground.
  static const listOverlap = 58.0;

  /// Tall enough that the arc's highest point always clears the text above.
  static double heightFor(BuildContext context, double width) {
    final textGrowth = (MediaQuery.textScalerOf(context).scale(16) / 16 - 1)
        .clamp(0.0, 2.0);
    return [
      520.0,
      MediaQuery.paddingOf(context).top + 492 + textGrowth * 140,
      // Keep the hero portrait so the Kaaba stays below the header.
      width,
    ].reduce(math.max);
  }

  bool get _tomorrow {
    final due = prayer?.displayedAlarmTime;
    return due != null &&
        DateTime(
          due.year,
          due.month,
          due.day,
        ).isAfter(DateTime(now.year, now.month, now.day));
  }

  String get countdown {
    final due = prayer?.displayedAlarmTime;
    if (due == null) return 'Set your location in Settings';
    final seconds = due.difference(now).inSeconds;
    if (seconds <= 0) return 'Time to pause and pray';
    // Round up so the last minute never reads "in 0m".
    final minutes = (seconds / 60).ceil();
    final hours = minutes ~/ 60;
    final left = hours > 0 ? 'in ${hours}h ${minutes % 60}m' : 'in ${minutes}m';
    return _tomorrow ? 'Tomorrow · $left' : left;
  }

  /// How far the clock has moved from the previous prayer to the next one.
  double? get progress {
    final due = prayer?.displayedAlarmTime;
    final start = previousPrayerAt;
    if (due == null || start == null || !due.isAfter(start)) return null;
    final span = due.difference(start).inSeconds;
    return (now.difference(start).inSeconds / span).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final layout = HomeArtworkSettings.forAsset(asset);
    final hijri = HijriDate.fromLocalDate(now, sunset: cycle.sunsetToday);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.systemOverlayStyle.copyWith(
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          height: heightFor(context, constraints.maxWidth),
          child: ColoredBox(
            color: palette.background,
            child: Stack(
              children: [
                Positioned.fill(
                  child: _Artwork(asset: asset, layout: layout),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFF0A1428).withValues(alpha: .30),
                          const Color(0xFF0A1428).withValues(alpha: .10),
                          Colors.transparent,
                        ],
                        stops: const [0, .30, .45],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: _SkyOrbit(
                    cycle: cycle,
                    layout: layout,
                    moon: MoonPhase.forHijriDay(hijri.day),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      22,
                      MediaQuery.paddingOf(context).top + 8,
                      22,
                      0,
                    ),
                    child: _Header(
                      date:
                          '${_weekdays[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}',
                      hijri: hijri.shortLabel,
                      name: prayer?.name.storedValue ?? 'Welcome',
                      time: prayer?.displayedAlarmTime,
                      countdown: countdown,
                      progress: progress,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.asset, required this.layout});
  final String asset;
  final HomeArtworkLayout layout;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRect(
      child: Transform.translate(
        offset: Offset(0, -layout.moveUp),
        child: Transform.scale(
          scale: layout.scale,
          alignment: Alignment.bottomCenter,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) {
              final imageSide = math.max(bounds.width, bounds.height);
              final groundHeight = imageSide * .14;
              final fadeHeight = HomeArtworkSettings.bottomFadeHeight.clamp(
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
                  fadeHeight > 0 ? Colors.transparent : Colors.white,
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
              asset,
              key: const Key('home-artwork'),
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
              frameBuilder: PerfTrace.enabled
                  ? (context, child, frame, _) {
                      if (frame != null) PerfTrace.markDrawn('home_artwork');
                      return child;
                    }
                  : null,
            ),
          ),
        ),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.date,
    required this.hijri,
    required this.name,
    required this.time,
    required this.countdown,
    required this.progress,
  });
  final String date;
  final String hijri;
  final String name;
  final DateTime? time;
  final String countdown;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const ink = HomePalette.heroText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          date,
          style: text.labelMedium?.copyWith(
            color: ink.withValues(alpha: .88),
            shadows: _heroShadow,
          ),
        ),
        Tooltip(
          message:
              'Calculated Hijri date. Local moon-sighting dates may differ.',
          child: Text(
            hijri,
            key: const Key('home-hijri-date'),
            style: text.titleLarge?.copyWith(color: ink, shadows: _heroShadow),
          ),
        ),
        const SizedBox(height: 26),
        // The time moves under the name when enlarged text needs the room.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          runSpacing: 6,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Text(
                name,
                key: const Key('next-prayer-name'),
                maxLines: 1,
                style: text.displaySmall?.copyWith(
                  color: ink,
                  shadows: _heroShadow,
                ),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      clockTime(time),
                      key: const Key('next-prayer-time'),
                      style: const TextStyle(
                        fontSize: 30,
                        height: 1,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -.5,
                        color: ink,
                        fontFeatures: PrayerFonts.tabular,
                        shadows: _heroShadow,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      clockPeriod(time),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: ink.withValues(alpha: .85),
                        shadows: _heroShadow,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          countdown,
          key: const Key('next-prayer-countdown'),
          style: text.labelMedium?.copyWith(color: ink, shadows: _heroShadow),
        ),
        if (progress != null) ...[
          const SizedBox(height: 7),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                key: const Key('next-prayer-progress'),
                height: 5,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.white.withValues(alpha: .28),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: progress,
                      heightFactor: 1,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(0xFFFFF1D0),
                          borderRadius: BorderRadius.all(Radius.circular(99)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SkyOrbit extends StatelessWidget {
  const _SkyOrbit({
    required this.cycle,
    required this.layout,
    required this.moon,
  });
  final SkyCycle cycle;
  final HomeArtworkLayout layout;
  final MoonPhase moon;

  @override
  Widget build(BuildContext context) {
    // The arc starts where the sun rises (or sets, at night) on the left.
    final (start, end) = cycle.isEstimated
        ? (null, null)
        : cycle.isNight
        ? ('↓ ${clockTime(cycle.startsAt)}', '${clockTime(cycle.endsAt)} ↑')
        : ('↑ ${clockTime(cycle.startsAt)}', '${clockTime(cycle.endsAt)} ↓');
    return Semantics(
      label: cycle.isNight
          ? 'Moon on the night path, ${moon.name.toLowerCase()}'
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
        builder: (context, progress, _) => CustomPaint(
          key: const Key('home-sky-path'),
          size: Size.infinite,
          painter: SkyPathPainter(
            progress: progress,
            isNight: cycle.isNight,
            moon: moon,
            layout: layout,
            startLabel: start,
            endLabel: end,
          ),
        ),
      ),
    );
  }
}

/// Progress is a clock fraction along a shallow arc that passes above the
/// Kaaba without ever touching it.
class SkyPathPainter extends CustomPainter {
  const SkyPathPainter({
    required this.progress,
    required this.isNight,
    required this.moon,
    this.layout = const HomeArtworkLayout(scale: 1, moveUp: 0),
    this.startLabel,
    this.endLabel,
  });
  final double progress;
  final bool isNight;
  final MoonPhase moon;
  final HomeArtworkLayout layout;
  final String? startLabel;
  final String? endLabel;

  static const _moonRadius = 9.0;
  static const _moonGlow = 17.0;
  static const _moonColor = Color(0xFFF6F3EC);

  /// The ends sit beside the Kaaba's top; the peak stays 47 px above it.
  Path trajectory(Size size) {
    final kaaba = kaabaRect(size, layout);
    final ends = kaaba.top + 16;
    final controls = kaaba.top - 68;
    // 34 px from the screen edge, but never closer to the Kaaba than on the
    // 340 px layout, so narrow phones spread the arc instead of crowding it.
    final left = math.min(34.0, kaaba.left - 69);
    final right = math.max(size.width - 34, kaaba.right + 69);
    final pull = (right - left) * .17;
    return Path()
      ..moveTo(left, ends)
      ..cubicTo(left + pull, controls, right - pull, controls, right, ends);
  }

  /// 0 near the horizon, 1 at the top of the arc.
  double get _height => 1 - (progress.clamp(0.0, 1.0) - .5).abs() * 2;

  static Color _mix(List<int> low, List<int> high, double t) => Color.fromARGB(
    255,
    (low[0] + (high[0] - low[0]) * t).round(),
    (low[1] + (high[1] - low[1]) * t).round(),
    (low[2] + (high[2] - low[2]) * t).round(),
  );

  /// Outer radius of the marker's glow, so the line can stop short of it.
  double get markerReach => isNight ? _moonGlow + 2 : sunHalo(_height) - 8;

  /// The sun's glow radius: wider near the horizon, 24 at midday.
  static double sunHalo(double height) => 34 - 10 * height;

  @override
  void paint(Canvas canvas, Size size) {
    final metric = trajectory(size).computeMetrics().first;
    final at = metric.length * progress.clamp(0.0, 1.0);
    final center = metric.getTangentForOffset(at)!.position;
    final h = _height;
    final trailColor = isNight
        ? _moonColor
        : _mix([255, 200, 130], [255, 232, 175], h);
    final reach = markerReach;

    // What is still to come is a faint dotted line.
    final dots = Paint()
      ..color = Colors.white.withValues(alpha: .55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var d = at + reach; d < metric.length; d += 8) {
      canvas.drawPath(
        metric.extractPath(d, math.min(d + 2, metric.length)),
        dots,
      );
    }
    // What has passed is solid, and stops before the glow.
    if (at - reach > 0) {
      canvas.drawPath(
        metric.extractPath(0, at - reach),
        Paint()
          ..color = trailColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }

    if (isNight) {
      _paintMoon(canvas, center);
    } else {
      _paintSun(canvas, center, h);
    }

    final labels = [(startLabel, metric.getTangentForOffset(0)!.position)];
    labels.add((endLabel, metric.getTangentForOffset(metric.length)!.position));
    for (final (label, point) in labels) {
      if (label == null) continue;
      final painter = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            fontFamily: PrayerFonts.sans,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Colors.white,
            fontFeatures: PrayerFonts.tabular,
            shadows: _heroShadow,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(point.dx - painter.width / 2, point.dy + 12),
      );
    }
  }

  /// Amber and larger near the horizon, pale and tighter at midday.
  void _paintSun(Canvas canvas, Offset center, double h) {
    final edge = _mix([255, 150, 70], [255, 226, 150], h);
    final core = _mix([255, 226, 180], [255, 250, 232], h);
    final radius = 12 - 3 * h;
    final halo = sunHalo(h);
    canvas.drawCircle(
      center,
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [
            edge.withValues(alpha: .6),
            edge.withValues(alpha: .6),
            edge.withValues(alpha: 0),
          ],
          stops: const [0, .3, 1],
        ).createShader(Rect.fromCircle(center: center, radius: halo)),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(colors: [core, edge])
            .createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  /// Tonight's phase: a dim full disc with the lit part drawn over it.
  void _paintMoon(Canvas canvas, Offset center) {
    canvas.drawCircle(
      center,
      _moonGlow,
      Paint()..color = _moonColor.withValues(alpha: .2),
    );
    canvas.drawCircle(
      center,
      _moonRadius,
      Paint()..color = _moonColor.withValues(alpha: .25),
    );
    canvas.drawPath(litMoon(center), Paint()..color = _moonColor);
  }

  /// The lit limb on one side, closed by the terminator: an ellipse whose
  /// width runs from the limb (new) through the middle (half) to the far
  /// limb (full).
  Path litMoon(Offset center) {
    const r = _moonRadius;
    final side = moon.waxing ? 1.0 : -1.0;
    final terminator = -side * (2 * moon.illumination - 1);
    const steps = 24;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final t = -math.pi / 2 + math.pi * i / steps;
      final point = center + Offset(side * r * math.cos(t), r * math.sin(t));
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    for (var i = steps; i >= 0; i--) {
      final t = -math.pi / 2 + math.pi * i / steps;
      path.lineTo(
        center.dx + terminator * r * math.cos(t),
        center.dy + r * math.sin(t),
      );
    }
    return path..close();
  }

  @override
  bool shouldRepaint(SkyPathPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      isNight != oldDelegate.isNight ||
      moon != oldDelegate.moon ||
      layout.scale != oldDelegate.layout.scale ||
      layout.moveUp != oldDelegate.layout.moveUp ||
      startLabel != oldDelegate.startLabel ||
      endLabel != oldDelegate.endLabel;
}
