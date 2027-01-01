import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;
import 'package:rivalfit/features/league/data/datasources/league_file_store.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/domain/repositories/league_repository.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_controller.dart';

class _LeagueRepository extends Mock implements LeagueRepository {}

final _league = League(
  id: 'liga',
  name: 'Los Rivales',
  code: 'ABC123',
  ownerId: 'a',
  maxMembers: 10,
  photoUrl: 'https://x.test/liga.png',
  socialBet: 'Tacos',
  createdAt: DateTime.utc(2026),
);
final _friend = LeagueMember(
  userId: 'b',
  displayName: 'Dani',
  alias: 'dani',
  photoUrl: 'https://x.test/dani.png',
  weeklyPoints: 42,
  position: 1,
  legReps: 30,
  chestArmReps: 12,
  coreTotal: 70,
  figure: BodyFigure.female,
  lastSession: (
    exercise: 'sentadillas',
    reps: 30,
    endedAt: DateTime.utc(2026, 12, 29),
  ),
  dailyAward: (reps: 30, points: 75, day: DateTime(2026, 12, 29), closed: true),
  joinedAt: DateTime.utc(2026, 12),
);

void main() {
  late Directory root;
  late _LeagueRepository leagues;
  late LeagueFileStore store;
  late String owner;

  void online() {
    when(leagues.getMyLeagues)
        .thenAnswer((_) async => (leagues: [_league], error: null));
    when(() => leagues.getRanking(any()))
        .thenAnswer((_) async => (items: [_friend], error: null));
  }

  void offline() {
    when(leagues.getMyLeagues).thenAnswer(
      (_) async => (leagues: <League>[], error: const NetworkFailure()),
    );
    when(() => leagues.getRanking(any())).thenAnswer(
      (_) async => (items: <LeagueMember>[], error: const NetworkFailure()),
    );
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('rivalfit_league');
    leagues = _LeagueRepository();
    store = LeagueFileStore(root: () async => root);
    owner = 'a';
    online();
  });
  tearDown(() async {
    // Reads and writes run in order: this waits for the ones left.
    await store.load(owner);
    await root.delete(recursive: true);
  });

  /// A new controller has nothing in memory, like the app after a restart.
  LeagueController open() {
    final controller = LeagueController(
      leagues,
      store: store,
      owner: () => owner,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  test('the league and friends open offline with a notice', () async {
    await open().load();
    offline();
    final reopened = open();
    await reopened.load();
    final state = reopened.state;
    expect(state.status, LeagueStatus.loaded);
    expect(state.league?.name, 'Los Rivales');
    expect(state.league?.photoUrl, _league.photoUrl);
    expect(state.league?.socialBet, 'Tacos');
    final friend = state.ranking.single;
    expect(friend.name, 'dani');
    expect(friend.photoUrl, _friend.photoUrl);
    expect(friend.weeklyPoints, 42);
    expect(friend.position, 1);
    expect(friend.legReps, 30);
    expect(friend.chestArmReps, 12);
    expect(friend.coreTotal, 70);
    expect(friend.figure, BodyFigure.female);
    expect(friend.lastSession, _friend.lastSession);
    expect(friend.dailyAward, _friend.dailyAward);
    expect(state.refreshError, contains('de hoy a las'));
    expect(state.refreshError, contains('pueden no estar al día'));

    online();
    await reopened.load();
    expect(reopened.state.refreshError, isNull);
  });

  test('the saved league shows while the server has not answered', () async {
    await open().load();
    final answer = Completer<({List<League> leagues, Failure? error})>();
    when(leagues.getMyLeagues).thenAnswer((_) => answer.future);
    final reopened = open();
    final loading = reopened.load();
    await store.load(owner);
    await pumpEventQueue();
    expect(reopened.state.league?.id, 'liga');
    expect(reopened.state.refreshError, isNull);
    // Removed from the league meanwhile: the saved copy goes too.
    answer.complete((leagues: <League>[], error: null));
    await loading;
    expect(reopened.state.league, isNull);
    expect(await store.load(owner), isNull);
  });

  test('another account never sees the saved league', () async {
    final controller = open();
    await controller.load();
    offline();
    owner = 'b';
    controller.resetForAccount(keepInvitation: false);
    await controller.load();
    expect(controller.state.league, isNull);
    expect(controller.state.status, LeagueStatus.error);
    owner = 'a';
    controller.resetForAccount(keepInvitation: false);
    await controller.load();
    expect(controller.state.league?.id, 'liga');
  });

  test('a league that was left does not come back offline', () async {
    when(() => leagues.leave('liga')).thenAnswer((_) async => null);
    final controller = open();
    await controller.load();
    offline();
    expect(await controller.leave('liga'), isNull);
    expect(controller.state.league, isNull);
    final reopened = open();
    await reopened.load();
    expect(reopened.state.league, isNull);
  });

  test('leaving offline fails and the league can be opened again', () async {
    when(() => leagues.leave('liga'))
        .thenAnswer((_) async => const NetworkFailure());
    final controller = open();
    await controller.load();
    offline();
    expect(await controller.leave('liga'), isNotNull);
    await controller.load();
    expect(controller.state.status, LeagueStatus.loaded);
    expect(controller.state.league?.id, 'liga');
  });

  test('a damaged copy counts as none', () async {
    await open().load();
    await store.load(owner);
    await File('${root.path}/league_v1/a.json').writeAsString('{"version": 1');
    offline();
    final reopened = open();
    await reopened.load();
    expect(reopened.state.status, LeagueStatus.error);
  });
}
