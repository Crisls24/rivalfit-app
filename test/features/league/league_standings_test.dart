import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/widgets/muscle_map_card.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_standings.dart';

LeagueMember member(
  String id,
  int points, {
  int? legs,
  int? chest,
  int? core,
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
  dailyAward: award,
  lastSession: session,
);

Future<void> showBoard(WidgetTester tester, List<LeagueMember> members) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        savedTrainingSessionsProvider.overrideWith((_) => Stream.value([])),
      ],
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: LeagueStandings(members: members, currentUserId: 'me'),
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
      for (final closed in [false, true]) {
        await showBoard(tester, [
          member(
            'Ana',
            12,
            award: (reps: 12, day: DateTime(2026, 11, 24), closed: closed),
          ),
          member('Beto', 9),
          member('Cris', 8),
          member('me', 4),
        ]);
        final award = find.textContaining(
          closed ? 'GANADOR DEL DÍA' : 'LIDERATO EN CURSO',
        );
        expect(
          tester.getTopLeft(award).dy,
          lessThan(tester.getTopLeft(find.text('Clasificación')).dy),
        );
        expect(find.text('12 reps confirmadas'), findsOneWidget);
      }
    },
  );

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
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Without the total from the server, the group is left out.
    await tester.tap(find.byKey(const ValueKey('member-Cris')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Piernas'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Abdomen'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
