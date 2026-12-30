import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/core/steps/daily_steps.dart';

import '../../exercise/domain/models/saved_training_session.dart';
import 'weight_history.dart';

typedef ProfileSteps = ({String status, Map<String, int> days});
typedef ProfilePeriod = ({DateTime start, int days});

final profileStepsProvider = FutureProvider.autoDispose
    .family<ProfileSteps, ProfilePeriod>((ref, period) async {
      final response = await callDailySteps(
        'week',
        arguments: {'start': stepsDayKey(period.start), 'days': period.days},
        timeout: const Duration(seconds: 25),
      );
      final days = response?['days'] as Map? ?? const {};
      return (
        status: response?['status'] as String? ?? 'unsupported',
        days: days.map((day, steps) => MapEntry(day as String, steps as int)),
      );
    });

typedef ActivityDay = ({double training, double walking});
typedef ProfileActivity = ({
  int reps,
  Duration duration,
  List<ActivityDay?> days,
  int? average,
  int? calories,
});

DateTime? firstProfileRecord(
  Iterable<SavedTrainingSession> sessions,
  Iterable<WeightEntry> weights,
  Iterable<String> stepDates,
) {
  DateTime? first;
  void include(DateTime? value) {
    if (value == null) return;
    final day = DateTime(value.year, value.month, value.day);
    if (first == null || day.isBefore(first!)) first = day;
  }

  for (final entry in weights) {
    include(entry.day);
  }
  for (final session in sessions) {
    if (session.countsAsWorkout) {
      include(session.result.endedAtUtc.toLocal());
    }
  }
  for (final date in stepDates) {
    include(DateTime.tryParse(date));
  }
  return first;
}

ProfileActivity summarizeProfileActivity(
  List<SavedTrainingSession> sessions,
  Map<String, int> steps,
  List<WeightEntry> weights,
  DateTime now, {
  ProfilePeriod? period,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final first =
      period?.start ?? DateTime(now.year, now.month, now.day - now.weekday + 1);
  final length = period?.days ?? 7;
  final end = DateTime(first.year, first.month, first.day + length);
  final timeByDay = List.filled(length, Duration.zero);
  final dates = List.generate(
    length,
    (i) => DateTime(first.year, first.month, first.day + i),
  );
  final indices = {for (final (i, date) in dates.indexed) date: i};
  var reps = 0;
  var duration = Duration.zero;
  final seen = <String>{};
  for (final session in sessions) {
    final result = session.result;
    final ended = result.endedAtUtc.toLocal();
    if (!session.countsAsWorkout ||
        ended.isBefore(first) ||
        !ended.isBefore(end) ||
        !seen.add(result.sessionId)) {
      continue;
    }
    reps += result.validReps;
    duration += result.activeDuration;
    final day = DateTime(ended.year, ended.month, ended.day);
    timeByDay[indices[day]!] += result.activeDuration;
  }
  final days = List<ActivityDay?>.generate(length, (index) {
    final date = dates[index];
    if (date.isAfter(today)) return null;
    // [weights] goes from newest to oldest. Days before the first record use
    // that record, so calories cover the same days as time and reps.
    final kg =
        (weights.where((entry) => !entry.day.isAfter(date)).firstOrNull ??
                weights.lastOrNull)
            ?.kg;
    final stepCount = steps[stepsDayKey(date)];
    final trainingTime = timeByDay[index];
    if (kg == null || (stepCount == null && trainingTime == Duration.zero)) {
      return null;
    }
    // Approximate active energy above rest. Steps assume a 100 steps/min
    // walking cadence; active training uses moderate calisthenics (3.8 MET).
    return (
      training: (3.8 - 1) * kg * trainingTime.inSeconds / 3600,
      walking: (3.0 - 1) * kg * (stepCount ?? 0) / 6000,
    );
  });
  final observed = days.whereType<ActivityDay>().toList();
  final calories = observed.fold(
    0.0,
    (sum, day) => sum + day.training + day.walking,
  );
  return (
    reps: reps,
    duration: duration,
    days: days,
    average: observed.isEmpty ? null : (calories / observed.length).round(),
    calories: observed.isEmpty ? null : calories.round(),
  );
}
