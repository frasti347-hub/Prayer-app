import 'dart:ui' show lerpDouble;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../config/home_artwork_settings.dart';
import '../data/home_artwork.dart';
import '../services/app_clock.dart';

/// The artwork every page shows. Home publishes it from the real prayer
/// times; before that, the time of day alone picks one.
abstract final class PageArtwork {
  static final current = ValueNotifier<String>(
    HomeArtworkSettings.selectAsset(
      artworkForTime(now: AppClock.instance.now()).asset,
    ),
  );

  /// Sets the artwork outside the build phase, so listening pages can rebuild.
  static void publish(String asset) {
    if (current.value == asset) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      current.value = asset;
    } else {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => current.value = asset,
      );
    }
  }

  // While a tab switch runs, both pages draw the artwork at the same height
  // between their own two, so the picture looks like one image resizing.
  static final _heights = Expando<double>();
  static final _below = Expando<Route<dynamic>>();
  static final _above = Expando<Route<dynamic>>();

  static void setHeight(Route<dynamic> route, double height) =>
      _heights[route] = height;
  static double? heightOf(Route<dynamic>? route) =>
      route == null ? null : _heights[route];

  static final _leaving = Expando<ProxyAnimation>();

  /// Runs from 0 to 1 while a tab route opens over [route], and back while
  /// it closes. Pages under a tab route are not told through their own
  /// secondary animation, since most route types only pass it to their kind.
  static Animation<double> leavingOf(Route<dynamic> route) =>
      _leaving[route] ??= ProxyAnimation(kAlwaysDismissedAnimation);

  /// Called by a tab route when it is placed over [below].
  static void link(Route<dynamic> below, TransitionRoute<dynamic> above) {
    _below[above] = below;
    _above[below] = above;
    (leavingOf(below) as ProxyAnimation).parent = above.animation;
  }

  /// Called when a tab route is gone, after its closing animation.
  static void unlink(TransitionRoute<dynamic> above) {
    final below = _below[above];
    if (below == null || !identical(_above[below], above)) return;
    _above[below] = null;
    (leavingOf(below) as ProxyAnimation).parent = kAlwaysDismissedAnimation;
  }

  static Route<dynamic>? belowOf(Route<dynamic> route) => _below[route];
  static Route<dynamic>? aboveOf(Route<dynamic> route) => _above[route];

  static const curve = Cubic(.2, .8, .2, 1);

  /// The artwork height for the page in [route] whose own height is [own].
  static double heightDuringSwitch(ModalRoute<dynamic> route, double own) {
    final coming = route.animation;
    final below = heightOf(belowOf(route));
    if (coming != null && !coming.isCompleted && below != null) {
      return lerpDouble(below, own, curve.transform(coming.value))!;
    }
    final leaving = leavingOf(route);
    final above = heightOf(aboveOf(route));
    if (!leaving.isDismissed && above != null) {
      return lerpDouble(own, above, curve.transform(leaving.value))!;
    }
    return own;
  }
}
