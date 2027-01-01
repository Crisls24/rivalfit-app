import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/home/presentation/widgets/muscle_map_card.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_standings.dart';

LeagueMember member(
  String id,
  int points, {
  int? legs,
  int? chest,
  int? core,
  BodyFigure? figure,
  String? alias,
  DailyAward? award,
  LeagueSession? session,
}) => LeagueMember(
  userId: id,
  displayName: id,
  alias: alias,
  weeklyPoints: points,
  joinedAt: DateTime.utc(2026),
  legReps: legs,
  chestArmReps: chest,
  coreTotal: core,
  figure: figure,
  dailyAward: award,
  lastSession: session,
);

Future<void> showBoard(
  WidgetTester tester,
  List<LeagueMember> members, {
  bool perExercise = false,
  BodyFigure ownFigure = BodyFigure.male,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        savedTrainingSessionsProvider.overrideWith((_) => Stream.value([])),
        exercisePointsActiveProvider.overrideWith((_) async => perExercise),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: LeagueStandings(
                members: members,
                currentUserId: 'me',
                ownFigure: ownFigure,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    '320dp Android podium aligns identities, fits artwork and opens individual maps',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      final players = [
        member(
          'leader',
          21,
          legs: 9,
          chest: 21,
          alias: 'UnAliasLarguísimoParaElPodio',
          session: (
            exercise: 'lagartijas',
            reps: 13,
            endedAt: DateTime(2026, 12, 26),
          ),
        ),
        member('second', 16, legs: 16, chest: 0),
        member('third', 11),
        member('me', 4),
      ];
      await showBoard(tester, players);
      Finder tile(String id) => find.byKey(ValueKey('member-$id'));
      final center = tester.getCenter(tile('leader')).dx;
      expect(tester.getCenter(tile('second')).dx, lessThan(center));
      expect(tester.getCenter(tile('third')).dx, greaterThan(center));
      final left = tester.getRect(find.text('16 pts')),
          mid = tester.getRect(find.text('21 pts'));
      expect(left.top, closeTo(mid.top, .1));
      final firstMap = find.descendant(
        of: tile('leader'),
        matching: find.byType(MuscleBodyMap),
      );
      final secondMap = find.descendant(
        of: tile('second'),
        matching: find.byType(MuscleBodyMap),
      );
      expect(
        tester.getSize(firstMap).height / tester.getSize(secondMap).height,
        closeTo(1.15, .01),
      );
      expect(tester.widget<MuscleBodyMap>(firstMap).chestArmReps, 21);
      expect(tester.widget<MuscleBodyMap>(secondMap).legReps, 16);
      expect(find.text('Pecho y brazos'), findsOneWidget);
      await tester.tap(tile('leader'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('21 reps confirmadas'), findsOneWidget);
      expect(find.text('Cara a cara'), findsOneWidget);
      expect(find.text('Te faltan 17 puntos para empatar.'), findsOneWidget);
      final sumPoints = find.widgetWithText(FilledButton, 'Sumar puntos');
      final actionBounds = tester.getRect(sumPoints);
      expect(actionBounds.bottom, lessThanOrEqualTo(720 - 48 - 12));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Piernas'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('9 reps confirmadas'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Última sesión confirmada'),
        160,
      );
      expect(find.text('13 reps'), findsOneWidget);
      expect(find.text('26/12/2026'), findsOneWidget);
      expect(tester.getRect(sumPoints), actionBounds);
      await tester.tap(sumPoints);
      await tester.pumpAndSettle();
      Finder pickerText(String text) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(text),
      );
      expect(pickerText('Sentadillas'), findsOneWidget);
      expect(pickerText('Lagartijas'), findsOneWidget);
      expect(pickerText('Abdominales'), findsOneWidget);
      expect(pickerText('Plancha'), findsOneWidget);
      for (final exercise in [
        'sentadillas',
        'lagartijas',
        'abdominales',
        'plancha',
      ]) {
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.image(AssetImage('assets/icons/pose-$exercise.png')),
          ),
          findsOneWidget,
        );
      }
      await tester.ensureVisible(pickerText('Plancha'));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomRight(pickerText('Plancha')).dy,
        lessThan(720 - 48),
      );
      expect(
        tester.getTopLeft(pickerText('Lagartijas')).dy,
        lessThan(tester.getTopLeft(pickerText('Entrenamiento personal')).dy),
      );
      expect(
        tester.getTopLeft(pickerText('Abdominales')).dy,
        greaterThan(tester.getTopLeft(pickerText('Entrenamiento personal')).dy),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(tile('me'));
      await tester.tap(tile('me'));
      await tester.pumpAndSettle();
      expect(find.text('Sin mapa muscular disponible.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'small leagues show real members and equal scores share a place',
    (tester) async {
      final a = member('Ana', 0), b = member('Beto', 0);
      await showBoard(tester, [a]);
      expect(find.byType(MuscleBodyMap), findsOneWidget);
      expect(find.text('¿Quién suma primero?'), findsOneWidget);
      await showBoard(tester, [a, b]);
      expect(find.byType(MuscleBodyMap), findsNWidgets(2));
      expect(find.text('1.º'), findsNWidgets(2));
      expect(find.textContaining('LIDERATO'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('friend profiles keep ties and distinguish missing statistics', (
    tester,
  ) async {
    await showBoard(tester, [
      member('Ana', 4, legs: 6, chest: 9),
      member('me', 4, legs: 13, chest: 3),
      member('Cris', 0),
    ]);
    await tester.tap(find.byKey(const ValueKey('member-Ana')));
    await tester.pumpAndSettle();
    expect(find.text('Están empatados en puntos.'), findsOneWidget);
    expect(find.text('1.º lugar'), findsNWidgets(2));
    expect(find.text('Tú · 3 reps'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Piernas'));
    await tester.pumpAndSettle();
    expect(find.text('Tú · 13 reps'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('member-Cris')));
    await tester.pumpAndSettle();
    expect(find.text('Vas 4 puntos arriba.'), findsOneWidget);
    expect(find.text('Sin mapa muscular disponible.'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Sin sesiones confirmadas para mostrar.'), findsOneWidget);
  });
  testWidgets(
    'only a dated shared award is presented, ahead of the remaining rows',
    (tester) async {
      for (final (closed, points, label) in [
        (false, null, '12 reps'),
        (true, 24, '24 puntos'),
      ]) {
        await showBoard(tester, [
          member(
            'Ana',
            12,
            award: (
              reps: 12,
              points: points,
              day: DateTime(2026, 11, 24),
              closed: closed,
            ),
          ),
          member('Beto', 9),
          member('Cris', 8),
          member('me', 4),
        ]);
        final award = find.textContaining(
          closed ? 'GANADOR DEL DÍA · 24/11' : 'LÍDER DEL DÍA · 24/11',
        );
        expect(
          tester.getTopLeft(award).dy,
          lessThan(tester.getTopLeft(find.text('Clasificación')).dy),
        );
        expect(find.text(label), findsOneWidget);
      }
    },
  );

  test('the league day ends at midnight in Mexico City', () {
    final day = DateTime(2026, 12, 31);
    String? at(int day, int hour, int minute) => leagueDayTimeLeft(
      DateTime(2026, 12, 31),
      DateTime.utc(2027, 1, day, hour, minute),
    );
    expect(
      leagueDayTimeLeft(day, DateTime.utc(2026, 12, 31, 6)),
      'Termina en 24 h',
    );
    expect(at(1, 0, 40), 'Termina en 5 h 20 min');
    expect(at(1, 5, 45), 'Termina en 15 min');
    expect(at(1, 6, 0), isNull);
  });

  testWidgets('today\'s leader fits a small phone with large text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final today = DateTime.now().toUtc().subtract(const Duration(hours: 6));
    DailyAward award(int points) =>
        (reps: 3, points: points, day: today, closed: false);
    await showBoard(tester, [
      member('Ana', 9, alias: 'UnAliasLarguísimoSinEspacios', award: award(75)),
      member('me', 4),
    ]);
    expect(find.text('LÍDER DE HOY'), findsOneWidget);
    expect(find.text('75 puntos'), findsOneWidget);
    expect(find.textContaining('Termina en'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await showBoard(tester, [
      member('me', 9, award: award(1)),
      member('Ana', 4),
    ]);
    expect(find.text('¡Eres tú!'), findsOneWidget);
    expect(find.text('1 punto'), findsOneWidget);
  });

  testWidgets('the picker explains the value of every exercise', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await showBoard(tester, [
      member('Ana', 9),
      member('me', 4),
    ], perExercise: true);
    await tester.tap(find.byKey(const ValueKey('member-Ana')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sumar puntos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('· 2 puntos por repetición'), findsNWidgets(2));
    expect(find.textContaining('· 1 punto por repetición'), findsOneWidget);
    expect(find.textContaining('· 1 punto cada 3 segundos'), findsOneWidget);
    expect(find.text('Entrenamiento personal'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a shared core total paints the podium and the profiles', (
    tester,
  ) async {
    await showBoard(tester, [
      member('Ana', 9, legs: 9, chest: 0, core: 70),
      member('me', 4, legs: 13, chest: 3, core: 20),
      member('Cris', 2, legs: 2, chest: 0),
    ]);
    Finder mapOf(String id) => find.descendant(
      of: find.byKey(ValueKey('member-$id')),
      matching: find.byType(MuscleBodyMap),
    );
    expect(tester.widget<MuscleBodyMap>(mapOf('Ana')).coreReps, 70);
    expect(tester.widget<MuscleBodyMap>(mapOf('Cris')).coreReps, 0);
    // The best group and its rank include the core.
    expect(find.text('Abdomen'), findsNWidgets(2));
    expect(find.text('Plata'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('member-Ana')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('70 reps y segundos'), findsOneWidget);
    expect(find.text('Tú · 20'), findsOneWidget);
    expect(find.text('Historial personal'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Piernas'));
    await tester.pumpAndSettle();
    expect(find.text('Historial personal'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Without the total from the server, the group is left out.
    await tester.tap(find.byKey(const ValueKey('member-Cris')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Piernas'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Abdomen'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('each map uses the figure its member chose', (tester) async {
    await showBoard(tester, [
      member('unset', 95, legs: 5, chest: 5),
      member('other', 90, legs: 5, chest: 5, figure: BodyFigure.female),
      // The ranking may still carry the figure I had before.
      member('me', 80, legs: 5, chest: 5, figure: BodyFigure.male),
    ], ownFigure: BodyFigure.female);
    BodyFigure figureOf(Finder scope) => tester
        .widget<MuscleBodyMap>(
          find.descendant(of: scope, matching: find.byType(MuscleBodyMap)),
        )
        .figure;
    expect(
      figureOf(find.byKey(const ValueKey('member-me'))),
      BodyFigure.female,
    );
    expect(
      figureOf(find.byKey(const ValueKey('member-other'))),
      BodyFigure.female,
    );
    expect(
      figureOf(find.byKey(const ValueKey('member-unset'))),
      BodyFigure.male,
    );

    await tester.tap(find.byKey(const ValueKey('member-other')));
    await tester.pumpAndSettle();
    expect(figureOf(find.byType(Scaffold).last), BodyFigure.female);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('member-me')));
    await tester.pumpAndSettle();
    expect(figureOf(find.byType(MuscleMapCard)), BodyFigure.female);
  });
}
