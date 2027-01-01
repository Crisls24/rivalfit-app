import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/pages/home_page.dart';
import 'package:rivalfit/features/league/data/global_ranking_repository.dart';
import 'package:rivalfit/features/league/data/repositories/demo_league_repository.dart';
import 'package:rivalfit/features/league/domain/models/global_ranking.dart';
import 'package:rivalfit/features/league/presentation/controllers/global_ranking_provider.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/league/presentation/widgets/global_ranking_view.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_card.dart';

class _AuthRepository extends Mock implements AuthRepository {}

class _Rankings extends Mock implements GlobalRankingRepository {
  @override
  Future<GlobalRanking> load() async => throw Exception('offline');
}

void main() {
  testWidgets('the weekly league keeps the bottom bar and Back returns home', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final messenger = tester.binding.defaultBinaryMessenger;
    const steps = MethodChannel('rivalfit/daily_steps');
    messenger.setMockMethodCallHandler(
      steps,
      (_) async => {'status': 'unsupported'},
    );
    addTearDown(() => messenger.setMockMethodCallHandler(steps, null));
    var exits = 0;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exits++;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final auth = _AuthRepository();
    when(() => auth.currentUserSnapshot).thenReturn(
      User(
        id: 'me',
        displayName: 'Cris',
        email: 'cris@example.com',
        authProvider: AuthProviderType.email,
        createdAt: DateTime.utc(2026),
      ),
    );
    when(() => auth.onAuthStateChange)
        .thenAnswer((_) => const Stream<User?>.empty());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith((_) => AuthController(auth)),
          leagueFileStoreProvider.overrideWithValue(null),
          leagueRepositoryProvider.overrideWithValue(
            DemoLeagueRepository(() => 'me', asMember: false),
          ),
          savedTrainingSessionsProvider.overrideWith((_) => Stream.value([])),
          globalRankingRepositoryProvider.overrideWithValue(_Rankings()),
        ],
        child: const MaterialApp(home: HomePage()),
      ),
    );
    await tester.pumpAndSettle();
    int tab() =>
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

    Future<void> openWeeklyLeague() async {
      await tester.ensureVisible(find.text('Liga semanal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Liga semanal'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);
      expect(find.byType(JoinedLeagueView), findsOneWidget);
      expect(tab(), 1);
    }

    await openWeeklyLeague();
    // It must not open on Global because that was the last one seen.
    await tester.tap(find.text('Global'));
    await tester.pumpAndSettle();
    expect(find.byType(GlobalRankingView), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tab(), 0);
    expect(exits, 0);
    await openWeeklyLeague();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(exits, 1, reason: 'Back on the first tab still leaves the app');
  });
}
