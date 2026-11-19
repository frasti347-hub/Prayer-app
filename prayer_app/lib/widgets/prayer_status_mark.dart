import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A turning arc while a prayer saves, then a tick drawn in. Matches the
/// full screen alarm's status mark.
class PrayerStatusMark extends StatefulWidget {
  const PrayerStatusMark({
    super.key,
    required this.done,
    required this.color,
    required this.reduceMotion,
  });

  final bool done;
  final Color color;
  final bool reduceMotion;

  @override
  State<PrayerStatusMark> createState() => _PrayerStatusMarkState();
}

class _PrayerStatusMarkState extends State<PrayerStatusMark>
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
  void didUpdateWidget(PrayerStatusMark old) {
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
