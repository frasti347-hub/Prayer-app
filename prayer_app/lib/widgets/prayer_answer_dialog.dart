import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/prayer_values.dart';
import '../theme/prayer_response_colors.dart';
import '../theme/prayer_theme.dart';

/// Asks whether a prayer that passed with its alarm off was prayed, and saves
/// the answer with the alarm screen's "I'm praying" motion: the pressed pill
/// shrinks to "Logging" with a spinner, then shows "Logged" with a tick and a
/// ring while a caption fades up, and the dialog closes.
///
/// Returns the saved answer, or null for Not now.
Future<bool?> showPrayerAnswerDialog(
  BuildContext context, {
  required PrayerName prayer,
  required String dateLabel,
  required Future<void> Function(bool prayed) save,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      PrayerAnswerDialog(prayer: prayer, dateLabel: dateLabel, save: save),
);

class PrayerAnswerDialog extends StatefulWidget {
  const PrayerAnswerDialog({
    super.key,
    required this.prayer,
    required this.dateLabel,
    required this.save,
  });

  final PrayerName prayer;
  final String dateLabel;
  final Future<void> Function(bool prayed) save;

  static const failureMessage =
      'Could not save your answer. Check your connection and try again.';

  @override
  State<PrayerAnswerDialog> createState() => _PrayerAnswerDialogState();
}

enum _Stage { asking, logging, logged }

class _PrayerAnswerDialogState extends State<PrayerAnswerDialog> {
  static const _pillHeight = 56.0;
  static const _ringGap = 4.0;
  static const _ease = Cubic(.2, 0, 0, 1);

  _Stage _stage = _Stage.asking;
  bool? _choice;
  String? _error;
  String _caption = '';

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);
  Duration _motion(int ms) =>
      _reduceMotion ? Duration.zero : Duration(milliseconds: ms);

  Future<void> _answer(bool prayed) async {
    if (_stage != _Stage.asking) return;
    final started = DateTime.now();
    setState(() {
      _stage = _Stage.logging;
      _choice = prayed;
      _error = null;
    });
    try {
      await widget.save(prayed);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.asking;
        _choice = null;
        _error = PrayerAnswerDialog.failureMessage;
      });
      return;
    }
    // Let the spinner turn once so the change reads as an answer.
    final spun = DateTime.now().difference(started);
    final wait = _motion(800) - spun;
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    if (!mounted) return;
    unawaited(HapticFeedback.lightImpact());
    final name = widget.prayer.storedValue;
    setState(() {
      _stage = _Stage.logged;
      _caption = prayed
          ? '$name logged at ${TimeOfDay.now().format(context)}.'
          : '$name logged as missed.';
    });
    await Future<void>.delayed(_motion(1600));
    if (mounted) Navigator.of(context).pop(prayed);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = widget.prayer.storedValue;
    final busy = _stage != _Stage.asking;
    return PopScope(
      canPop: !busy,
      child: Dialog(
        backgroundColor: PrayerColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Did you pray $name?',
                textAlign: TextAlign.center,
                style: text.headlineSmall?.copyWith(
                  fontFamily: PrayerFonts.serif,
                  fontSize: 26,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Your $name alarm was off on ${widget.dateLabel}, '
                'so this prayer has no record yet.',
                textAlign: TextAlign.center,
                style: text.bodyMedium,
              ),
              const SizedBox(height: 24),
              LayoutBuilder(
                builder: (context, constraints) => Column(
                  children: [
                    _pill(
                      key: const Key('answer-missed'),
                      label: 'Missed',
                      color: PrayerResponseColors.forBucket(
                        ResponseBucket.red,
                      )!,
                      value: false,
                      maxWidth: constraints.maxWidth,
                    ),
                    const SizedBox(height: 4),
                    _pill(
                      key: const Key('answer-prayed'),
                      label: 'Prayed',
                      color: PrayerColors.gold,
                      value: true,
                      maxWidth: constraints.maxWidth,
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 48,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    _fadeAway(
                      visible: !busy,
                      child: TextButton(
                        key: const Key('answer-not-now'),
                        onPressed: busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text(
                          'Not now',
                          style: TextStyle(
                            decoration: TextDecoration.underline,
                            decorationColor: PrayerColors.gold,
                          ),
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _stage == _Stage.logged ? 1 : 0,
                        duration: _motion(320),
                        curve: _ease,
                        child: AnimatedSlide(
                          offset: _stage == _Stage.logged
                              ? Offset.zero
                              : const Offset(0, .25),
                          duration: _motion(320),
                          curve: _ease,
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _caption,
                              textAlign: TextAlign.center,
                              style: text.bodyMedium,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedSize(
                duration: _motion(200),
                child: _error == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: text.bodySmall?.copyWith(
                            color: PrayerColors.error,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One answer pill inside its ring. The pressed pill shrinks around its
  /// status while the other answer fades away in place, so nothing jumps.
  Widget _pill({
    required Key key,
    required String label,
    required Color color,
    required bool value,
    required double maxWidth,
  }) {
    final chosen = _choice == value;
    final other = _choice != null && !chosen;
    final shown = !chosen
        ? label
        : _stage == _Stage.logged
        ? 'Logged'
        : 'Logging';
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
      fontSize: 17,
      fontWeight: FontWeight.w500,
      color: PrayerColors.onGold,
    );
    final width = chosen ? _statusWidth(shown, style) : maxWidth;
    return _fadeAway(
      visible: !other,
      child: AnimatedContainer(
        duration: _motion(chosen && _stage == _Stage.logged ? 300 : 420),
        curve: _ease,
        width: width.clamp(0, maxWidth),
        padding: const EdgeInsets.all(_ringGap),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_pillHeight),
          border: Border.all(
            width: 2,
            color: color.withValues(
              alpha: chosen && _stage == _Stage.logged ? .55 : 0,
            ),
          ),
        ),
        child: Material(
          color: color,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: key,
            onTap: _stage == _Stage.asking ? () => _answer(value) : null,
            child: SizedBox(
              height: _pillHeight,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: AnimatedSwitcher(
                      duration: _motion(160),
                      child: Text(
                        shown,
                        key: ValueKey(shown),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        softWrap: false,
                        style: style,
                      ),
                    ),
                  ),
                  if (chosen) ...[
                    const SizedBox(width: 10),
                    _StatusMark(
                      done: _stage == _Stage.logged,
                      color: PrayerColors.onGold,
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
    final width = painter.width + 10 + 18 + 28 * 2 + _ringGap * 2 + 4;
    painter.dispose();
    return width;
  }

  Widget _fadeAway({required bool visible, required Widget child}) =>
      AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: _motion(260),
        curve: _ease,
        child: AnimatedScale(
          scale: visible ? 1 : .86,
          duration: _motion(260),
          curve: _ease,
          child: child,
        ),
      );
}

/// A turning arc while the answer saves, then a tick drawn in. Matches the
/// alarm screen's status mark.
class _StatusMark extends StatefulWidget {
  const _StatusMark({
    required this.done,
    required this.color,
    required this.reduceMotion,
  });

  final bool done;
  final Color color;
  final bool reduceMotion;

  @override
  State<_StatusMark> createState() => _StatusMarkState();
}

class _StatusMarkState extends State<_StatusMark>
    with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final AnimationController _tick = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_StatusMark old) {
    super.didUpdateWidget(old);
    if (old.done != widget.done) _sync();
  }

  void _sync() {
    if (widget.done) {
      _spin.stop();
      widget.reduceMotion ? _tick.value = 1 : _tick.forward(from: 0);
    } else {
      _tick.value = 0;
      if (!widget.reduceMotion) _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 18,
    child: CustomPaint(
      painter: _MarkPainter(
        spin: _spin,
        tick: CurvedAnimation(parent: _tick, curve: Curves.decelerate),
        done: widget.done,
        color: widget.color,
      ),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({
    required this.spin,
    required this.tick,
    required this.done,
    required this.color,
  }) : super(repaint: Listenable.merge([spin, tick]));

  final Animation<double> spin;
  final Animation<double> tick;
  final bool done;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (!done) {
      final box = (Offset.zero & size).deflate(paint.strokeWidth);
      canvas.drawArc(
        box,
        spin.value * 2 * math.pi,
        280 * math.pi / 180,
        false,
        paint,
      );
      return;
    }
    final path = Path()
      ..moveTo(size.width * .18, size.height * .54)
      ..lineTo(size.width * .42, size.height * .76)
      ..lineTo(size.width * .84, size.height * .28);
    final metric = path.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * tick.value), paint);
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.done != done || old.color != color;
}
