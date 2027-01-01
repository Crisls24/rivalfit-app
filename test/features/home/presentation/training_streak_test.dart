import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/home/presentation/training_streak.dart';

SavedTrainingSession _session(
  DateTime ended, {
  TrainingMovement movement = TrainingMovement.squat,
  TrainingSource source = TrainingSource.camera,
  SavedSessionState state = SavedSessionState.pending,
  int reps = 10,
  Duration hold = Duration.zero,
  int steps = 0,
}) => SavedTrainingSession(
  ownerId: 'me',
  state: state,
  result: TrainingSessionResult(
    sessionId: '$ended $movement',
    exerciseId: source == TrainingSource.stepSensor ? 'cardio' : movement.id,
    rulesVersion: movement.rulesVersion,
    source: source,
    startedAtUtc: ended.subtract(const Duration(minutes: 1)),
    endedAtUtc: ended,
    activeDuration: const Duration(minutes: 1),
    validReps: reps,
    holdDuration: hold,
    steps: steps,
  ),
);

void main() {
  final now = DateTime(2027, 1, 1, 9);

  test('nothing trained', () {
    expect(trainingStreak(const [], now), (
      days: 0,
      best: 0,
      trainedToday: false,
    ));
  });

  test('counts days in a row once each, across a month and a year', () {
    final sessions = [
      _session(DateTime(2027, 1, 1, 0, 5)),
      _session(DateTime(2026, 12, 31, 23, 55)),
      _session(DateTime(2026, 12, 31, 8)),
      _session(DateTime(2026, 12, 30, 12)),
    ];
    expect(trainingStreak(sessions, now), (
      days: 3,
      best: 3,
      trainedToday: true,
    ));
  });

  test('today only ends the streak once it is over', () {
    final sessions = [
      _session(DateTime(2026, 12, 31, 12)),
      _session(DateTime(2026, 12, 30, 12)),
    ];
    expect(trainingStreak(sessions, DateTime(2027, 1, 1, 23, 59)), (
      days: 2,
      best: 2,
      trainedToday: false,
    ));
    expect(trainingStreak(sessions, DateTime(2027, 1, 2)), (
      days: 0,
      best: 2,
      trainedToday: false,
    ));
  });

  test('keeps the best streak after a new one starts', () {
    final sessions = [
      _session(DateTime(2027, 1, 1, 8)),
      for (var day = 10; day < 15; day++) _session(DateTime(2026, 12, day, 8)),
    ];
    expect(trainingStreak(sessions, now), (
      days: 1,
      best: 5,
      trainedToday: true,
    ));
  });

  test('crunches and planks count; steps, drafts and empty sets do not', () {
    final sessions = [
      _session(
        DateTime(2027, 1, 1, 8),
        movement: TrainingMovement.plank,
        state: SavedSessionState.personal,
        reps: 0,
        hold: const Duration(seconds: 20),
      ),
      _session(
        DateTime(2026, 12, 31, 8),
        movement: TrainingMovement.crunch,
        state: SavedSessionState.personal,
      ),
      _session(
        DateTime(2026, 12, 30, 8),
        source: TrainingSource.stepSensor,
        state: SavedSessionState.personal,
        reps: 0,
        steps: 9000,
      ),
      _session(DateTime(2026, 12, 30, 9), state: SavedSessionState.draft),
      _session(DateTime(2026, 12, 30, 10), state: SavedSessionState.rejected),
      _session(DateTime(2026, 12, 30, 11), reps: 0),
    ];
    expect(trainingStreak(sessions, now).days, 2);
  });

  test('ignores days that have not come yet', () {
    final sessions = [
      _session(DateTime(2027, 1, 3, 8)),
      _session(DateTime(2027, 1, 1, 8)),
    ];
    expect(trainingStreak(sessions, now), (
      days: 1,
      best: 1,
      trainedToday: true,
    ));
  });
}
