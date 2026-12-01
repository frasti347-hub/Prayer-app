import 'dart:ui' show lerpDouble;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../config/home_artwork_settings.dart';
import '../data/home_artwork.dart';
import '../navigation/tab_motion.dart';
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

  // The scroll view each page's artwork sits in, if it scrolls with the page.
  static final _scrolls = Expando<ScrollPosition>();

  static void setScroll(Route<dynamic> route, ScrollPosition? position) =>
      _scrolls[route] = position;

  /// Whether the page in [route] shows its artwork where it rests, at the top
  /// of the screen. A scrolled page has it part way up, where it cannot line
  /// up with the other page's artwork during a switch.
  static bool atRest(Route<dynamic> route) {
    final position = _scrolls[route];
    if (position == null || !position.hasContentDimensions) return true;
    return (position.pixels - position.minScrollExtent).abs() < .5;
  }

  static final _leaving = Expando<ProxyAnimation>();

  /// Runs from 0 to 1 while a tab route opens over [route], and back while
  /// it closes. Pages under a tab route are not told through their own
  /// secondary animation, since most route types only pass it to their kind.
  static Animation<double> leavingOf(Route<dynamic> route) =>
      _leaving[route] ??= ProxyAnimation(kAlwaysDismissedAnimation);

  /// Called by a tab route when it is placed over [below]. [progress] is the
  /// tab route's own controller: its public animation reads as finished for
  /// the frame it is laid out offstage, which would blank the page below.
  static void link(
    Route<dynamic> below,
    Route<dynamic> above,
    Animation<double> progress,
  ) {
    _below[above] = below;
    _above[below] = above;
    (leavingOf(below) as ProxyAnimation).parent = progress;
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

  /// The tab switch the page in [route] is part of, if one is running: how
  /// far it has run from the tap, whether the page is arriving or leaving,
  /// whether it is the tab route on top, and the page on the other side.
  static TabSwitch? switchOf(ModalRoute<dynamic> route) {
    final own = route.animation;
    final below = belowOf(route);
    if (below != null && own != null && own.isAnimating) {
      final opening = own.status == AnimationStatus.forward;
      return (
        progress: opening ? own.value : 1 - own.value,
        arriving: opening,
        onTop: true,
        other: below,
      );
    }
    final leaving = leavingOf(route);
    final above = aboveOf(route);
    if (above != null && leaving.isAnimating) {
      final opening = leaving.status == AnimationStatus.forward;
      return (
        progress: opening ? leaving.value : 1 - leaving.value,
        arriving: !opening,
        onTop: false,
        other: above,
      );
    }
    return null;
  }

  /// The artwork height for the page in [route] whose own height is [own].
  /// With [reduceMotion] it takes the arriving page's height at once.
  static double heightDuringSwitch(
    ModalRoute<dynamic> route,
    double own, {
    required bool reduceMotion,
  }) {
    final change = switchOf(route);
    final other = change == null ? null : heightOf(change.other);
    if (change == null || other == null) return own;
    if (!atRest(route) || !atRest(change.other)) return own;
    final from = change.arriving ? other : own;
    final to = change.arriving ? own : other;
    if (reduceMotion) return to;
    return lerpDouble(from, to, TabMotion.artwork.transform(change.progress))!;
  }

  /// How much of a page's text shows at this point of [change].
  static double shown(TabSwitch change) => change.arriving
      ? TabMotion.enter.transform(change.progress)
      : 1 - TabMotion.leave.transform(change.progress);

  /// The opacity of the artwork for the page in [route]. It stays whole when
  /// both pages draw it in one place. A scrolled page under the tab route has
  /// it elsewhere, so there it fades with the page's text.
  static double artworkOpacity(ModalRoute<dynamic> route) {
    final change = switchOf(route);
    if (change == null || change.onTop || atRest(route)) return 1;
    return shown(change);
  }
}

typedef TabSwitch = ({
  double progress,
  bool arriving,
  bool onTop,
  Route<dynamic> other,
});
