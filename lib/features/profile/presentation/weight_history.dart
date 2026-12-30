import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/presentation/controllers/auth_controller.dart';
import '../domain/body_limits.dart';

typedef WeightEntry = ({DateTime day, double kg});

final saveWeightEntryProvider = Provider((_) => saveWeightEntry);

double? parseWeightEntry(String value) => BodyLimits.parseWeight(value);

final weightHistoryProvider = FutureProvider.autoDispose<List<WeightEntry>>((
  ref,
) async {
  final owner = ref.watch(
    authControllerProvider.select((state) => state.user?.id),
  );
  if (owner == null) return const [];
  return _loadWeightHistory(owner);
});

Future<List<WeightEntry>> _loadWeightHistory(String owner) async {
  const pageSize = 200;
  final entries = <WeightEntry>[];
  String? before;
  while (true) {
    final client = Supabase.instance.client;
    if (client.auth.currentUser?.id != owner) return const [];
    final rows = await client
        .rpc<List<dynamic>>('my_weight_entries', params: {'p_before': before})
        .timeout(const Duration(seconds: 15));
    for (final row in rows) {
      entries.add((
        day: DateTime.parse(row['measured_on'] as String),
        kg: (row['weight_kg'] as num).toDouble(),
      ));
    }
    if (rows.length < pageSize) return entries;
    before = rows.last['measured_on'] as String;
  }
}

/// Keep an existing history intact if profile setup is retried.
Future<void> saveInitialWeight(String userId, double kg) async {
  final history = await _loadWeightHistory(userId);
  if (history.isEmpty) await saveWeightEntry(userId, kg);
}

Future<WeightEntry> saveWeightEntry(String userId, double kg) async {
  final client = Supabase.instance.client;
  if (client.auth.currentUser?.id != userId) {
    throw StateError('La cuenta activa cambió');
  }
  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day);
  final dayKey = day.toIso8601String().split('T').first;
  final rounded = (kg * 100).round() / 100;
  await client
      .rpc<void>('save_my_weight', params: {'p_day': dayKey, 'p_kg': rounded})
      .timeout(const Duration(seconds: 15));
  return (day: day, kg: rounded);
}
