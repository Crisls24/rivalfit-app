import '../../../auth/domain/entities/user.dart';
import 'training_session.dart';

/// Suggested goal for one series, shared by every way of opening an exercise.
extension TrainingGoal on FitnessLevel {
  /// Seconds for the plank, repetitions for everything else.
  int goalFor(TrainingMovement movement) => switch (movement) {
    TrainingMovement.squat => suggestedSquatReps,
    TrainingMovement.pushUp => suggestedPushUpReps,
    TrainingMovement.crunch => suggestedCrunchReps,
    TrainingMovement.plank => suggestedPlankSeconds,
  };
}

extension TrainingDose on TrainingMovement {
  String doseLabel(int amount) =>
      this == TrainingMovement.plank ? '$amount s' : '$amount reps';
}
