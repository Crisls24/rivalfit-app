import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../exercise/domain/models/saved_training_session.dart';
import '../../exercise/domain/models/training_session.dart';
import 'weight_history.dart';

final profileStepsProvider = FutureProvider.autoDispose<Map<String, int>>((
  ref,
) async {
  try {
    final response = await const MethodChannel('rivalfit/daily_steps')
        .invokeMapMethod<String, dynamic>('week')
        .timeout(const Duration(seconds: 12));
    final days = response?['days'] as Map? ?? const {};
    return days.map((day, steps) => MapEntry(day as String, steps as int));
  } on MissingPluginException {
    return const {};
  }
});

typedef ActivityDay = ({double training, double walking});
typedef ProfileActivity = ({
  int reps,
  Duration duration,
  List<ActivityDay?> days,
  int? average,
});

ProfileActivity summarizeProfileActivity(
  List<SavedTrainingSession> sessions,
  Map<String, int> steps,
  List<WeightEntry> weights,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
  final sunday = DateTime(monday.year, monday.month, monday.day + 7);
  final timeByDay = List.filled(7, Duration.zero);
  var reps = 0;
  var duration = Duration.zero;
  final seen = <String>{};
  for (final session in sessions) {
    final result = session.result;
    if (result.source != TrainingSource.camera) continue;
    final confirmed =
        session.state == SavedSessionState.confirmed &&
        result.eligibleForSubmission;
    final tracked =
        confirmed ||
        (session.state == SavedSessionState.pending &&
            result.eligibleForSubmission) ||
        (session.state == SavedSessionState.personal &&
            result.eligibleForLocalHistory);
    final ended = result.endedAtUtc.toLocal();
    if (!tracked ||
        ended.isBefore(monday) ||
        !ended.isBefore(sunday) ||
        !seen.add(result.sessionId)) {
      continue;
    }
    if (confirmed) reps += result.validReps;
    duration += result.activeDuration;
    timeByDay[ended.weekday - 1] += result.activeDuration;
  }
  final days = List<ActivityDay?>.generate(7, (index) {
    final date = DateTime(monday.year, monday.month, monday.day + index);
    if (date.isAfter(today)) return null;
    final kg = weights
        .where((entry) => !entry.day.isAfter(date))
        .firstOrNull
        ?.kg;
    final stepCount = steps[date.toIso8601String().split('T').first];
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
  return (
    reps: reps,
    duration: duration,
    days: days,
    average: observed.isEmpty
        ? null
        : (observed.fold(0.0, (sum, day) => sum + day.training + day.walking) /
                  observed.length)
              .round(),
  );
}
