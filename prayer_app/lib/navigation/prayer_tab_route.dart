import 'package:flutter/widgets.dart';

import '../state/page_artwork.dart';

/// Moves between pages that share the artwork and tab bar.
///
/// The new page fades in over the old one. Both draw the artwork at the same
/// height on every frame, so it looks like one picture resizing; the old
/// page's text leaves first and the new page's rises in. The tab bar is a
/// hero whose highlight slides. With reduced motion the switch is instant.
class PrayerTabRoute<T> extends PageRoute<T> {
  PrayerTabRoute({required this.builder, super.settings}) : _replacing = null;

  PrayerTabRoute._over(this.builder, Route<dynamic> replacing)
    : _replacing = replacing;

  final WidgetBuilder builder;

  /// Opens a tab with one transition from the page on screen.
  ///
  /// Home stays at the bottom with at most one other tab over it. From another
  /// tab the new one replaces it, instead of closing it back to Home while the
  /// new one opens, which ran two transitions at once and flashed Home.
  static void open(BuildContext context, WidgetBuilder builder) {
    final navigator = Navigator.of(context);
    final current = ModalRoute.of(context);
    if (current is! PrayerTabRoute || current.isFirst || !current.isCurrent) {
      navigator.push(PrayerTabRoute<void>(builder: builder));
      return;
    }
    // Pages between Home and this one are hidden under it; drop them first.
    var below = PageArtwork.belowOf(current);
    while (below != null && below.isActive && !below.isFirst) {
      navigator.removeRoute(below);
      below = PageArtwork.belowOf(current);
    }
    navigator.pushReplacement(PrayerTabRoute<void>._over(builder, current));
  }

  /// Goes back to Home, the page at the bottom.
  static void home(BuildContext context) =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  // The tab this one replaces. Until the switch ends the artwork resizes from
  // it and its text fades, as when opening a tab from Home.
  Route<dynamic>? _replacing;
  Route<dynamic>? _previous;

  static const duration = Duration(milliseconds: 420);

  bool get _reduceMotion {
    final context = navigator?.context;
    return context != null &&
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  }

  @override
  Duration get transitionDuration => _reduceMotion ? Duration.zero : duration;

  @override
  Duration get reverseTransitionDuration => transitionDuration;

  @override
  bool get maintainState => true;

  @override
  bool get opaque => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  void didChangePrevious(Route<dynamic>? previousRoute) {
    super.didChangePrevious(previousRoute);
    _previous = previousRoute;
    final below = _replacing ?? previousRoute;
    if (below != null) PageArtwork.link(below, this);
  }

  @override
  TickerFuture didPush() {
    final pushed = super.didPush();
    if (_replacing != null) {
      pushed.whenCompleteOrCancel(() {
        _replacing = null;
        final previous = _previous;
        if (previous != null && isActive) PageArtwork.link(previous, this);
      });
    }
    return pushed;
  }

  @override
  void dispose() {
    PageArtwork.unlink(this);
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  static final _fade = CurveTween(
    curve: const Interval(.15, .75, curve: Curves.easeOut),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(opacity: animation.drive(_fade), child: child);
}
