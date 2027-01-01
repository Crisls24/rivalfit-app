import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/widgets/exercise_pose_icon.dart';

import '../../domain/models/league.dart';
import '../controllers/league_providers.dart';

class LeagueTrainingAction extends ConsumerWidget {
  const LeagueTrainingAction({
    super.key,
    this.members = const [],
    this.currentUserId,
  });

  final List<LeagueMember> members;
  final String? currentUserId;

  Future<void> _train(
    BuildContext context,
    WidgetRef ref,
    TrainingMovement movement, {
    required bool scores,
  }) async {
    final source = scores ? '?from=league' : '';
    await context.push('/exercise/${movement.id}$source');
    if (scores && context.mounted) {
      await ref.read(leagueControllerProvider.notifier).loadRanking();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perExercise = ref.watch(exercisePointsActiveProvider).valueOrNull;
    bool scores(TrainingMovement move) =>
        perExercise == true || move.countsForLeague;
    final ownIndex = members.indexWhere(
      (member) => member.userId == currentUserId,
    );
    final own = ownIndex < 0 ? null : members[ownIndex];
    final above = own == null
        ? null
        : members.reversed
              .where((member) => member.weeklyPoints > own.weeklyPoints)
              .firstOrNull;
    final gap = above == null || own == null
        ? 0
        : above.weeklyPoints - own.weeklyPoints;
    ref.listen(savedTrainingSessionsProvider, (previous, next) {
      final before = previous?.valueOrNull;
      final after = next.valueOrNull;
      if (before == null || after == null) return;
      final waiting = {
        for (final session in before)
          if (session.state == SavedSessionState.pending ||
              (session.state == SavedSessionState.personal && !session.synced))
            session.result.sessionId,
      };
      if (after.any(
        (session) =>
            (session.state == SavedSessionState.confirmed || session.synced) &&
            waiting.contains(session.result.sessionId),
      )) {
        ref.read(leagueControllerProvider.notifier).loadRanking();
      }
    });

    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.carbon,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      onPressed: () async {
        final movement = await showModalBottomSheet<TrainingMovement>(
          context: context,
          useSafeArea: true,
          showDragHandle: true,
          isScrollControlled: true,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (sheet) => SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Sumar puntos',
                    style: TextStyle(
                      color: AppColors.carbon,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(switch (perExercise) {
                    true =>
                      'Los ejercicios más completos dan más puntos. Se '
                          'acreditan cuando se confirma tu sesión con cámara '
                          'en la liga. Abdominales y plancha suman hasta 100 '
                          'puntos al día entre los dos.',
                    false =>
                      'Cada repetición verificada vale 1 punto cuando se '
                          'confirma tu sesión con cámara en la liga.',
                    null =>
                      'Tus puntos se acreditan cuando se confirma tu sesión '
                          'con cámara en la liga.',
                  }, style: const TextStyle(color: AppColors.grayMain)),
                  const SizedBox(height: 14),
                  if (own != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.carbon,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            own.weeklyPoints == 0
                                ? '0 puntos esta semana'
                                : '${leaguePosition(members, ownIndex)}.º lugar · '
                                      '${own.weeklyPoints} pts esta semana',
                            style: const TextStyle(
                              color: AppColors.volt,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (above != null)
                            Text(
                              'A $gap ${gap == 1 ? 'punto' : 'puntos'} '
                              'de empatar a ${above.name}.',
                              style: const TextStyle(color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                  if (own != null) const SizedBox(height: 14),
                  const Text(
                    'Ejercicios que suman',
                    style: TextStyle(
                      color: AppColors.carbon,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final move in TrainingMovement.values.where(scores))
                    _LeagueExerciseTile(
                      movement: move,
                      competitive: true,
                      showPoints: perExercise == true,
                      onTap: () => Navigator.pop(sheet, move),
                    ),
                  if (perExercise != true) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Entrenamiento personal',
                      style: TextStyle(
                        color: AppColors.carbon,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Estos ejercicios cuentan para tu actividad personal.',
                      style: TextStyle(color: AppColors.grayMain),
                    ),
                    const SizedBox(height: 8),
                    for (final move in TrainingMovement.values.where(
                      (move) => !scores(move),
                    ))
                      _LeagueExerciseTile(
                        movement: move,
                        competitive: false,
                        onTap: () => Navigator.pop(sheet, move),
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
        if (movement != null && context.mounted) {
          await _train(context, ref, movement, scores: scores(movement));
        }
      },
      child: const Text(
        'Sumar puntos',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _LeagueExerciseTile extends StatelessWidget {
  const _LeagueExerciseTile({
    required this.movement,
    required this.competitive,
    required this.onTap,
    this.showPoints = false,
  });

  final TrainingMovement movement;
  final bool competitive;
  final bool showPoints;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final group = switch (movement) {
      TrainingMovement.squat => 'Piernas y glúteos',
      TrainingMovement.pushUp => 'Pecho y brazos',
      TrainingMovement.crunch => 'Abdomen',
      TrainingMovement.plank => 'Abdomen y estabilidad',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.iceBackground,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.subtleBorder),
        ),
        child: ListTile(
          leading: Container(
            width: 48,
            height: 44,
            decoration: BoxDecoration(
              color: competitive
                  ? AppColors.volt.withValues(alpha: 0.2)
                  : AppColors.panelSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: ExercisePoseIcon(movement.id, width: 42, height: 36),
          ),
          title: Text(
            movement.label,
            style: const TextStyle(
              color: AppColors.carbon,
              fontWeight: FontWeight.w800,
            ),
          ),
          subtitle: Text(
            showPoints ? '$group · ${movement.pointsLabel}' : group,
          ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.carbon,
            semanticLabel: 'Ver guía',
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
