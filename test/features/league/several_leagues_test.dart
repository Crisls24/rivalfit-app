import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/league/data/datasources/league_file_store.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/domain/repositories/league_repository.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_controller.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/league/presentation/pages/league_join_page.dart';
import 'package:rivalfit/features/league/presentation/pages/league_view.dart';

class _AuthRepository extends Mock implements AuthRepository {}

class _LeagueRepository extends Mock implements LeagueRepository {}

League _league(String id, {int? points, int? position}) => League(
  id: id,
  name: 'Liga $id',
  code: 'ABC123',
  ownerId: 'me',
  maxMembers: 10,
  memberCount: 4,
  myPoints: points,
  myPosition: position,
  createdAt: DateTime.utc(2026),
);

LeagueMember _member(String id, int points) => LeagueMember(
  userId: id,
  displayName: id,
  weeklyPoints: points,
  joinedAt: DateTime.utc(2026),
);

void main() {
  late _LeagueRepository leagues;

  void mine(List<String> ids) => when(leagues.getMyLeagues).thenAnswer(
    (_) async => (
      leagues: [for (final id in ids) _league(id, points: 30, position: 2)],
      error: null,
    ),
  );
  void offline() {
    when(leagues.getMyLeagues).thenAnswer(
      (_) async => (leagues: <League>[], error: const NetworkFailure()),
    );
    when(() => leagues.getRanking(any())).thenAnswer(
      (_) async => (items: <LeagueMember>[], error: const NetworkFailure()),
    );
  }

  setUp(() {
    leagues = _LeagueRepository();
    mine(['a', 'b']);
    // Each ranking has a member only that league has.
    when(() => leagues.getRanking(any())).thenAnswer((call) async {
      final id = call.positionalArguments.single as String;
      return (items: [_member('me', 50), _member('de-$id', 40)], error: null);
    });
  });

  group('controller', () {
    late Directory root;
    late LeagueFileStore store;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('rivalfit_leagues');
      store = LeagueFileStore(root: () async => root);
    });
    tearDown(() async {
      await store.load('me');
      await root.delete(recursive: true);
    });
    LeagueController open() {
      final controller = LeagueController(
        leagues,
        store: store,
        owner: () => 'me',
      );
      addTearDown(controller.dispose);
      return controller;
    }

    test('the league open last returns, also offline with both', () async {
      final controller = open();
      await controller.load();
      expect(controller.state.league?.id, 'a');
      await controller.select('b');
      expect(controller.state.league?.id, 'b');
      expect(controller.state.ranking.last.userId, 'de-b');

      final online = open();
      await online.load();
      expect(online.state.league?.id, 'b');

      offline();
      final reopened = open();
      await reopened.load();
      expect(reopened.state.league?.id, 'b');
      await reopened.select('a');
      expect(reopened.state.ranking.last.userId, 'de-a');
      expect(reopened.state.rankingError, isNotNull);
    });

    test('a copy saved by the previous version still opens', () async {
      final file = File('${root.path}/league_v1/me.json');
      await file.parent.create();
      await file.writeAsString(
        '{"version":1,"owner_id":"me","saved_at":"2026-12-31T00:00:00Z",'
        '"league":{"id":"a","name":"Liga a","emoji":"x","icon_text":"podium",'
        '"photo_url":null,"social_bet":null,"code":"ABC123","owner_id":"me",'
        '"max_members":10,"member_count":1,"created_at":"2026-01-01"},'
        '"ranking":[]}',
      );
      offline();
      final controller = open();
      await controller.load();
      expect(controller.state.league?.name, 'Liga a');
      expect(controller.state.leagues, hasLength(1));
    });

    test('leaving one league opens the other', () async {
      when(() => leagues.leave('a')).thenAnswer((_) async => null);
      final controller = open();
      await controller.load();
      offline();
      expect(await controller.leave('a'), isNull);
      expect(controller.state.leagues.map((l) => l.id), ['b']);
      expect(controller.state.league?.id, 'b');
      expect(controller.state.status, LeagueStatus.loaded);
    });

    test('a slow ranking never lands in another league', () async {
      final controller = open();
      await controller.load();
      final first = controller.loadRanking();
      await controller.select('b');
      await first;
      expect(controller.state.ranking.last.userId, 'de-b');
      expect(controller.state.rankingLoading, isFalse);
    });

    test('joining and a notice open their own league', () async {
      final controller = open();
      await controller.load();
      when(() => leagues.join('ABC123'))
          .thenAnswer((_) async => (league: _league('c'), error: null));
      mine(['a', 'b', 'c']);
      expect(await controller.join('ABC123'), isNull);
      expect(controller.state.league?.id, 'c');
      await controller.open('a');
      expect(controller.state.league?.id, 'a');
    });

    test('a fourth league is refused before asking the server', () async {
      mine(['a', 'b', 'c']);
      final controller = open();
      await controller.load();
      expect(await controller.createLeague('Otra'), maxLeaguesMessage);
      verifyNever(
        () => leagues.createLeague(
          any(),
          emoji: any(named: 'emoji'),
          socialBet: any(named: 'socialBet'),
        ),
      );
    });
  });

  Widget app(Widget home) {
    final auth = _AuthRepository();
    when(() => auth.currentUserSnapshot).thenReturn(
      User(
        id: 'me',
        displayName: 'Yo',
        email: 'yo@example.com',
        authProvider: AuthProviderType.email,
        createdAt: DateTime.utc(2026),
      ),
    );
    when(() => auth.onAuthStateChange)
        .thenAnswer((_) => const Stream<User?>.empty());
    return ProviderScope(
      overrides: [
        authControllerProvider.overrideWith((_) => AuthController(auth)),
        leagueRepositoryProvider.overrideWithValue(leagues),
        leagueFileStoreProvider.overrideWithValue(null),
        savedTrainingSessionsProvider.overrideWith((_) => Stream.value([])),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(body: home),
            ),
            GoRoute(path: '/home', builder: (_, _) => const Text('Inicio')),
          ],
        ),
      ),
    );
  }

  testWidgets('the name opens the leagues and switches', (tester) async {
    await tester.pumpWidget(app(const LeagueView()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liga a'));
    await tester.pumpAndSettle();
    expect(find.text('1.º de 2 · 50 pts'), findsOneWidget);
    expect(find.text('2.º de 4 · 30 pts'), findsOneWidget);
    expect(find.text('Crear otra liga'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('league-b')));
    await tester.pumpAndSettle();
    expect(find.text('Liga b'), findsOneWidget);
    expect(find.text('Liga a'), findsNothing);
    expect(find.text('de-b'), findsOneWidget);
  });

  testWidgets('with three leagues the sheet offers no more', (tester) async {
    mine(['a', 'b', 'c']);
    await tester.pumpWidget(app(const LeagueView()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liga a'));
    await tester.pumpAndSettle();
    expect(find.text(maxLeaguesMessage), findsOneWidget);
    expect(find.text('Crear otra liga'), findsNothing);
    expect(find.text('Unirme con un código'), findsNothing);
  });

  for (final (ids, note, action) in [
    (<String>[], null, 'Unirme a la liga'),
    (['a'], 'las dos', 'Unirme a la liga'),
    (['a', 'b'], 'Liga a y Liga b', 'Unirme a la liga'),
    (['a', 'b', 'c'], 'es el máximo', 'Ver mis ligas'),
    (['a', 'x'], null, 'Ver la liga'),
  ]) {
    testWidgets('an invitation with leagues $ids', (tester) async {
      mine(ids);
      when(() => leagues.findByCode('ABC123'))
          .thenAnswer((_) async => (league: _league('x'), error: null));
      await tester.pumpWidget(app(const LeagueJoinPage(code: 'ABC123')));
      await tester.pumpAndSettle();
      expect(find.text(action), findsOneWidget);
      expect(
        find.textContaining('También sigues'),
        note == null || ids.length == 3 ? findsNothing : findsOneWidget,
      );
      if (note != null) expect(find.textContaining(note), findsOneWidget);
    });
  }
}
