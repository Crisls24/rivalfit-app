import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:rivalfit/core/league_demo_mode.dart';

import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/datasources/training_session_file_store.dart';
import '../../data/datasources/training_session_supabase_remote.dart';
import '../../data/repositories/training_session_repository.dart';
import '../../domain/models/saved_training_session.dart';
import '../../domain/repositories/training_session_remote.dart';

final trainingLeaguePointsProvider = FutureProvider.autoDispose
    .family<int, String>((ref, sessionId) async {
      if (leagueDemoMode) return 0;
      final owner = ref.watch(
        authControllerProvider.select((state) => state.user?.id),
      );
      if (owner == null) throw StateError('No session account');
      return TrainingSessionSupabaseRemote(Supabase.instance.client)
          .leaguePoints(ownerId: owner, sessionId: sessionId);
    });

/// Whether the server already gives points per exercise. While it is unknown
/// the app must not state any value.
final exercisePointsActiveProvider = FutureProvider.autoDispose<bool>((
  ref,
) async {
  if (leagueDemoMode) return false;
  try {
    return await Supabase.instance.client
        .rpc<bool>('exercise_points_active_v1')
        .timeout(const Duration(seconds: 12));
  } on PostgrestException catch (error) {
    if (error.code != 'PGRST202') rethrow;
    return false;
  }
});

final trainingSessionRepositoryProvider =
    FutureProvider.autoDispose<TrainingSessionRepository?>((ref) async {
      final owner = ref.watch(
        authControllerProvider.select((state) => state.user?.id),
      );
      if (owner == null) return null;
      var disposed = false;
      TrainingSessionRepository? repository;
      ref.onDispose(() {
        disposed = true;
        repository?.dispose();
      });
      final root = await getApplicationDocumentsDirectory();
      if (disposed) return null;
      final client = Supabase.instance.client;
      repository = TrainingSessionRepository(
        store: TrainingSessionFileStore(
          root: leagueDemoMode ? Directory('${root.path}/league_demo') : root,
          ownerId: owner,
        ),
        remote: leagueDemoMode
            ? const _DemoTrainingRemote()
            : TrainingSessionSupabaseRemote(
                client,
                enabled: const bool.fromEnvironment('TRAINING_SYNC_ENABLED'),
              ),
        currentOwner: () => client.auth.currentUser?.id ?? '',
      );
      return repository;
    });

class _DemoTrainingRemote implements TrainingSessionRemote {
  const _DemoTrainingRemote();

  @override
  bool get enabled => false;

  @override
  Future<List<SavedTrainingSession>> fetchHistory(String ownerId) async => [];

  @override
  Future<void> submit(SavedTrainingSession session) async {
    throw const TrainingSessionRejected();
  }
}

final savedTrainingSessionsProvider =
    StreamProvider.autoDispose<List<SavedTrainingSession>>((ref) async* {
      final repository = await ref.watch(
        trainingSessionRepositoryProvider.future,
      );
      if (repository == null) {
        yield [];
        return;
      }
      await repository.load();
      // Changes are buffered from here on, so none is lost before the loop
      // below starts listening.
      final updates = StreamController<void>();
      final subscription = repository.changes.listen(
        updates.add,
        onDone: updates.close,
      );
      try {
        yield repository.records;
        unawaited(repository.sync().catchError((Object _) {}));
        await for (final _ in updates.stream) {
          yield repository.records;
        }
      } finally {
        await subscription.cancel();
      }
    });
