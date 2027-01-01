import '../../exercise/domain/models/saved_training_session.dart';

typedef TrainingStreak = ({int days, int best, bool trainedToday});

/// Days in a row with at least one session that counts as a workout, by the
/// phone's calendar. A day without one only ends the streak once it is over,
/// so [TrainingStreak.days] still holds yesterday's streak during today.
TrainingStreak trainingStreak(
  Iterable<SavedTrainingSession> sessions,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final trained = <DateTime>{};
  for (final session in sessions) {
    if (!session.countsAsWorkout) continue;
    final ended = session.result.endedAtUtc.toLocal();
    final day = DateTime(ended.year, ended.month, ended.day);
    // A later day means that the phone's clock was moved back.
    if (!day.isAfter(today)) trained.add(day);
  }
  // Not a 24-hour step, which would fail when the clocks change.
  DateTime before(DateTime day) => DateTime(day.year, day.month, day.day - 1);

  var best = 0;
  var run = 0;
  DateTime? previous;
  for (final day in trained.toList()..sort()) {
    run = before(day) == previous ? run + 1 : 1;
    if (run > best) best = run;
    previous = day;
  }
  final trainedToday = previous == today;
  return (
    days: trainedToday || previous == before(today) ? run : 0,
    best: best,
    trainedToday: trainedToday,
  );
}
