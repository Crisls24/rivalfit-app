import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/data/datasources/training_session_file_store.dart';
import 'package:rivalfit/features/exercise/data/repositories/training_session_repository.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/domain/repositories/training_session_remote.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';

class _Store extends TrainingSessionFileStore {
  _Store({required super.root}) : super(ownerId: 'athlete');
  int loads = 0;

  @override
  Future<List<SavedTrainingSession>> load() {
    loads++;
    return super.load();
  }
}

class _Remote implements TrainingSessionRemote {
  Object? failure;
  int submits = 0;
  List<SavedTrainingSession> history = [];

  @override
  bool get enabled => true;

  @override
  Future<List<SavedTrainingSession>> fetchHistory(String ownerId) async =>
      history;

  @override
  Future<void> submit(SavedTrainingSession session) async {
    submits++;
    if (failure case final error?) throw error;
  }
}

TrainingSessionResult _result(String id, {int reps = 1, int hour = 10}) {
  final start = DateTime.utc(2026, 12, 1, hour);
  return TrainingSessionResult(
    sessionId: id,
    exerciseId: SquatSessionRules.exerciseId,
    rulesVersion: SquatSessionRules.version,
    source: TrainingSource.camera,
    startedAtUtc: start,
    endedAtUtc: start.add(const Duration(minutes: 1)),
    activeDuration: const Duration(seconds: 30),
    validReps: reps,
  );
}

void main() {
  late Directory root;
  late _Store store;
  late _Remote remote;
  late TrainingSessionRepository repository;
  late int emissions;
  late List<bool> syncing;
  final a = createTrainingSessionId();
  final b = createTrainingSessionId();

  setUp(() async {
    root = await Directory.systemTemp.createTemp('rivalfit_repository');
    store = _Store(root: root);
    remote = _Remote();
    repository = TrainingSessionRepository(
      store: store,
      remote: remote,
      currentOwner: () => 'athlete',
    );
    emissions = 0;
    syncing = [];
    await repository.load();
    repository.changes.listen((_) {
      emissions++;
      syncing.add(repository.syncing);
    });
  });
  tearDown(() async {
    repository.dispose();
    await root.delete(recursive: true);
  });

  /// What the disk holds must match what the app shows.
  Future<void> expectSameAsDisk() async {
    final disk = await TrainingSessionFileStore(
      root: root,
      ownerId: 'athlete',
    ).load();
    expect(
      repository.records.map((r) => r.toJson().toString()),
      disk.map((r) => r.toJson().toString()),
    );
  }

  test('a sync with nothing to send stays silent', () async {
    await repository.sync();
    await repository.sync();
    await pumpEventQueue();
    expect(emissions, 0);
  });

  test('checkpoints update the list without reading the history', () async {
    await repository.checkpoint(_result(a, reps: 1));
    await repository.checkpoint(_result(a, reps: 2));
    await repository.checkpoint(_result(b, hour: 12));
    await repository.checkpoint(_result(b, hour: 12));
    await pumpEventQueue();
    expect(store.loads, 1);
    expect(emissions, 3);
    expect(repository.records.map((r) => r.result.sessionId), [b, a]);
    expect(repository.records.last.result.validReps, 2);
    await expectSameAsDisk();
    await repository.discardDraft(b);
    expect(repository.records.single.result.sessionId, a);
    await expectSameAsDisk();
    expect(store.loads, 1);
  });

  test('a late checkpoint cannot undo a finished session', () async {
    remote.failure = StateError('offline');
    await repository.complete(_result(a, reps: 3));
    await repository.checkpoint(_result(a, reps: 2));
    await pumpEventQueue();
    expect(repository.records.single.state, SavedSessionState.pending);
    expect(repository.records.single.result.validReps, 3);
    await repository.discardDraft(a);
    expect(repository.records, hasLength(1));
  });

  test('sending is announced when it starts and when it ends', () async {
    remote.failure = StateError('offline');
    await repository.complete(_result(a));
    while (repository.syncing || remote.submits == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await pumpEventQueue();
    expect(syncing, contains(true));
    expect(syncing.last, isFalse);
    emissions = 0;
    // Waiting for its retry time: nothing to announce.
    await repository.sync();
    await pumpEventQueue();
    expect(emissions, 0);
    remote.failure = null;
    await repository.sync(force: true);
    expect(repository.records.single.state, SavedSessionState.confirmed);
    await expectSameAsDisk();
    expect(store.loads, 1);
  });

  test('restored history arrives in one change', () async {
    remote.history = [
      for (final id in [a, b])
        SavedTrainingSession(
          ownerId: 'athlete',
          result: _result(id),
          state: SavedSessionState.confirmed,
        ),
    ];
    await repository.sync();
    await pumpEventQueue();
    expect(repository.records, hasLength(2));
    expect(emissions, 1);
  });

  test('screens receive what the first sync brings', () async {
    remote.history = [
      SavedTrainingSession(
        ownerId: 'athlete',
        result: _result(a),
        state: SavedSessionState.confirmed,
      ),
    ];
    final scope = ProviderContainer(
      overrides: [
        trainingSessionRepositoryProvider.overrideWith((_) async => repository),
      ],
    );
    addTearDown(scope.dispose);
    final restored = Completer<void>();
    scope.listen(savedTrainingSessionsProvider, (_, next) {
      if (next.valueOrNull?.length == 1 && !restored.isCompleted) {
        restored.complete();
      }
    });
    await restored.future.timeout(const Duration(seconds: 5));
  });

  test('step sessions saved by older versions still open', () {
    final saved = SavedTrainingSession.fromJson({
      'version': 1,
      'owner_id': 'athlete',
      'state': 'personal',
      'attempts': 0,
      'retry_after': null,
      'error': null,
      'result': {
        'session_id': a,
        'exercise_id': 'cardio',
        'rules_version': 'cardio-pasos-v1',
        'source': 'stepSensor',
        'started_at': '2026-11-20T10:00:00.000Z',
        'ended_at': '2026-11-20T10:05:00.000Z',
        'active_duration_us': 240000000,
        'valid_reps': 0,
        'steps': 320,
      },
    });
    expect(saved.result.source, TrainingSource.stepSensor);
    expect(saved.result.measurementLabel, '320 pasos');
    expect(saved.result.eligibleForLocalHistory, isTrue);
  });
}
