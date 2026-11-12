import 'package:flutter/animation.dart';

/// The timeline of a switch between two tabs, the same in both directions.
///
/// Each part runs for its own slice of the switch, given in milliseconds from
/// the tap: the artwork resizes over 420 ms, the page being left fades out
/// and drops 10 px over 140 ms, and the page arriving fades in from 110 to
/// 370 ms while rising 10 px into place until 490 ms. The tab highlight
/// slides over 320 ms and the tab colours change over 200 ms. With reduced
/// motion nothing moves or resizes; the pages still crossfade.
abstract final class TabMotion {
  static const duration = Duration(milliseconds: _total);
  static const _total = 490;

  /// Eases out quickly, for everything that moves.
  static const curve = Cubic(.2, .8, .2, 1);

  static const artwork = Interval(0, 420 / _total, curve: curve);
  static const leave = Interval(0, 140 / _total, curve: Curves.easeIn);
  static const enter = Interval(
    110 / _total,
    370 / _total,
    curve: Curves.easeOut,
  );
  static const rise = Interval(110 / _total, 1, curve: curve);
  static const highlight = Interval(0, 320 / _total, curve: curve);
  static const tabColour = Interval(0, 200 / _total, curve: Curves.ease);

  /// How far a page moves as it leaves or arrives.
  static const drop = 10.0;
}
