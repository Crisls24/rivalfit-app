import 'dart:convert';
import 'dart:io';

import '../domain/weight_entry.dart';

/// What the phone keeps of one account's weight history.
class SavedWeights {
  /// Last history received from the server; null until the first download.
  final Map<DateTime, double>? downloaded;

  /// Weights recorded here that the server has not confirmed yet.
  final Map<DateTime, double> pending;

  const SavedWeights({this.downloaded, this.pending = const {}});

  /// Newest first. A pending weight replaces the server's for that day.
  List<WeightEntry> get entries => [
    for (final MapEntry(:key, :value) in {...?downloaded, ...pending}.entries)
      (day: key, kg: value),
  ]..sort((a, b) => b.day.compareTo(a.day));
}

/// One file per account, replaced only once the new one is fully written.
class WeightFileStore {
  final Directory root;
  final String ownerId;
  Future<void> _tail = Future.value();

  WeightFileStore({required this.root, required this.ownerId}) {
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(ownerId)) {
      throw ArgumentError('Invalid owner');
    }
  }

  File get _file => File('${root.path}/weight_history_v1/$ownerId.json');

  Future<T> _serialize<T>(Future<T> Function() action) {
    final operation = _tail.then((_) => action());
    _tail = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }

  /// An unreadable file counts as empty: the server still has the history.
  Future<SavedWeights> load() => _serialize(() async {
    if (!await _file.exists()) return const SavedWeights();
    try {
      final json = jsonDecode(await _file.readAsString());
      if (json is! Map || json['version'] != 1 || json['owner_id'] != ownerId) {
        return const SavedWeights();
      }
      final downloaded = json['downloaded'] as Map?;
      return SavedWeights(
        downloaded: downloaded == null ? null : _decode(downloaded),
        pending: _decode(json['pending'] as Map),
      );
    } on FormatException {
      return const SavedWeights();
    } on TypeError {
      return const SavedWeights();
    }
  });

  Future<void> save(SavedWeights weights) => _serialize(() async {
    await _file.parent.create(recursive: true);
    final downloaded = weights.downloaded;
    final temporary = File('${_file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'version': 1,
        'owner_id': ownerId,
        'downloaded': downloaded == null ? null : _encode(downloaded),
        'pending': _encode(weights.pending),
      }),
      flush: true,
    );
    await temporary.rename(_file.path);
  });

  Future<void> clear() => _serialize(() async {
    for (final file in [_file, File('${_file.path}.tmp')]) {
      if (await file.exists()) await file.delete();
    }
  });
}

Map<String, double> _encode(Map<DateTime, double> days) => {
  for (final MapEntry(:key, :value) in days.entries)
    key.toIso8601String().split('T').first: value,
};

Map<DateTime, double> _decode(Map<dynamic, dynamic> days) => {
  for (final MapEntry(:key, :value) in days.entries)
    DateTime.parse(key as String): (value as num).toDouble(),
};
