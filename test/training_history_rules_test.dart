import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/core/steps/daily_steps.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/exercise/data/datasources/training_session_file_store.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/domain/models/training_goal.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/home/presentation/training_progress.dart';
import 'package:rivalfit/features/profile/presentation/profile_activity.dart';

final _ended = DateTime(2026, 12, 2, 12);

SavedTrainingSession _session(
  String exercise,
  SavedSessionState state, {
  int reps = 0,
  int hold = 0,
  int steps = 0,
}) => SavedTrainingSession(
  ownerId: 'athlete',
  state: state,
  result: TrainingSessionResult(
    sessionId: createTrainingSessionId(),
    exerciseId: exercise,
    rulesVersion: '$exercise-v1',
    source: exercise == 'cardio'
        ? TrainingSource.stepSensor
        : TrainingSource.camera,
    startedAtUtc: _ended.subtract(const Duration(minutes: 2)),
    endedAtUtc: _ended,
    activeDuration: const Duration(minutes: 1),
    validReps: reps,
    holdDuration: Duration(seconds: hold),
    steps: steps,
  ),
);

void main() {
  final sessions = [
    _session('sentadillas', SavedSessionState.confirmed, reps: 5),
    _session('lagartijas', SavedSessionState.pending, reps: 4),
    _session('abdominales', SavedSessionState.personal, reps: 3),
    _session('plancha', SavedSessionState.personal, hold: 40),
    _session('cardio', SavedSessionState.personal, steps: 200),
    _session('sentadillas', SavedSessionState.rejected, reps: 9),
    _session('sentadillas', SavedSessionState.draft, reps: 9),
  ];

  test('reps and time in Perfil come from the same sessions', () {
    expect(sessions.map((session) => session.countsAsWorkout), [
      true,
      true,
      true,
      true,
      false,
      false,
      false,
    ]);
    final activity = summarizeProfileActivity(
      [...sessions, sessions.first],
      const {},
      const [],
      _ended,
    );
    expect(activity.reps, 12);
    expect(activity.duration, const Duration(minutes: 4));
    expect(activity.calories, isNull);
  });

  test('core work is reported without adding to the rank', () {
    final progress = TrainingProgress.fromSessions(sessions);
    expect(progress.coreReps, 3);
    expect(progress.plankSeconds, 40);
    expect(progress.confirmedReps, 5);
    expect(progress.pendingReps, 4);
  });

  test('every movement has a goal for each level', () {
    expect(
      [
        for (final movement in TrainingMovement.values)
          movement.doseLabel(FitnessLevel.intermediate.goalFor(movement)),
      ],
      ['16 reps', '15 reps', '15 reps', '30 s'],
    );
  });

  test("today's steps use the higher reading of the same day", () {
    final today = (day: DateTime(2026, 12, 2), steps: 500);
    expect(withTodaySteps({'2026-12-02': 450}, today, _ended), {
      '2026-12-02': 500,
    });
    expect(withTodaySteps({'2026-12-02': 600}, today, _ended), {
      '2026-12-02': 600,
    });
    expect(
      withTodaySteps(const {}, today, _ended.add(const Duration(days: 1))),
      isEmpty,
    );
  });

  test('only interrupted and rejected sessions can be deleted', () async {
    final root = await Directory.systemTemp.createTemp('rivalfit_store');
    addTearDown(() => root.delete(recursive: true));
    final store = TrainingSessionFileStore(root: root, ownerId: 'athlete');
    for (final session in sessions) {
      await store.save(session);
    }
    for (final session in sessions) {
      await store.deleteDraft(session.result.sessionId);
    }
    final left = await store.load();
    expect(left.map((session) => session.state).toSet(), {
      SavedSessionState.confirmed,
      SavedSessionState.pending,
      SavedSessionState.personal,
    });
    expect(left, hasLength(5));
  });
}
