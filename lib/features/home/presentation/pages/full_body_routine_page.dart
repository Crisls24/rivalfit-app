import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/exercise/domain/models/training_goal.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/presentation/pages/training_session_page.dart';
import 'package:rivalfit/features/exercise/presentation/widgets/training_demo.dart';

import '../widgets/exercise_pose_icon.dart';

typedef _Exercise = ({TrainingMovement movement, int goal});

class FullBodyRoutinePage extends StatefulWidget {
  const FullBodyRoutinePage({super.key, required this.level});

  final FitnessLevel level;

  @override
  State<FullBodyRoutinePage> createState() => _FullBodyRoutinePageState();
}

class _FullBodyRoutinePageState extends State<FullBodyRoutinePage> {
  late final List<_Exercise> _exercises = [
    for (final movement in const [
      TrainingMovement.squat,
      TrainingMovement.pushUp,
      TrainingMovement.plank,
    ])
      (movement: movement, goal: widget.level.goalFor(movement)),
  ];
  final _results = <int>[];
  TrainingDemo? _preparedDemo;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _preparedDemo = TrainingDemo(_exercises.first.movement);
  }

  @override
  void dispose() {
    _preparedDemo?.dispose();
    super.dispose();
  }

  String _dose(_Exercise exercise, int amount) =>
      exercise.movement.doseLabel(amount);

  TrainingDemo? _takeDemo(TrainingMovement movement) {
    final demo = _preparedDemo;
    if (demo?.movement != movement) return null;
    _preparedDemo = null;
    return demo;
  }

  @override
  Widget build(BuildContext context) {
    final index = _results.length;
    final finished = index == _exercises.length;
    if (_started && !finished) {
      final exercise = _exercises[index];
      final hasNext = index + 1 < _exercises.length;
      final next = hasNext ? _exercises[index + 1] : null;
      return TrainingSessionPage(
        key: ValueKey(exercise.movement),
        movement: exercise.movement,
        routine: (
          progress: 'Ejercicio ${index + 1} de ${_exercises.length}',
          target: _dose(exercise, exercise.goal),
          goal: exercise.goal,
          nextLabel: next?.movement.label,
          nextAction: next == null
              ? 'Ver resumen'
              : 'Siguiente: ${next.movement.label}',
          takeDemo: () => _takeDemo(exercise.movement),
          prepareNext: () {
            if (next != null && _results.length == index) {
              _preparedDemo ??= TrainingDemo(next.movement);
            }
          },
          advance: (measurement) {
            if (_results.length == index) {
              setState(() => _results.add(measurement));
            }
          },
        ),
      );
    }

    final goalsReached = finished
        ? _exercises
              .asMap()
              .entries
              .where((e) => _results[e.key] >= e.value.goal)
              .length
        : 0;
    return Scaffold(
      backgroundColor: AppColors.iceBackground,
      appBar: AppBar(
        backgroundColor: AppColors.iceBackground,
        foregroundColor: AppColors.carbon,
        titleTextStyle: Theme.of(context).appBarTheme.titleTextStyle
            ?.copyWith(color: AppColors.carbon),
        title: Text(finished ? 'Resumen' : 'Rutina de hoy'),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                _RoutineHeader(
                  finished: finished,
                  subtitle: finished
                      ? '$goalsReached de ${_exercises.length} metas alcanzadas'
                      : '3 ejercicios · 1 serie por ejercicio',
                ),
                const SizedBox(height: 20),
                const Padding(
                  padding: EdgeInsets.only(left: 2, bottom: 8),
                  child: Text(
                    'Ejercicios',
                    style: TextStyle(
                      color: AppColors.carbon,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                for (final (i, exercise) in _exercises.indexed)
                  _RoutineRow(
                    exercise: exercise,
                    number: i + 1,
                    target: _dose(exercise, exercise.goal),
                    result: finished ? _dose(exercise, _results[i]) : null,
                    goalReached: finished && _results[i] >= exercise.goal,
                  ),
                if (finished)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text(
                      'El resumen muestra la última serie de cada ejercicio.',
                      style: TextStyle(color: AppColors.grayMain),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Align(
          alignment: Alignment.center,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 488),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: finished
                    ? () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/home');
                        }
                      }
                    : () => setState(() => _started = true),
                icon: Icon(
                  finished ? Icons.check_rounded : Icons.play_arrow_rounded,
                ),
                label: Text(
                  finished ? 'Volver a Entrenar' : 'Empezar con sentadillas',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.volt,
                  foregroundColor: AppColors.carbon,
                  minimumSize: const Size(0, 54),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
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

class _RoutineHeader extends StatelessWidget {
  const _RoutineHeader({required this.finished, required this.subtitle});

  final bool finished;
  final String subtitle;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: Stack(
      children: [
        if (!finished)
          Positioned.fill(
            child: Image.asset(
              'assets/training/full-body.webp',
              fit: BoxFit.cover,
              alignment: Alignment.topRight,
              excludeFromSemantics: true,
            ),
          ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.carbon,
                  finished ? AppColors.carbon : const Color(0x55000000),
                ],
                stops: const [.23, 1],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 25),
          child: FractionallySizedBox(
            widthFactor: finished ? 1 : .75,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  finished ? Icons.emoji_events_outlined : Icons.bolt_rounded,
                  color: AppColors.volt,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Cuerpo completo',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    height: 1.02,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(subtitle, style: const TextStyle(color: Colors.white)),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _RoutineRow extends StatelessWidget {
  const _RoutineRow({
    required this.exercise,
    required this.number,
    required this.target,
    required this.result,
    required this.goalReached,
  });

  final _Exercise exercise;
  final int number;
  final String target;
  final String? result;
  final bool goalReached;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.subtleBorder),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: CircleAvatar(
        radius: 15,
        backgroundColor: AppColors.panelSoft,
        foregroundColor: AppColors.carbon,
        child: Text(
          '$number',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      title: Text(
        exercise.movement.label,
        style: const TextStyle(
          color: AppColors.carbon,
          fontWeight: FontWeight.w800,
        ),
      ),
      subtitle: Text(
        result == null ? target : '$result · Meta: $target',
        style: const TextStyle(color: AppColors.grayMain),
      ),
      trailing: result == null
          ? ExercisePoseIcon(exercise.movement.id, width: 60, height: 42)
          : goalReached
          ? const Icon(
              Icons.check_circle,
              color: AppColors.success,
              semanticLabel: 'Meta alcanzada',
            )
          : null,
    ),
  );
}
