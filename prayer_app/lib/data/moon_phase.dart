import 'dart:math' as math;

/// How much of the moon is lit, from the mean lunar month counted from a
/// known new moon. The true moon runs up to about 14 hours ahead of or
/// behind this mean one. Good enough for a drawing, not an ephemeris.
class MoonPhase {
  const MoonPhase({required this.illumination, required this.waxing});

  static const _synodicMonth = 29.530588853;
  static final _referenceNewMoon = DateTime.utc(2000, 1, 6, 18, 14);

  factory MoonPhase.at(DateTime instant) {
    final days =
        instant.toUtc().difference(_referenceNewMoon).inMinutes /
        Duration.minutesPerDay;
    final age = days % _synodicMonth;
    return MoonPhase(
      illumination: (1 - math.cos(2 * math.pi * age / _synodicMonth)) / 2,
      waxing: age < _synodicMonth / 2,
    );
  }

  /// 0 is a new moon, 1 is full.
  final double illumination;

  /// Waxing moons are lit on the right, as seen from the northern hemisphere.
  final bool waxing;

  String get name {
    if (illumination < .03) return 'New moon';
    if (illumination > .97) return 'Full moon';
    final shape = illumination < .45
        ? 'crescent'
        : illumination <= .55
        ? 'half moon'
        : 'gibbous';
    if (shape == 'half moon') {
      return waxing ? 'First quarter' : 'Last quarter';
    }
    return '${waxing ? 'Waxing' : 'Waning'} $shape';
  }

  @override
  bool operator ==(Object other) =>
      other is MoonPhase &&
      other.illumination == illumination &&
      other.waxing == waxing;

  @override
  int get hashCode => Object.hash(illumination, waxing);
}
