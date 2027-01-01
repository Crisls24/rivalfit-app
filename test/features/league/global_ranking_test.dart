import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/domain/models/exercise.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/widgets/muscle_map_card.dart';
import 'package:rivalfit/features/league/data/global_ranking_repository.dart';
import 'package:rivalfit/features/league/data/repositories/demo_league_repository.dart';
import 'package:rivalfit/features/league/domain/models/global_ranking.dart';
import 'package:rivalfit/features/league/presentation/controllers/global_ranking_provider.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/league/presentation/pages/league_view.dart';
import 'package:rivalfit/features/profile/presentation/profile_alias.dart';

class _AuthRepository extends Mock implements AuthRepository {}

class _Rankings implements GlobalRankingRepository {
  _Rankings(this.answer);
  GlobalRanking answer;
  Object? error;
  final saved = <(bool, bool)>[];
  GlobalProfile? body;
  Object? profileError;
  final opened = <String>[];
  var loads = 0;

  @override
  Future<GlobalRanking> load() async {
    loads++;
    if (error case final error?) throw error;
    return answer;
  }

  @override
  Future<GlobalProfile?> profile(String alias) async {
    opened.add(alias);
    if (profileError case final error?) throw error;
    return body;
  }

  @override
  Future<void> setVisible(bool visible, {required bool showsBody}) async {
    if (error case final error?) throw error;
    saved.add((visible, showsBody));
  }
}

GlobalRival _rival(int place, String alias, int points, {bool me = false}) =>
    GlobalRival(
      place: place,
      alias: alias,
      points: points,
      rankFrom: 500,
      isMe: me,
    );

final _top = [
  _rival(1, 'kaiser', 1840),
  _rival(2, 'valkiria', 1615),
  _rival(3, 'brute', 1490),
  _rival(4, 'onix', 1385),
];

GlobalRanking _ranking({
  bool? visible = true,
  bool? showsBody = true,
  String? alias = 'cris',
  List<GlobalRival>? top,
  GlobalRival? me,
  ({String alias, int points})? above,
}) => GlobalRanking(
  visible: visible,
  showsBody: showsBody,
  alias: alias,
  top: top ?? _top,
  me: me,
  above: above,
);

