import 'package:flutter/widgets.dart';

import '../state/page_artwork.dart';

/// Moves between pages that share the artwork and tab bar.
///
/// The new page fades in over the old one. Both draw the artwork at the same
/// height on every frame, so it looks like one picture resizing; the old
/// page's text leaves first and the new page's rises in. The tab bar is a
/// hero whose highlight slides. With reduced motion the switch is instant.
class PrayerTabRoute<T> extends PageRoute<T> {
  PrayerTabRoute({required this.builder, super.settings});

  final WidgetBuilder builder;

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
    if (previousRoute != null) PageArtwork.link(previousRoute, this);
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
