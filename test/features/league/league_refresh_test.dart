import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/domain/repositories/league_repository.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_controller.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/league/presentation/pages/league_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AuthRepository extends Mock implements AuthRepository {}

class _LeagueRepository extends Mock implements LeagueRepository {}

typedef _MyLeagues = ({List<League> leagues, Failure? error});
typedef _Joined = ({League? league, Failure? error});

User _user(String id, {String name = 'Rival'}) => User(
  id: id,
  displayName: name,
  email: '$id@example.com',
  authProvider: AuthProviderType.email,
  createdAt: DateTime.utc(2026),
);

League _league(String id, {String? challenge}) => League(
  id: id,
  name: 'Liga $id',
  code: 'ABC123',
  ownerId: 'a',
  maxMembers: 10,
  memberCount: 1,
  createdAt: DateTime.utc(2026),
  socialBet: challenge,
);

void main() {
  late _LeagueRepository leagues;
  late StreamController<User?> sessions;
  late AuthController auth;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    leagues = _LeagueRepository();
    sessions = StreamController<User?>.broadcast(sync: true);
    when(() => leagues.getRanking(any()))
        .thenAnswer((_) async => (items: <LeagueMember>[], error: null));
  });
  tearDown(() => sessions.close());

  List<Override> overrides(User? signedIn) {
    final repository = _AuthRepository();
    when(() => repository.currentUserSnapshot).thenReturn(signedIn);
    when(() => repository.onAuthStateChange).thenAnswer((_) => sessions.stream);
    when(repository.signOut).thenAnswer((_) async => null);
    return [
      authControllerProvider.overrideWith(
        (_) => auth = AuthController(repository),
      ),
      leagueFileStoreProvider.overrideWithValue(null),
      leagueRepositoryProvider.overrideWithValue(leagues),
      savedTrainingSessionsProvider.overrideWith((_) => Stream.value([])),
    ];
  }

  ProviderContainer container(User? signedIn) {
    final result = ProviderContainer(overrides: overrides(signedIn));
    addTearDown(result.dispose);
    result.listen(leagueControllerProvider, (_, _) {});
    return result;
  }

  test('a late answer for the previous account is dropped', () async {
    final late = Completer<_MyLeagues>();
    when(leagues.getMyLeagues).thenAnswer((_) => late.future);
    final scope = container(_user('a'));
    final controller = scope.read(leagueControllerProvider.notifier);
    final loading = controller.load();

    sessions.add(_user('b'));
    when(leagues.getMyLeagues)
        .thenAnswer((_) async => (leagues: [_league('b')], error: null));
    await controller.load();
    late.complete((leagues: [_league('a')], error: null));
    await loading;

    expect(scope.read(leagueControllerProvider).league?.id, 'b');
  });

  test('joining for the previous account does not touch the new one', () async {
    final joined = Completer<_Joined>();
    when(() => leagues.join('ABC123')).thenAnswer((_) => joined.future);
    final scope = container(_user('a'));
    final joining = scope
        .read(leagueControllerProvider.notifier)
        .join('ABC123');
    sessions.add(_user('b'));
    joined.complete((league: _league('a'), error: null));
    expect(await joining, isNotNull);
    final state = scope.read(leagueControllerProvider);
    expect(state.league, isNull);
    expect(state.joinInProgress, isFalse);
    verifyNever(leagues.getMyLeagues);
  });

  test('only a change of account resets the league', () async {
    when(leagues.getMyLeagues)
        .thenAnswer((_) async => (leagues: [_league('a')], error: null));
    final scope = container(_user('a'));
    await scope.read(leagueControllerProvider.notifier).load();
    sessions.add(_user('a', name: 'Otro nombre'));
    expect(scope.read(leagueControllerProvider).league?.id, 'a');
    await auth.signOut();
    expect(scope.read(authControllerProvider).user, isNull);
    expect(scope.read(leagueControllerProvider).league, isNull);
  });

  test('an invitation survives signing in but not leaving', () {
    final scope = container(null);
    scope.read(leagueControllerProvider.notifier).setPendingJoinCode('ABC123');
    sessions.add(_user('a'));
    expect(scope.read(leagueControllerProvider).pendingJoinCode, 'ABC123');
    sessions.add(_user('b'));
    expect(scope.read(leagueControllerProvider).pendingJoinCode, isNull);
  });

  test('a failed refresh keeps the league and can be retried', () async {
    when(leagues.getMyLeagues)
        .thenAnswer((_) async => (leagues: [_league('a')], error: null));
    final scope = container(_user('a'));
    final controller = scope.read(leagueControllerProvider.notifier);
    await controller.load();
    when(leagues.getMyLeagues).thenAnswer(
      (_) async => (leagues: <League>[], error: const NetworkFailure()),
    );
    await controller.load();
    var state = scope.read(leagueControllerProvider);
    expect(state.status, LeagueStatus.loaded);
    expect(state.league?.id, 'a');
    expect(state.refreshError, isNotNull);

    // No longer a member: the empty state replaces the league.
    when(leagues.getMyLeagues)
        .thenAnswer((_) async => (leagues: <League>[], error: null));
    await controller.load();
    state = scope.read(leagueControllerProvider);
    expect(state.league, isNull);
    expect(state.refreshError, isNull);
  });

  test('a refresh in flight cannot undo a newer challenge', () async {
    when(leagues.getMyLeagues).thenAnswer(
      (_) async => (leagues: [_league('a', challenge: 'Viejo')], error: null),
    );
    when(() => leagues.updateChallenge('a', 'Nuevo'))
        .thenAnswer((_) async => null);
    final scope = container(_user('a'));
    final controller = scope.read(leagueControllerProvider.notifier);
    await controller.load();
    final old = Completer<_MyLeagues>();
    when(leagues.getMyLeagues).thenAnswer((_) => old.future);
    final refreshing = controller.load();
    await controller.updateChallenge('a', 'Nuevo');
    when(leagues.getMyLeagues).thenAnswer(
      (_) async => (leagues: [_league('a', challenge: 'Nuevo')], error: null),
    );
    old.complete((leagues: [_league('a', challenge: 'Viejo')], error: null));
    await refreshing;
    expect(scope.read(leagueControllerProvider).league?.socialBet, 'Nuevo');
  });

  test('leaving wins over a refresh in flight', () async {
    when(leagues.getMyLeagues)
        .thenAnswer((_) async => (leagues: [_league('a')], error: null));
    when(() => leagues.leave('a')).thenAnswer((_) async => null);
    final scope = container(_user('a'));
    final controller = scope.read(leagueControllerProvider.notifier);
    await controller.load();
    final old = Completer<_MyLeagues>();
    when(leagues.getMyLeagues).thenAnswer((_) => old.future);
    final refreshing = controller.load();
    when(leagues.getMyLeagues)
        .thenAnswer((_) async => (leagues: <League>[], error: null));
    expect(await controller.leave('a'), isNull);
    old.complete((leagues: [_league('a')], error: null));
    await refreshing;
    final state = scope.read(leagueControllerProvider);
    expect(state.league, isNull);
    expect(state.status, LeagueStatus.loaded);
  });

  test('a photo upload finished for another account is ignored', () async {
    when(leagues.getMyLeagues)
        .thenAnswer((_) async => (leagues: [_league('a')], error: null));
    final upload = Completer<Failure?>();
    final bytes = Uint8List.fromList([1]);
    when(
      () => leagues.uploadLeaguePhoto(
        leagueId: 'a',
        bytes: bytes,
        fileName: 'f.png',
      ),
    ).thenAnswer((_) => upload.future);
    final scope = container(_user('a'));
    final controller = scope.read(leagueControllerProvider.notifier);
    await controller.load();
    final saving = controller.changePhoto(
      leagueId: 'a',
      userId: 'a',
      bytes: bytes,
      fileName: 'f.png',
    );
    sessions.add(_user('b'));
    await controller.load();
    upload.complete(null);
    await saving;
    expect(scope.read(leagueControllerProvider).league?.photoBytes, isNull);
  });

  testWidgets('the tab reloads when reopened and for a new account', (
    tester,
  ) async {
    var loads = 0;
    var next = Completer<_MyLeagues>()
      ..complete((leagues: [_league('a')], error: null));
    when(leagues.getMyLeagues).thenAnswer((_) {
      loads++;
      return next.future;
    });
    Widget app(bool visible) => ProviderScope(
      overrides: overrides(_user('a')),
      child: MaterialApp(
        home: Scaffold(
          body: TickerMode(enabled: visible, child: const LeagueView()),
        ),
      ),
    );
    await tester.pumpWidget(app(true));
    await tester.pumpAndSettle();
    expect(loads, 1);
    expect(find.text('Liga a'), findsOneWidget);

    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    expect(loads, 1);
    next = Completer<_MyLeagues>();
    await tester.pumpWidget(app(true));
    await tester.pump();
    await tester.pump();
    expect(loads, 2);
    // The league stays on screen while it is refreshed.
    expect(find.text('Liga a'), findsOneWidget);
    next.complete((leagues: <League>[], error: const NetworkFailure()));
    await tester.pumpAndSettle();
    expect(find.text('Liga a'), findsOneWidget);
    expect(find.textContaining('No pudimos actualizar'), findsOneWidget);

    next = Completer<_MyLeagues>()
      ..complete((leagues: [_league('b')], error: null));
    sessions.add(_user('b'));
    await tester.pumpAndSettle();
    expect(loads, 3);
    expect(find.text('Liga a'), findsNothing);
    expect(find.text('Liga b'), findsOneWidget);
  });
}
