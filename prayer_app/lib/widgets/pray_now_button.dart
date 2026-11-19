import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/prayer_values.dart';
import '../theme/home_palette.dart';
import 'prayer_status_mark.dart';

/// Logs a queued prayer before its alarm rings, with the full screen alarm's
/// "I'm praying" motion: the pill shrinks to "Logging" with a spinner, then
/// shows "Logged" with a tick and a ring while a caption fades up.
class PrayNowButton extends StatefulWidget {
  const PrayNowButton({
    super.key,
    required this.prayer,
    required this.save,
    this.onStarted,
    this.onDone,
  });

  final PrayerName prayer;
  final Future<void> Function() save;

  /// Called when the tap starts saving.
  final VoidCallback? onStarted;

  /// Called after the logged state has shown, or after a failed save.
  final VoidCallback? onDone;

  static const failureMessage = 'Could not log this prayer. Please try again.';

  @override
  State<PrayNowButton> createState() => _PrayNowButtonState();
}

enum _Stage { ready, logging, logged }

class _PrayNowButtonState extends State<PrayNowButton> {
  // Sizes and timings follow PrayerAlarmActivity's "I'm praying" pill.
  static const _pillHeight = 60.0;
  static const _ringGap = 4.0;
  static const _ringBorder = 2.0;
  static const _ease = Cubic(.2, 0, 0, 1);

  _Stage _stage = _Stage.ready;
  String? _error;
  String _caption = '';

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);
  Duration _motion(int ms) =>
      _reduceMotion ? Duration.zero : Duration(milliseconds: ms);

  Future<void> _pray() async {
    if (_stage != _Stage.ready) return;
    final started = DateTime.now();
    widget.onStarted?.call();
    setState(() {
      _stage = _Stage.logging;
      _error = null;
    });
    try {
      await widget.save();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.ready;
        _error = error is PlatformException && error.message != null
            ? error.message
            : PrayNowButton.failureMessage;
      });
      widget.onDone?.call();
      return;
    }
    // Let the spinner turn at least once so the change reads as an answer.
    final wait = _motion(1100) - DateTime.now().difference(started);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    if (!mounted) return;
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _stage = _Stage.logged;
      _caption =
          '${widget.prayer.storedValue} logged at '
          '${TimeOfDay.now().format(context)}.';
    });
    await Future<void>.delayed(_motion(3000));
    if (mounted) widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final text = Theme.of(context).textTheme;
    final logged = _stage == _Stage.logged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) =>
              _pill(palette, constraints.maxWidth),
        ),
        AnimatedSize(
          duration: _motion(320),
          curve: _ease,
          alignment: Alignment.topCenter,
          child: _stage == _Stage.ready
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _Caption(
                    visible: logged,
                    reduceMotion: _reduceMotion,
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _caption,
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(
                          color: palette.secondary,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        AnimatedSize(
          duration: _motion(200),
          child: _error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(color: palette.error),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _pill(HomePalette palette, double maxWidth) {
    final busy = _stage != _Stage.ready;
    final logged = _stage == _Stage.logged;
    final label = switch (_stage) {
      _Stage.ready => 'Pray now',
      _Stage.logging => 'Logging',
      _Stage.logged => 'Logged',
    };
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w500,
      color: palette.onAction,
    );
    final width = busy ? _statusWidth(label, style) : maxWidth;
    return Center(
      child: AnimatedContainer(
        duration: _motion(logged ? 300 : 420),
        curve: _ease,
        width: width.clamp(0, maxWidth),
        padding: const EdgeInsets.all(_ringGap),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_pillHeight),
          border: Border.all(
            width: _ringBorder,
            color: palette.action.withValues(alpha: logged ? .55 : 0),
          ),
        ),
        child: Material(
          color: palette.action,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('pray-now'),
            onTap: busy ? null : _pray,
            child: SizedBox(
              height: _pillHeight,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: AnimatedSwitcher(
                      duration: _motion(logged ? 180 : 160),
                      reverseDuration: _motion(logged ? 120 : 110),
                      child: Text(
                        label,
                        key: ValueKey(label),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        softWrap: false,
                        style: style,
                      ),
                    ),
                  ),
                  if (busy) ...[
                    const SizedBox(width: 10),
                    PrayerStatusMark(
                      done: logged,
                      color: palette.onAction,
                      reduceMotion: _reduceMotion,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Wide enough for the status text, its mark, and the pill's padding.
  double _statusWidth(String label, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width =
        painter.width + 10 + 18 + 28 * 2 + (_ringGap + _ringBorder) * 2;
    painter.dispose();
    return width;
  }
}

/// Fades the caption up from just below, after the pill starts to change,
/// like the alarm screen's logged caption.
class _Caption extends StatelessWidget {
  const _Caption({
    required this.visible,
    required this.reduceMotion,
    required this.child,
  });

  final bool visible;
  final bool reduceMotion;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: visible ? 1 : 0),
    duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 540),
    // 220 ms of stillness, then a 320 ms ease.
    curve: const Interval(220 / 540, 1, curve: Cubic(.2, 0, 0, 1)),
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(offset: Offset(0, 6 * (1 - value)), child: child),
    ),
    child: child,
  );
}
