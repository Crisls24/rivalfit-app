import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/profile/data/weight_file_store.dart';
import 'package:rivalfit/features/profile/data/weight_repository.dart';
import 'package:rivalfit/features/profile/presentation/weight_history.dart';

class _Remote implements WeightRemote {
  final days = <DateTime, double>{};
  final sent = <WeightEntry>[];
  bool offline = false;
  Completer<void>? holdSave;
  Completer<void>? holdFetch;

  @override
  Future<List<WeightEntry>> fetch(String ownerId) async {
    if (offline) throw const SocketException('offline');
    final answer = [
      for (final MapEntry(:key, :value) in days.entries) (day: key, kg: value),
    ];
    await holdFetch?.future;
    return answer;
  }

  @override
  Future<void> save(String ownerId, WeightEntry entry) async {
    await holdSave?.future;
    if (offline) throw const SocketException('offline');
    sent.add(entry);
    days[entry.day] = entry.kg;
  }
}

void main() {
  late Directory root;
  late _Remote remote;
  late String owner;
  late DateTime now;
  final opened = <WeightRepository>[];
  final monday = DateTime(2026, 12, 28);
  final tuesday = DateTime(2026, 12, 29);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('rivalfit_weights');
    remote = _Remote()..days[monday] = 70;
    owner = 'athlete';
    now = DateTime(2026, 12, 29, 20);
  });
  tearDown(() async {
    for (final repository in opened) {
      repository.dispose();
      // Reads and writes run in order: this waits for the ones left.
      await repository.store.load();
    }
    opened.clear();
    await root.delete(recursive: true);
  });

  WeightRepository open([String id = 'athlete']) {
    final repository = WeightRepository(
      store: WeightFileStore(root: root, ownerId: id),
      remote: remote,
      currentOwner: () => owner,
      now: () => now,
    );
    opened.add(repository);
    return repository;
  }

  /// Gives background work time to finish, on the slowest disk too.
  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      for (final repository in opened) {
        await repository.store.load();
      }
    }
  }

  test('the history opens without internet after one download', () async {
    await open().sync();
    remote.offline = true;
    final reopened = open();
    await reopened.load();
    expect(reopened.entries, [(day: monday, kg: 70.0)]);
    await reopened.sync();
    expect(reopened.entries, [(day: monday, kg: 70.0)]);
    expect(reopened.failure, isNotNull);
  });

  test('an offline weight survives a restart and keeps its day', () async {
    await open().sync();
    remote.offline = true;
    await open().save(71.256);
    await settle();
    now = DateTime(2026, 12, 31, 9);
    remote.offline = false;
    final reopened = open();
    await reopened.load();
    expect(reopened.entries.first, (day: tuesday, kg: 71.26));
    await reopened.sync();
    await reopened.sync();
    expect(remote.sent, [(day: tuesday, kg: 71.26)]);
    expect(reopened.entries, hasLength(2));
  });

  test('a correction made while uploading is sent too', () async {
    final repository = open();
    remote.holdSave = Completer();
    await repository.save(71);
    await settle();
    await repository.save(72);
    remote.holdSave!.complete();
    await settle();
    expect(remote.sent.map((entry) => entry.kg), [71, 72]);
    expect(repository.entries.first.kg, 72);
  });

  test('a download already in flight does not hide a new weight', () async {
    final repository = open();
    remote.holdFetch = Completer();
    final running = repository.sync();
    await settle();
    await repository.save(73);
    remote.holdFetch!.complete();
    await running;
    expect(repository.entries.first, (day: tuesday, kg: 73.0));
    await settle();
    expect(remote.sent.single.kg, 73);
  });

  test('another account neither sees nor uploads the weights', () async {
    final first = open();
    await first.sync();
    remote.offline = true;
    await first.save(71);
    await settle();
    owner = 'rival';
    final second = open('rival');
    await second.load();
    expect(second.entries, isEmpty);
    remote.offline = false;
    await first.sync();
    expect(remote.sent, isEmpty);
    await expectLater(first.save(80), throwsStateError);
    owner = 'athlete';
    await open().sync();
    expect(remote.sent.single, (day: tuesday, kg: 71.0));
  });

  test('a damaged file is replaced by the next download', () async {
    final repository = open();
    await repository.sync();
    final file = Directory('${root.path}/weight_history_v1')
        .listSync()
        .whereType<File>()
        .single;
    await file.writeAsString('{"version": 1, "owner');
    final reopened = open();
    await reopened.sync();
    expect(reopened.entries, [(day: monday, kg: 70.0)]);
    await reopened.store.clear();
    expect((await reopened.store.load()).downloaded, isNull);
  });

  ProviderContainer scope(WeightRepository repository) {
    final container = ProviderContainer(
      overrides: [
        weightRepositoryProvider.overrideWith((_) async => repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(weightHistoryProvider, (_, _) {});
    return container;
  }

  test('Perfil shows the saved history without an error offline', () async {
    await open().sync();
    remote.offline = true;
    final container = scope(open());
    await settle();
    final state = container.read(weightHistoryProvider);
    expect(state.value, [(day: monday, kg: 70.0)]);
    expect(state.hasError, isFalse);
  });

  test('Perfil recovers when the first download works later', () async {
    remote.offline = true;
    final repository = open();
    final container = scope(repository);
    await settle();
    expect(container.read(weightHistoryProvider).hasError, isTrue);
    remote.offline = false;
    await repository.sync();
    await settle();
    final state = container.read(weightHistoryProvider);
    expect(state.hasError, isFalse);
    expect(state.value, [(day: monday, kg: 70.0)]);
  });
}
