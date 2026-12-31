import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../exercise/domain/models/saved_training_session.dart';
import '../../exercise/domain/models/training_session.dart';
import '../../exercise/presentation/controllers/training_storage_providers.dart';
import 'rank_tiers.dart';

final trainingProgressProvider = Provider.autoDispose(
  (ref) => ref
      .watch(savedTrainingSessionsProvider)
      .whenData(TrainingProgress.fromSessions),
);

class TrainingProgress {
  final int confirmedReps;
  final int pendingReps;
  final int legReps;
  final int chestArmReps;

  /// Core work is kept on this phone, so it never adds to the rank.
  final int coreReps;
  final int plankSeconds;

  const TrainingProgress(
    this.confirmedReps,
    this.pendingReps, {
    this.legReps = 0,
    this.chestArmReps = 0,
    this.coreReps = 0,
    this.plankSeconds = 0,
  });

  factory TrainingProgress.fromSessions(List<SavedTrainingSession> sessions) {
    final confirmed = <String, TrainingSessionResult>{};
    final pending = <String, int>{};
    final personal = <String, TrainingSessionResult>{};
    for (final session in sessions) {
      final result = session.result;
      if (session.state == SavedSessionState.personal &&
          session.countsAsWorkout) {
        personal[result.sessionId] = result;
      }
      if (!result.eligibleForSubmission) continue;
      if (session.state == SavedSessionState.confirmed) {
        confirmed[result.sessionId] = result;
      } else if (session.state == SavedSessionState.pending) {
        pending[result.sessionId] = result.validReps;
      }
    }
    pending.removeWhere((id, _) => confirmed.containsKey(id));
    var legReps = 0;
    var chestArmReps = 0;
    var total = 0;
    for (final result in confirmed.values) {
      total += result.validReps;
      switch (TrainingMovement.forId(result.exerciseId)) {
        case TrainingMovement.squat:
          legReps += result.validReps;
        case TrainingMovement.pushUp:
          chestArmReps += result.validReps;
        case TrainingMovement.crunch || TrainingMovement.plank || null:
          break;
      }
    }
    var coreReps = 0;
    var plankSeconds = 0;
    for (final result in personal.values) {
      if (result.exerciseId == TrainingMovement.plank.id) {
        plankSeconds += result.holdDuration.inSeconds;
      } else {
        coreReps += result.validReps;
      }
    }
    return TrainingProgress(
      total,
      pending.values.fold(0, (sum, reps) => sum + reps),
      legReps: legReps,
      chestArmReps: chestArmReps,
      coreReps: coreReps,
      plankSeconds: plankSeconds,
    );
  }

  int get level => rankProgress(globalRanks, confirmedReps).level;
  RankTier get tier => globalRanks[level];
  String get rank => tier.name;
  bool get atMaximum => level == globalRanks.length - 1;
  double get fraction => rankProgress(globalRanks, confirmedReps).fraction;
  String get rankCaption => atMaximum
      ? '${groupedReps(confirmedReps)} repeticiones confirmadas'
      : '${groupedReps(confirmedReps)} de '
            '${groupedReps(globalRanks[level + 1].minReps)} reps para '
            '${globalRanks[level + 1].name}';
  List<String> get trophies => [if (confirmedReps >= 500) 'Guerrero'];
}