void main() {
  late List<String?> savedAliases;
  setUp(() => savedAliases = []);

  Future<_Rankings> open(
    WidgetTester tester,
    GlobalRanking ranking, {
    Object? error,
    Size size = const Size(390, 780),
    double textScale = 1,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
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
    when(
      () => auth.updateProfile(
        displayName: any(named: 'displayName'),
        alias: any(named: 'alias'),
      ),
    ).thenAnswer((call) async {
      savedAliases.add(call.namedArguments[#alias] as String?);
      return (user: auth.currentUserSnapshot, error: null);
    });
    final rankings = _Rankings(ranking)..error = error;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith((_) => AuthController(auth)),
          leagueFileStoreProvider.overrideWithValue(null),
          leagueRepositoryProvider.overrideWithValue(
            DemoLeagueRepository(() => 'me', asMember: false),
          ),
          savedTrainingSessionsProvider.overrideWith((_) => Stream.value([])),
          globalRankingRepositoryProvider.overrideWithValue(rankings),
          aliasAvailabilityProvider.overrideWith(
            (_, key) async => switch (key.alias) {
              'ocupado' => AliasAvailability.taken,
              'sin_red' => AliasAvailability.error,
              _ => AliasAvailability.available,
            },
          ),
        ],
        child: MaterialApp(
          // Like the app theme, which stretches every filled button.
          theme: ThemeData(
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
              ),
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const Scaffold(body: LeagueView()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(rankings.loads, 0, reason: 'Mis ligas must not ask for the ranking');
    expect(find.text('Escuadra Rival'), findsOneWidget);
    await tester.tap(find.text('Global'));
    await tester.pumpAndSettle();
    return rankings;
  }

  testWidgets('shows the podium, the list and what the user is missing', (
    tester,
  ) async {
    await open(
      tester,
      _ranking(
        me: _rival(47, 'cris', 312, me: true),
        above: (alias: 'nox', points: 325),
      ),
    );
    expect(find.text('Top de la semana'), findsOneWidget);
    expect(find.text('Podio semanal'), findsNothing);
    expect(find.text('1,840 pts', findRichText: true), findsOneWidget);
    expect(find.text('onix'), findsOneWidget);
    expect(find.text('47'), findsOneWidget);
    expect(
      find.text('Te faltan 14 pts para pasar a nox', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.text('Mis ligas'));
    await tester.pumpAndSettle();
    expect(find.text('Podio semanal'), findsOneWidget);
  });

  testWidgets('asks before appearing and saves the answer', (tester) async {
    final rankings = await open(tester, _ranking(visible: null));
    expect(find.text('¿Quieres aparecer en el ranking?'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'cris'), findsOneWidget);
    expect(find.textContaining('todas las reps'), findsOneWidget);
    expect(rankings.saved, isEmpty);

    rankings.answer = _ranking();
    await tester.tap(find.text('Sí, quiero aparecer'));
    await tester.pumpAndSettle();
    expect(rankings.saved, [(true, true)]);
    // The first one, the alias check and the refreshed ranking.
    expect(rankings.loads, 3);
    expect(savedAliases, isEmpty);
    expect(find.text('¿Quieres aparecer en el ranking?'), findsNothing);
    expect(find.textContaining('primera serie'), findsOneWidget);

    // The answer can be taken back.
    await tester.tap(find.byTooltip('Elegir si apareces'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dejar de aparecer'));
    await tester.pumpAndSettle();
    expect(rankings.saved, [(true, true), (false, false)]);
  });

  testWidgets('a no is kept and is not asked again', (tester) async {
    await open(tester, _ranking(visible: false));
    expect(find.text('¿Quieres aparecer en el ranking?'), findsNothing);
    expect(find.text('No apareces en el ranking.'), findsOneWidget);
    await tester.tap(find.text('Aparecer'));
    await tester.pumpAndSettle();
    expect(find.text('Sí, quiero aparecer'), findsOneWidget);
  });

  testWidgets('the alias others will see can be changed first', (tester) async {
    final rankings = await open(tester, _ranking(visible: null));
    final field = find.byType(TextField);
    Future<void> tryAlias(String alias) async {
      await tester.enterText(field, alias);
      await tester.tap(find.text('Sí, quiero aparecer'));
      await tester.pumpAndSettle();
    }

    await tryAlias('no vale');
    expect(find.textContaining('Usa de 3 a 30 letras'), findsOneWidget);
    await tryAlias('ocupado');
    expect(find.text('Ese alias ya está ocupado.'), findsOneWidget);
    await tryAlias('sin_red');
    expect(find.textContaining('guardar tu alias'), findsOneWidget);
    expect(savedAliases, isEmpty);

    // The server kept the old alias: nobody appears under it.
    await tryAlias('nuevo');
    expect(savedAliases, ['nuevo']);
    expect(find.textContaining('Tu alias no se guardó'), findsOneWidget);
    expect(rankings.saved, isEmpty);

    rankings.answer = _ranking(alias: 'nuevo');
    await tryAlias('@Nuevo');
    expect(rankings.saved, [(true, true)]);
    expect(field, findsNothing);
  });

  testWidgets('without an alias it asks for one', (tester) async {
    final rankings = await open(tester, _ranking(visible: null, alias: null));
    await tester.tap(find.text('Sí, quiero aparecer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Usa de 3 a 30 letras'), findsOneWidget);
    expect(rankings.saved, isEmpty);
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(rankings.saved, [(false, false)]);
  });

  testWidgets('an earlier yes does not include the body', (tester) async {
    final rankings = await open(tester, _ranking(showsBody: null));
    expect(find.text('¿Mostrar también tu cuerpo?'), findsOneWidget);
    rankings.answer = _ranking(showsBody: false);
    await tester.tap(find.text('Solo el ranking'));
    await tester.pumpAndSettle();
    expect(rankings.saved, [(true, false)]);

    // Not asked again, but it can be changed.
    expect(find.text('¿Mostrar también tu cuerpo?'), findsNothing);
    await tester.tap(find.byTooltip('Elegir si apareces'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, mostrarlo'));
    await tester.pumpAndSettle();
    expect(rankings.saved.last, (true, true));
  });

  testWidgets('a person opens their profile with the body', (tester) async {
    final rankings = await open(tester, _ranking());
    rankings.body = const GlobalProfile(
      figure: BodyFigure.female,
      squats: 1234,
      pushUps: 200,
      crunches: 30,
      plankSeconds: 3725,
    );
    await tester.tap(find.text('kaiser'));
    await tester.pumpAndSettle();
    expect(rankings.opened, ['kaiser']);
    expect(find.text('@kaiser'), findsOneWidget);
    expect(find.text('1.º lugar · 1,840 puntos esta semana'), findsOneWidget);
    MuscleBodyMap map() => tester.widget(find.byType(MuscleBodyMap));
    expect((map().figure, map().legReps), (BodyFigure.female, 1234));
    expect((map().chestArmReps, map().coreReps), (200, 3755));
    expect(find.text('1,464'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Diamante'), 100);
    for (final done in [
      '200 lagartijas',
      '30 abdominales',
      '1 h 2 min de plancha',
      '1,234 sentadillas',
    ]) {
      expect(find.text(done, findRichText: true), findsOneWidget);
    }
    expect(find.text('Oro'), findsOneWidget);
    expect(find.text('Obsidiana'), findsOneWidget);
    await tester.ensureVisible(find.text('Piernas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Piernas'));
    await tester.pumpAndSettle();
    expect(map().selected, MuscleGroup.legs);

    // Someone from the list who does not show it.
    await tester.pageBack();
    await tester.pumpAndSettle();
    rankings.body = null;
    await tester.tap(find.text('onix'));
    await tester.pumpAndSettle();
    expect(find.text('Esta persona no muestra su cuerpo.'), findsOneWidget);
    expect(find.byType(MuscleBodyMap), findsNothing);
  });

  testWidgets('a profile that fails can be retried', (tester) async {
    final rankings = await open(
      tester,
      _ranking(),
      size: const Size(320, 640),
      textScale: 1.6,
    );
    rankings.profileError = const GlobalRankingException('Sin señal');
    await tester.ensureVisible(find.text('kaiser'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kaiser'));
    await tester.pumpAndSettle();
    expect(find.text('Sin señal'), findsOneWidget);
    rankings
      ..profileError = null
      ..body = const GlobalProfile(
        squats: 123456,
        crunches: 98765,
        plankSeconds: 45,
      );
    await tester.ensureVisible(find.text('Reintentar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.byType(MuscleBodyMap), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed save keeps the question open', (tester) async {
    final rankings = await open(tester, _ranking(visible: null));
    rankings.error = const GlobalRankingException('x');
    await tester.tap(find.text('Sí, quiero aparecer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No pudimos guardar'), findsOneWidget);
    expect(find.text('Sí, quiero aparecer'), findsOneWidget);
  });

  testWidgets('first place, ties and an empty week', (tester) async {
    final me = _rival(1, 'cris', 9, me: true);
    final rankings = await open(tester, _ranking(top: [me], me: me));
    expect(find.textContaining('Vas en primer lugar'), findsOneWidget);
    expect(find.text('Lugar libre'), findsNWidgets(2));
    expect(find.text('Invitar'), findsOneWidget);

    Future<void> show(GlobalRanking ranking) async {
      rankings.answer = ranking;
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
    }

    await show(_ranking(top: [_rival(1, 'ana', 9), me], me: me));
    expect(find.textContaining('Empatas el primer lugar'), findsOneWidget);
    await show(_ranking(top: []));
    expect(find.text('¿Quién suma primero?'), findsOneWidget);
    expect(find.text('Lugar libre'), findsNWidgets(3));
  });

  testWidgets('an error can be retried', (tester) async {
    final rankings = await open(
      tester,
      _ranking(),
      error: const GlobalRankingException('Sin señal'),
    );
    expect(find.text('Sin señal'), findsOneWidget);
    rankings.error = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Top de la semana'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    await open(
      tester,
      _ranking(
        top: [
          for (var i = 1; i <= 100; i++)
            _rival(i, 'un_alias_de_treinta_caracteres', 12345 - i),
        ],
        me: _rival(1234, 'cris', 1, me: true),
        above: (alias: 'un_alias_de_treinta_caracteres', points: 12),
      ),
      size: const Size(320, 640),
      textScale: 1.6,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Invitar'), findsNothing);
  });
}
