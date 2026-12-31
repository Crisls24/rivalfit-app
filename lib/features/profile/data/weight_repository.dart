import 'dart:async';

import '../domain/weight_entry.dart';
import 'weight_file_store.dart';

abstract interface class WeightRemote {
  /// The whole history. It must throw, never answer empty, when it could not
  /// be read for [ownerId].
  Future<List<WeightEntry>> fetch(String ownerId);
  Future<void> save(String ownerId, WeightEntry entry);
}

/// Weight history that is always read from the phone. Recording a weight only
/// needs the phone; it is uploaded for the day it was recorded, and until then
/// it wins over what the server has for that same day.
class WeightRepository {
  final WeightFileStore store;
  final WeightRemote remote;
  final String? Function() currentOwner;
  final DateTime Function() now;
  final _changes = StreamController<void>.broadcast();
  SavedWeights _saved = const SavedWeights();
  Future<void>? _loading;
  Future<void>? _syncing;
  Future<void> _writes = Future.value();
  bool _refreshed = false;
  bool _closed = false;
  Object? _failure;
  Timer? _timer;

  WeightRepository({
    required this.store,
    required this.remote,
    required this.currentOwner,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now {
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_refreshed && _saved.pending.isEmpty) return;
      unawaited(sync().catchError((Object _) {}));
    });
  }

  List<WeightEntry> get entries => _saved.entries;
  bool get downloaded => _saved.downloaded != null;

  /// Why the last sync failed, or null.
  Object? get failure => _failure;
  Stream<void> get changes => _changes.stream;
  bool get _ownsAccount => !_closed && currentOwner() == store.ownerId;

  Future<void> load() => _loading ??= () async {
    try {
      _saved = await store.load();
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }();

  /// Changes are applied one at a time, and shown only once they are on disk.
  Future<void> _update(SavedWeights Function(SavedWeights) change) {
    final operation = _writes.then((_) async {
      if (!_ownsAccount) throw StateError('La cuenta activa cambió');
      final next = change(_saved);
      await store.save(next);
      _saved = next;
      _emit();
    });
    _writes = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  void _emit() {
    if (!_closed) _changes.add(null);
  }

  Future<WeightEntry> save(double kg) async {
    if (!_ownsAccount) throw StateError('La cuenta activa cambió');
    await load();
    final today = now();
    final entry = (
      day: DateTime(today.year, today.month, today.day),
      kg: (kg * 100).round() / 100,
    );
    await _update(
      (saved) => SavedWeights(
        downloaded: saved.downloaded,
        pending: {...saved.pending, entry.day: entry.kg},
      ),
    );
    unawaited(_syncAfterCurrent());
    return entry;
  }

  /// A sync already running may have passed the upload step.
  Future<void> _syncAfterCurrent() async {
    try {
      await _syncing;
      await sync();
    } catch (_) {
      // The timer tries again.
    }
  }

  /// Uploads what is pending and downloads the history. Network failures end
  /// up in [failure].
  Future<void> sync() =>
      _syncing ??= _sync().whenComplete(() => _syncing = null);

  Future<void> _sync() async {
    if (!_ownsAccount) return;
    await load();
    Object? failure;
    for (final MapEntry(key: day, value: kg)
        in _saved.pending.entries.toList()) {
      if (!_ownsAccount) return;
      try {
        await remote.save(store.ownerId, (day: day, kg: kg));
      } catch (error) {
        // One weight that cannot be sent must not hold back the others.
        failure = error;
        continue;
      }
      if (!_ownsAccount) return;
      await _update(
        (saved) => SavedWeights(
          downloaded: saved.downloaded == null
              ? null
              : {...?saved.downloaded, day: kg},
          // It may have been corrected while this one was being sent.
          pending: {
            for (final entry in saved.pending.entries)
              if (entry.key != day || entry.value != kg) entry.key: entry.value,
          },
        ),
      );
    }
    try {
      final history = await remote.fetch(store.ownerId);
      if (!_ownsAccount) return;
      // Weights are only uploaded above, so any recorded meanwhile is pending.
      await _update(
        (saved) => SavedWeights(
          downloaded: {for (final entry in history) entry.day: entry.kg},
          pending: saved.pending,
        ),
      );
      _refreshed = true;
    } catch (error) {
      failure = error;
    }
    if (!_ownsAccount) return;
    _failure = failure;
    _emit();
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    unawaited(_changes.close());
  }
}
