import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/presentation/controllers/auth_controller.dart';

typedef WeightEntry = ({DateTime day, double kg});

double? parseWeightEntry(String value) {
  final kg = double.tryParse(value.trim().replaceAll(',', '.'));
  return kg != null && kg.isFinite && kg >= 0.01 && kg <= 999 ? kg : null;
}

final weightHistoryProvider = FutureProvider.autoDispose<List<WeightEntry>>((
  ref,
) async {
  final owner = ref.watch(
    authControllerProvider.select((state) => state.user?.id),
  );
  if (owner == null) return const [];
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
});

Future<void> saveWeightEntry(String userId, double kg) async {
  final client = Supabase.instance.client;
  if (client.auth.currentUser?.id != userId) {
    throw StateError('La cuenta activa cambió');
  }
  final now = DateTime.now();
  final day = DateTime(
    now.year,
    now.month,
    now.day,
  ).toIso8601String().split('T').first;
  await client
      .rpc<void>('save_my_weight', params: {'p_day': day, 'p_kg': kg})
      .timeout(const Duration(seconds: 15));
}
