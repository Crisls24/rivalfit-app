import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _channel = MethodChannel('rivalfit/daily_steps');

/// Same goal in Entrenar and Perfil.
const dailyStepsGoal = 6000;

typedef TodaySteps = ({DateTime day, int steps});

/// Today's total as Entrenar shows it, live estimate included. Null until it
/// is known and after the permission is withdrawn.
final todayStepsProvider = StateProvider<TodaySteps?>((_) => null);

/// The only access to the native daily steps channel.
Future<Map<String, dynamic>?> callDailySteps(
  String method, {
  Map<String, Object?>? arguments,
  Duration? timeout,
}) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return const {'status': 'unsupported'};
  }
  try {
    final response = _channel.invokeMapMethod<String, dynamic>(
      method,
      arguments,
    );
    return await (timeout == null ? response : response.timeout(timeout));
  } on MissingPluginException {
    return const {'status': 'unsupported'};
  }
}

String stepsDayKey(DateTime day) => day.toIso8601String().split('T').first;

/// Uses the higher of both readings for today, never one from another day.
Map<String, int> withTodaySteps(
  Map<String, int> days,
  TodaySteps? today,
  DateTime now,
) {
  if (today == null ||
      today.steps == 0 ||
      stepsDayKey(today.day) != stepsDayKey(now)) {
    return days;
  }
  final key = stepsDayKey(now);
  return {...days, key: math.max(days[key] ?? 0, today.steps)};
}
