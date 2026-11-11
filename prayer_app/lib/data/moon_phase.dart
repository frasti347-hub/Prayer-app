import 'dart:math' as math;

/// How much of the moon is lit, estimated from the day of the Hijri month.
/// The month starts at the new crescent, so the day is close to the moon's
/// age. Good enough for a drawing, not an ephemeris.
class MoonPhase {
  const MoonPhase({required this.illumination, required this.waxing});

  factory MoonPhase.forHijriDay(int day) {
    const synodicMonth = 29.530588;
    final age = day.clamp(1, 30).toDouble();
    return MoonPhase(
      illumination: (1 - math.cos(2 * math.pi * age / synodicMonth)) / 2,
      waxing: age < synodicMonth / 2,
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
