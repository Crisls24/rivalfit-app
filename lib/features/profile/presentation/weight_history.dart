import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/presentation/controllers/auth_controller.dart';
import '../data/weight_file_store.dart';
import '../data/weight_repository.dart';
import '../domain/body_limits.dart';
import '../domain/weight_entry.dart';

export '../domain/weight_entry.dart';

double? parseWeightEntry(String value) => BodyLimits.parseWeight(value);

/// Kept alive by the home page, so a weight recorded offline is uploaded even
/// if Perfil is not opened again.
final weightRepositoryProvider = FutureProvider.autoDispose<WeightRepository?>((
  ref,
) async {
  final owner = ref.watch(
    authControllerProvider.select((state) => state.user?.id),
  );
  if (owner == null) return null;
  var disposed = false;
  WeightRepository? repository;
  ref.onDispose(() {
    disposed = true;
    repository?.dispose();
  });
  final root = await getApplicationDocumentsDirectory();
  if (disposed) return null;
  final client = Supabase.instance.client;
  repository = WeightRepository(
    store: WeightFileStore(root: root, ownerId: owner),
    remote: const _SupabaseWeights(),
    currentOwner: () => client.auth.currentUser?.id,
  );
  unawaited(repository.sync().catchError((Object _) {}));
  return repository;
});

/// Saves on the phone; the upload follows when there is a connection.
final saveWeightEntryProvider = Provider(
  (ref) => (String userId, double kg) async {
    final repository = await ref.read(weightRepositoryProvider.future);
    if (repository == null || repository.store.ownerId != userId) {
      throw StateError('La cuenta activa cambió');
    }
    return repository.save(kg);
  },
);

/// What the phone holds first, then whatever the server brings.
final weightHistoryProvider = StreamProvider.autoDispose<List<WeightEntry>>((
  ref,
) {
  final output = StreamController<List<WeightEntry>>();
  StreamSubscription<void>? changes;
  ref.onDispose(() {
    unawaited(changes?.cancel());
    unawaited(output.close());
  });

  Future<void> start() async {
    final repository = await ref.watch(weightRepositoryProvider.future);
    if (output.isClosed) return;
    if (repository == null) {
      output.add(const []);
      return;
    }
    await repository.load();
    if (output.isClosed) return;
    void show() {
      final failure = repository.failure;
      if (repository.downloaded || repository.entries.isNotEmpty) {
        output.add(repository.entries);
      }
      // With a downloaded history there is nothing to retry by hand.
      if (!repository.downloaded && failure != null) output.addError(failure);
    }

    changes = repository.changes.listen((_) => show());
    show();
    await repository.sync();
  }

  unawaited(
    start().catchError((Object error, StackTrace stack) {
      if (!output.isClosed) output.addError(error, stack);
    }),
  );
  return output.stream;
});

class _SupabaseWeights implements WeightRemote {
  const _SupabaseWeights();

  @override
  Future<List<WeightEntry>> fetch(String ownerId) =>
      _loadWeightHistory(ownerId);

  @override
  Future<void> save(String ownerId, WeightEntry entry) =>
      _uploadWeight(ownerId, entry);
}

Future<List<WeightEntry>> _loadWeightHistory(String owner) async {
  const pageSize = 200;
  final entries = <WeightEntry>[];
  String? before;
  while (true) {
    final client = Supabase.instance.client;
    if (client.auth.currentUser?.id != owner) {
      throw StateError('La cuenta activa cambió');
    }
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
  if (history.isNotEmpty) return;
  final now = DateTime.now();
  await _uploadWeight(userId, (
    day: DateTime(now.year, now.month, now.day),
    kg: (kg * 100).round() / 100,
  ));
}

Future<void> _uploadWeight(String userId, WeightEntry entry) async {
  final client = Supabase.instance.client;
  if (client.auth.currentUser?.id != userId) {
    throw StateError('La cuenta activa cambió');
  }
  final dayKey = entry.day.toIso8601String().split('T').first;
  await client
      .rpc<void>('save_my_weight', params: {'p_day': dayKey, 'p_kg': entry.kg})
      .timeout(const Duration(seconds: 15));
}
