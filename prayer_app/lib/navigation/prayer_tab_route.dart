import 'package:flutter/widgets.dart';

class PrayerTabRoute<T> extends PageRouteBuilder<T> {
  PrayerTabRoute({required WidgetBuilder builder})
    : super(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) => builder(context),
      );
}
