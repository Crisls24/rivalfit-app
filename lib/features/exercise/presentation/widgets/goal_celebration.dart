import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';

/// Congratulates the user and counts down to the next routine step.
class GoalCelebration extends StatefulWidget {
  const GoalCelebration({
    super.key,
    required this.result,
    required this.nextLabel,
    required this.busy,
    required this.onAdvance,
    required this.onReview,
  });

  static const seconds = 5;

  final String result;

  /// Name of the next exercise, or null after the last one.
  final String? nextLabel;

  /// Holds the step while the series is saved and the camera closes.
  final bool busy;
  final VoidCallback onAdvance;
  final VoidCallback onReview;

  @override
  State<GoalCelebration> createState() => _GoalCelebrationState();
}

class _GoalCelebrationState extends State<GoalCelebration>
    with SingleTickerProviderStateMixin {
  late final _confetti = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3500),
  );
  late final Timer _timer;
  int _seconds = GoalCelebration.seconds;
  bool _confettiStarted = false;
  bool _advanced = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_confettiStarted) return;
    _confettiStarted = true;
    if (!MediaQuery.disableAnimationsOf(context)) _confetti.forward();
  }

  @override
  void dispose() {
    _timer.cancel();
    _confetti.dispose();
    super.dispose();
  }

  void _tick() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if ((lifecycle != null && lifecycle != AppLifecycleState.resumed) ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    if (_seconds > 0) setState(() => _seconds--);
    if (_seconds == 0) _advance();
  }

  void _advance() {
    if (widget.busy || _advanced) return;
    _advanced = true;
    _timer.cancel();
    widget.onAdvance();
  }

  @override
  Widget build(BuildContext context) {
    final next = widget.nextLabel;
    return ColoredBox(
      color: AppColors.carbon,
      child: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            top: false,
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Icon(
                              Icons.emoji_events_rounded,
                              color: AppColors.volt,
                              size: 72,
                            ),
                            const SizedBox(height: 8),
                            Semantics(
                              liveRegion: true,
                              child: const Text(
                                '¡Meta cumplida!',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 34,
                                  height: 1.05,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.result,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.volt,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              next == null ? 'Rutina completa' : 'Sigue: $next',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 88,
                              child: Center(
                                child: _seconds > 0
                                    ? FittedBox(
                                        child: Text(
                                          '$_seconds',
                                          style: const TextStyle(
                                            color: AppColors.volt,
                                            fontSize: 80,
                                            height: 1,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      )
                                    : const Text(
                                        'Guardando sesión…',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Always visible: the countdown leaves no time to scroll.
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                          onPressed: widget.busy ? null : _advance,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.volt,
                            foregroundColor: AppColors.carbon,
                            disabledBackgroundColor: Colors.white24,
                            disabledForegroundColor: Colors.white70,
                            minimumSize: const Size.fromHeight(56),
                          ),
                          child: Text(
                            next == null ? 'Ver resumen ya' : 'Continuar ya',
                          ),
                        ),
                        TextButton(
                          onPressed: widget.onReview,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Detener y ver la serie'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _ConfettiPainter(_confetti)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  static const _colors = [
    AppColors.volt,
    Colors.white,
    AppColors.intermediateOrange,
    AppColors.advancedCoral,
  ];

  static final _pieces = () {
    final random = math.Random(7);
    return [
      for (var i = 0; i < 110; i++)
        (
          x: random.nextDouble(),
          delay: random.nextDouble() * .3,
          sway: random.nextDouble() * 2 - 1,
          spin: random.nextDouble() * 10 + 4,
          size: random.nextDouble() * 6 + 6,
          color: _colors[i % _colors.length],
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    if (animation.value == 0 || animation.value == 1) return;
    final paint = Paint();
    for (final piece in _pieces) {
      final t = (animation.value - piece.delay) / (1 - piece.delay);
      if (t <= 0) continue;
      final x =
          piece.x * size.width +
          math.sin(t * math.pi * 3 + piece.spin) * 24 * piece.sway;
      final y = -20 + (size.height + 40) * (t * .6 + t * t * .4);
      paint.color = piece.color.withValues(
        alpha: ((1 - t) * 5).clamp(0.0, 1.0),
      );
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(piece.spin * t)
        // Narrowing the strip makes it look like it turns in the air.
        ..scale(math.cos(piece.spin * t * 1.5), 1)
        ..drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: piece.size,
            height: piece.size * 1.6,
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.animation != animation;
}
