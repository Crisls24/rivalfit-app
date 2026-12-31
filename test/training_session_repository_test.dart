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
  Duration delay = Duration.zero;

  @override
  Future<SavedTrainingSession> save(SavedTrainingSession record) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return super.save(record);
  }

  @override
  Future<List<SavedTrainingSession>> load() {
    loads++;
    return super.load();
  }
}

class _Remote implements TrainingSessionRemote {
  Object? failure;
  int submits = 0;
  List<SavedTrainingSession> sent = [];
  List<SavedTrainingSession> history = [];

  @override
  bool get enabled => true;

  @override
  Future<List<SavedTrainingSession>> fetchHistory(String ownerId) async =>
      history;

  @override
  Future<void> submit(SavedTrainingSession session) async {
    submits++;
    sent.add(session);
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
    // Reads and writes run in order: this waits for the ones left.
    await store.load();
    await root.delete(recursive: true);
  });

  /// Fails well before the periodic check could hide a missed retry.
  Future<void> until(bool Function() done) async {
    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed > const Duration(seconds: 15)) fail('Still waiting');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  bool allConfirmed() => repository.records.every(
    (record) => record.state == SavedSessionState.confirmed,
  );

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

  test('without connection every try is soon and only one is sent', () async {
    remote.failure = const TrainingSessionUnreachable();
    repository.dispose();
    repository = TrainingSessionRepository(
      store: store,
      remote: remote,
      currentOwner: () => 'athlete',
      reconnectInterval: const Duration(milliseconds: 20),
    );
    await store.save(
      SavedTrainingSession(
        ownerId: 'athlete',
        result: _result(b, hour: 12),
        state: SavedSessionState.pending,
      ),
    );
    await repository.complete(_result(a));
    while (remote.submits < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    // Trying again in the background does not redraw anything.
    var changes = 0;
    repository.changes.listen((_) => changes++);
    while (remote.submits < 8) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(changes, 0);
    expect(remote.sent.map((r) => r.result.sessionId).toSet(), hasLength(1));
    // The connection is back: both go up without waiting or being asked.
    remote.failure = null;
    await until(allConfirmed);
    expect(repository.records, hasLength(2));
    await expectSameAsDisk();
  });

  test('a set from a phone with the clock ahead waits and goes up', () async {
    remote.failure = const TrainingSessionTooEarly(Duration(milliseconds: 60));
    await repository.complete(_result(a));
    while (remote.submits == 0 || repository.syncing) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(repository.records.single.state, SavedSessionState.pending);
    expect(repository.records.single.attempts, 0);
    remote.failure = null;
    await until(allConfirmed);
  });

  test('a slow phone does not miss the moment to try again', () async {
    remote.failure = const TrainingSessionTooEarly(Duration(milliseconds: 1));
    store.delay = const Duration(milliseconds: 60);
    await repository.complete(_result(a));
    await until(() => remote.submits == 1);
    remote.failure = null;
    await until(allConfirmed);
  });

  test('moving the clock back does not hold a pending set', () async {
    await store.save(
      SavedTrainingSession(
        ownerId: 'athlete',
        result: _result(a),
        state: SavedSessionState.pending,
        attempts: 3,
        retryAfter: DateTime.now().toUtc().add(const Duration(hours: 5)),
      ),
    );
    repository.dispose();
    repository = TrainingSessionRepository(
      store: store,
      remote: remote,
      currentOwner: () => 'athlete',
    );
    await repository.sync();
    expect(repository.records.single.state, SavedSessionState.confirmed);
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

  TrainingSessionResult plank(String id) {
    final start = DateTime.utc(2026, 12, 1, 9);
    return TrainingSessionResult(
      sessionId: id,
      exerciseId: TrainingMovement.plank.id,
      rulesVersion: TrainingMovement.plank.rulesVersion,
      source: TrainingSource.camera,
      startedAtUtc: start,
      endedAtUtc: start.add(const Duration(minutes: 1)),
      activeDuration: const Duration(seconds: 50),
      validReps: 0,
      holdDuration: const Duration(microseconds: 45000001),
    );
  }

  test('planks already on the phone are uploaded once', () async {
    // Exactly what earlier versions of the app left on disk.
    final old = SavedTrainingSession(
      ownerId: 'athlete',
      result: plank(a),
      state: SavedSessionState.personal,
    );
    expect(old.toJson(), isNot(contains('synced')));
    await store.save(old);
    repository.dispose();
    repository = TrainingSessionRepository(
      store: store,
      remote: remote,
      currentOwner: () => 'athlete',
    );
    await repository.sync();
    await repository.sync(force: true);
    expect(remote.sent.single.result.sessionId, a);
    final saved = repository.records.single;
    expect(saved.state, SavedSessionState.personal);
    expect(saved.synced, isTrue);
    expect(saved.countsAsWorkout, isTrue);
    await expectSameAsDisk();
  });

  /// Waits for a send that the repository started on its own.
  Future<void> idle(int submitsBefore) async {
    while (repository.syncing || remote.submits == submitsBefore) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await pumpEventQueue();
  }

  test('a plank that cannot be uploaded stays and is retried', () async {
    for (final failure in [
      StateError('offline'),
      const TrainingSessionRejected(),
    ]) {
      final before = remote.submits;
      remote.failure = failure;
      await repository.complete(plank(a));
      await repository.sync(force: true);
      await idle(before);
      final saved = repository.records.single;
      expect(saved.state, SavedSessionState.personal);
      expect(saved.synced, isFalse);
      expect(saved.retryAfter, isNotNull);
    }
    remote.failure = null;
    await repository.sync(force: true);
    expect(repository.records.single.synced, isTrue);
  });

  test('a new install restores planks without sending them again', () async {
    remote.history = [
      SavedTrainingSession(
        ownerId: 'athlete',
        result: plank(a),
        state: SavedSessionState.personal,
        synced: true,
      ),
    ];
    await repository.sync();
    await repository.sync(force: true);
    expect(remote.submits, 0);
    expect(repository.records.single.synced, isTrue);
    expect(
      repository.records.single.result.holdDuration,
      const Duration(microseconds: 45000001),
    );
    await expectSameAsDisk();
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
