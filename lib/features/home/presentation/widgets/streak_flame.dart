import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';

enum FlameMood { happy, asleep, out }

/// The flame of the streak. It moves for a few seconds when it comes into view,
/// when its mood changes or when it is tapped, and then rests, so the first tab
/// does not redraw all the time.
class StreakFlame extends StatefulWidget {
  const StreakFlame({super.key, required this.mood});

  final FlameMood mood;

  @override
  State<StreakFlame> createState() => _StreakFlameState();
}

class _StreakFlameState extends State<StreakFlame>
    with SingleTickerProviderStateMixin {
  static const _seconds = 6.0;

  /// Seconds since the flame came up. At the end it is at rest.
  late final _clock = AnimationController(
    vsync: this,
    upperBound: _seconds,
    duration: const Duration(seconds: 6),
  );
  bool _visible = false;

  void _play() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.value = _seconds;
    } else {
      _clock.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    final appeared = visible && !_visible;
    _visible = visible;
    if (appeared || MediaQuery.disableAnimationsOf(context)) _play();
  }

  @override
  void didUpdateWidget(StreakFlame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) _play();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: _play,
    excludeFromSemantics: true,
    child: RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ColoredBox(
          color: AppColors.carbon,
          child: CustomPaint(
            size: const Size.square(60),
            painter: _FlamePainter(widget.mood, _clock, _seconds),
          ),
        ),
      ),
    ),
  );
}

class _FlamePainter extends CustomPainter {
  _FlamePainter(this.mood, this.clock, this.end) : super(repaint: clock);

  final FlameMood mood;
  final Animation<double> clock;
  final double end;

  // Drawn on a 64 x 72 box.
  static final _outer = Path()
    ..moveTo(32, 3)
    ..cubicTo(36, 16, 55, 25, 55, 45)
    ..cubicTo(55, 60, 45, 69, 32, 69)
    ..cubicTo(19, 69, 9, 60, 9, 45)
    ..cubicTo(9, 34, 15, 28, 20, 21)
    ..cubicTo(21, 27, 24, 30, 27, 30)
    ..cubicTo(31, 23, 28, 13, 32, 3)
    ..close();
  static final _inner = Path()
    ..moveTo(32, 33)
    ..cubicTo(38, 40, 46, 45, 46, 54)
    ..cubicTo(46, 61, 40, 65, 32, 65)
    ..cubicTo(24, 65, 18, 61, 18, 54)
    ..cubicTo(18, 46, 27, 42, 32, 33)
    ..close();
  static final _dashes = _dashed(_outer);
  static final _smile = Path()
    ..moveTo(27, 56.5)
    ..cubicTo(29, 60.5, 35, 60.5, 37, 56.5);
  static final _closedEyes = Path()
    ..moveTo(21.5, 50)
    ..cubicTo(23, 52.5, 27, 52.5, 28.5, 50)
    ..moveTo(35.5, 50)
    ..cubicTo(37, 52.5, 41, 52.5, 42.5, 50)
    ..moveTo(30, 58)
    ..lineTo(34, 58);

  /// Where each spark starts, its radius, how long it rises and when it starts.
  static const _sparks = [
    (x: 10.0, radius: 2.0, time: 1.7, start: 0.5),
    (x: 49.0, radius: 2.5, time: 1.5, start: 1.0),
    (x: 40.0, radius: 1.5, time: 2.0, start: 1.6),
  ];

  static Path _dashed(Path path) {
    final result = Path();
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 13) {
        result.addPath(metric.extractPath(at, at + 7), Offset.zero);
      }
    }
    return result;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final time = clock.value;
    // Every movement fades out during the last second.
    final strength = (end - time).clamp(0.0, 1.0);
    final happy = mood == FlameMood.happy;

    if (happy) {
      for (final spark in _sparks) {
        if (time < spark.start) continue;
        final rise = ((time - spark.start) / spark.time) % 1;
        canvas.drawCircle(
          Offset(spark.x, size.height - 18 - 34 * rise),
          spark.radius,
          Paint()
            ..color = AppColors.volt.withValues(alpha: (1 - rise) * strength),
        );
      }
    }

    final width = switch (mood) {
      FlameMood.happy => 48.0,
      FlameMood.asleep => 38.0,
      FlameMood.out => 36.0,
    };
    final pop =
        0.2 + 0.8 * Curves.easeOutBack.transform(math.min(time / 0.6, 1));
    final sway = math.sin(2 * math.pi * time / 1.5) * strength;
    final breath = math.pow(math.sin(math.pi * time / 2.8), 2) * strength;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(width / 64 * pop)
      // It leans and breathes from its base.
      ..translate(0, 32);
    if (happy) {
      canvas
        ..rotate(0.05 * sway)
        ..scale(1, 1 + 0.03 * sway);
    } else {
      canvas.scale(1 + 0.05 * breath);
    }
    canvas.translate(-32, -68);

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (mood == FlameMood.out) {
      canvas.drawPath(
        _dashes,
        stroke
          ..color = const Color(0xFF8C8C88)
          ..strokeWidth = 3.5,
      );
      stroke.color = const Color(0xFFC9C9C4);
    } else {
      canvas
        ..drawPath(_outer, Paint()..color = AppColors.volt)
        ..drawPath(_inner, Paint()..color = const Color(0xFFF4FFD1));
      stroke.color = AppColors.carbon;
    }
    stroke.strokeWidth = 2.6;
    if (happy) {
      final blinking = (time - 2.2).abs() < 0.1 || (time - 4.4).abs() < 0.1;
      final eye = Paint()..color = AppColors.carbon;
      for (final x in const [25.0, 39.0]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, 50),
            width: 5.6,
            height: blinking ? 1.2 : 7.6,
          ),
          eye,
        );
      }
      canvas.drawPath(_smile, stroke);
    } else {
      canvas.drawPath(_closedEyes, stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlamePainter oldDelegate) => oldDelegate.mood != mood;
}
