import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/home_palette.dart';

/// The website's alarm switch: a 50 by 30 track whose knob slides 20 pixels,
/// while the track fills with the action color and the knob turns from a
/// faded secondary color to the color on that fill, all over 400 ms.
class PrayerSwitch extends StatelessWidget {
  const PrayerSwitch({
    required this.value,
    required this.onChanged,
    this.semanticLabel,
    super.key,
  });

  final bool value;

  /// Null ignores taps without changing how the switch looks.
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  /// The website's ease in out curve, cubic-bezier(.65, 0, .3, 1).
  static const curve = Cubic(.65, 0, .3, 1);
  static const duration = Duration(milliseconds: 400);

  static Duration motion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final time = motion(context);
    return Semantics(
      toggled: value,
      label: semanticLabel,
      enabled: onChanged != null,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onChanged == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onChanged!(!value);
              },
        // A 48 pixel tap target around the 50 by 30 track.
        child: SizedBox(
          width: 54,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: time,
              curve: curve,
              width: 50,
              height: 30,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: value ? palette.action : palette.track,
                borderRadius: BorderRadius.circular(15),
              ),
              child: AnimatedAlign(
                duration: time,
                curve: curve,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: AnimatedOpacity(
                  duration: time,
                  curve: curve,
                  opacity: value ? 1 : .6,
                  child: AnimatedContainer(
                    duration: time,
                    curve: curve,
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: value ? palette.onAction : palette.secondary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades a row's content to 38% and to grey when it is off, over 400 ms, as
/// the website's alarm rows do.
class SwitchedOffFade extends StatelessWidget {
  const SwitchedOffFade({required this.off, required this.child, super.key});
  final bool off;
  final Widget child;

  static const _identity = <double>[
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0, 0, 0, 1, 0, //
  ];

  // CSS grayscale(1).
  static const _grey = <double>[
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ];

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: off ? 1 : 0),
    duration: PrayerSwitch.motion(context),
    curve: PrayerSwitch.curve,
    child: child,
    builder: (context, t, child) => Opacity(
      opacity: 1 - .62 * t,
      child: ColorFiltered(
        colorFilter: ColorFilter.matrix([
          for (var i = 0; i < 20; i++)
            _identity[i] + (_grey[i] - _identity[i]) * t,
        ]),
        child: child,
      ),
    ),
  );
}
