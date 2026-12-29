import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../domain/models/saved_training_session.dart';
import '../../domain/models/training_session.dart';
import '../../domain/repositories/training_session_remote.dart';
import '../datasources/training_session_file_store.dart';

class TrainingSessionRepository {
  final TrainingSessionFileStore store;
  final TrainingSessionRemote remote;
  final String Function() currentOwner;
  final DateTime Function() now;
  final _changes = StreamController<void>.broadcast();
  List<SavedTrainingSession> _records = [];
  Future<void>? _loading;
  bool _syncing = false;
  bool _sending = false;
  bool _historyRestored = false;
  bool _closed = false;
  Timer? _timer;

  TrainingSessionRepository({
    required this.store,
    required this.remote,
    required this.currentOwner,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now {
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(sync().catchError((Object _) {}));
    });
  }

  List<SavedTrainingSession> get records => List.unmodifiable(_records);
  Stream<void> get changes => _changes.stream;

  /// True only while results are being sent, not on every periodic check.
  bool get syncing => _sending;
  bool get _ownsAccount => !_closed && currentOwner() == store.ownerId;

  Future<void> load() => _loading ??= _refresh().catchError((Object error) {
    _loading = null;
    throw error;
  });

  void _emit() {
    if (!_closed) _changes.add(null);
  }

  Future<void> _refresh() async {
    _records = await store.load();
    _emit();
  }

  /// Mirrors in memory what [store] kept, without reading the history again.
  void _remember(Iterable<SavedTrainingSession> stored) {
    final byId = {for (final r in _records) r.result.sessionId: r};
    var changed = false;
    for (final record in stored) {
      final id = record.result.sessionId;
      final known = byId[id];
      if (known != null &&
          jsonEncode(known.toJson()) == jsonEncode(record.toJson())) {
        continue;
      }
      byId[id] = record;
      changed = true;
    }
    if (!changed) return;
    _records = byId.values.toList()
      ..sort((a, b) => b.result.startedAtUtc.compareTo(a.result.startedAtUtc));
    _emit();
  }

  Future<void> checkpoint(TrainingSessionResult result) async {
    if (!_ownsAccount) throw StateError('Session account changed');
    await load();
    final stored = await store.save(
      SavedTrainingSession(
        ownerId: store.ownerId,
        result: result,
        state: SavedSessionState.draft,
      ),
    );
    _remember([stored]);
  }

  Future<void> complete(TrainingSessionResult result) async {
    if (!_ownsAccount) throw StateError('Session account changed');
    await load();
    if (!result.eligibleForSubmission && !result.eligibleForLocalHistory) {
      await discardDraft(result.sessionId);
      return;
    }
    final existing = _records.where(
      (r) => r.result.sessionId == result.sessionId,
    );
    if (existing.isNotEmpty &&
        existing.first.state != SavedSessionState.draft) {
      if (jsonEncode(existing.first.result.toJson()) !=
          jsonEncode(result.toJson())) {
        throw StateError('Session identity conflict');
      }
      return;
    }
    final stored = await store.save(
      SavedTrainingSession(
        ownerId: store.ownerId,
        result: result,
        state: result.eligibleForSubmission
            ? SavedSessionState.pending
            : SavedSessionState.personal,
      ),
    );
    _remember([stored]);
    if (result.eligibleForSubmission) {
      unawaited(sync().catchError((Object _) {}));
    }
  }

  Future<void> discardDraft(String id) async {
    if (!_ownsAccount) throw StateError('Session account changed');
    if (!await store.deleteDraft(id)) return;
    final left = _records.where((r) => r.result.sessionId != id).toList();
    if (left.length == _records.length) return;
    _records = left;
    _emit();
  }

  Future<void> sync({bool force = false}) async {
    if (_syncing || !_ownsAccount || (!remote.enabled && _historyRestored)) {
      return;
    }
    _syncing = true;
    try {
      await load();
      final pending = remote.enabled
          ? _records
                .where(
                  (r) =>
                      r.state == SavedSessionState.pending &&
                      (force ||
                          r.retryAfter == null ||
                          !now().isBefore(r.retryAfter!)),
                )
                .toList()
          : const <SavedTrainingSession>[];
      if (pending.isNotEmpty) {
        _sending = true;
        _emit();
      }
      for (final record in pending) {
        if (!_ownsAccount) return;
        final attempts = record.attempts + 1;
        final delay = min(900, 15 * pow(2, min(attempts - 1, 6)).toInt());
        final sending = record.withSync(
          state: SavedSessionState.pending,
          attempts: attempts,
          retryAfter: now().toUtc().add(Duration(seconds: delay)),
        );
        // Persist retry timing before the request; process death cannot create
        // an unbounded retry loop. The immutable session ID never changes.
        _remember([await store.save(sending)]);
        SavedTrainingSession response;
        try {
          await remote.submit(sending);
          response = sending.withSync(state: SavedSessionState.confirmed);
        } on TrainingSessionRejected {
          response = sending.withSync(
            state: SavedSessionState.rejected,
            error: 'El servidor no pudo aceptar esta sesión. El resultado sigue en este teléfono.',
          );
        } catch (_) {
          response = sending.withSync(
            state: SavedSessionState.pending,
            retryAfter: sending.retryAfter,
            error: 'No se pudo sincronizar. Reintentaremos más tarde.',
          );
        }
        if (!_ownsAccount) return;
        _remember([await store.save(response)]);
      }
      if (!_historyRestored && _ownsAccount) {
        await _restoreHistory();
      }
    } finally {
      _syncing = false;
      if (_sending) {
        _sending = false;
        _emit();
      }
    }
  }

  Future<void> _restoreHistory() async {
    final List<SavedTrainingSession> history;
    try {
      history = await remote.fetchHistory(store.ownerId);
    } catch (_) {
      // Keep opening offline and retry the download on the next sync.
      return;
    }
    final local = {
      for (final record in _records) record.result.sessionId: record,
    };
    final restored = <SavedTrainingSession>[];
    try {
      for (final record in history) {
        if (!_ownsAccount) return;
        if (record.ownerId != store.ownerId ||
            record.state != SavedSessionState.confirmed) {
          continue;
        }
        final existing = local[record.result.sessionId];
        if (existing?.state == SavedSessionState.confirmed ||
            existing?.state == SavedSessionState.rejected) {
          continue;
        }
        if (existing?.state == SavedSessionState.pending &&
            jsonEncode(existing!.result.toJson()) !=
                jsonEncode(record.result.toJson())) {
          continue;
        }
        restored.add(await store.save(record));
      }
      _historyRestored = _ownsAccount;
    } finally {
      if (_ownsAccount) _remember(restored);
    }
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    unawaited(_changes.close());
  }
}
