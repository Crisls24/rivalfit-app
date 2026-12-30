import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';

const _routineDetails = '8 min · 3 ejercicios';

class RecommendedRoutineCard extends ConsumerWidget {
  const RecommendedRoutineCard({super.key, this.onExerciseSelected});

  final VoidCallback? onExerciseSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level =
        ref.watch(authControllerProvider.select((s) => s.user?.fitnessLevel)) ??
        FitnessLevel.beginner;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: AppColors.carbon,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _RoutineCover(),
            const Divider(height: 1, thickness: 1, color: Color(0xFF494949)),
            IntrinsicHeight(
              child: Row(
                children: [
                  _RoutineDose('${level.suggestedSquatReps} sentadillas'),
                  VerticalDivider(
                    width: 1,
                    indent: 8,
                    endIndent: 8,
                    color: Color(0xFF666666),
                  ),
                  _RoutineDose('${level.suggestedPushUpReps} lagartijas'),
                  VerticalDivider(
                    width: 1,
                    indent: 8,
                    endIndent: 8,
                    color: Color(0xFF666666),
                  ),
                  _RoutineDose('${level.suggestedPlankSeconds} s de plancha'),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 3, 10, 10),
              child: _RoutineButton(
                onPressed: () {
                  onExerciseSelected?.call();
                  context.push('/routine', extra: level);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoutineDose extends StatelessWidget {
  const _RoutineDose(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class _RoutineCover extends StatelessWidget {
  const _RoutineCover();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              width: constraints.maxWidth * 1.16,
              child: Image.asset(
                'assets/training/full-body.webp',
                fit: BoxFit.cover,
                alignment: Alignment.topRight,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.carbon,
                      Color(0xCC111111),
                      Color(0x00111111),
                    ],
                    stops: [0, 0.34, 0.65],
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxWidth * 0.49).clamp(160.0, 260.0),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 22,
                ),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.64,
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Rutina de hoy',
                        style: TextStyle(color: Colors.white, fontSize: 15),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Cuerpo\ncompleto',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 35,
                          fontStyle: FontStyle.italic,
                          height: 0.99,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1.2,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        _routineDetails,
                        style: TextStyle(
                          color: Color(0xFFE0E0DC),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RoutineButton extends StatelessWidget {
  const _RoutineButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.volt,
        foregroundColor: AppColors.carbon,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
      ),
      icon: const Icon(Icons.play_arrow_rounded, size: 22),
      label: const Text('Empezar rutina', textAlign: TextAlign.center),
    );
  }
}
