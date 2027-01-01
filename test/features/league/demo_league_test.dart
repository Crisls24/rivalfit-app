import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/core/widgets/photo_editor.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/league/data/repositories/demo_league_repository.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/league/presentation/pages/league_view.dart';

class _AuthRepository extends Mock implements AuthRepository {}

void main() {
  for (final asMember in [false, true]) {
    testWidgets(
      'demo menu labels ${asMember ? 'member' : 'creator'} and separates leave',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final auth = _AuthRepository();
        when(() => auth.currentUserSnapshot).thenReturn(
          User(
            id: 'demo-user',
            displayName: 'Rival',
            email: 'rival@example.com',
            authProvider: AuthProviderType.email,
            createdAt: DateTime.utc(2026),
          ),
        );
        when(() => auth.onAuthStateChange)
            .thenAnswer((_) => const Stream<User?>.empty());
        final league = DemoLeagueRepository(
          () => 'demo-user',
          asMember: asMember,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith((_) => AuthController(auth)),
              leagueFileStoreProvider.overrideWithValue(null),
              leagueRepositoryProvider.overrideWithValue(league),
              savedTrainingSessionsProvider.overrideWith(
                (_) => Stream.value([]),
              ),
            ],
            child: const MaterialApp(home: Scaffold(body: LeagueView())),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Datos de prueba'), findsOneWidget);
        expect(find.text('Invitar amigos'), findsOneWidget);
        final changePhoto = find.byTooltip('Cambiar foto de la liga');
        expect(changePhoto, asMember ? findsNothing : findsOneWidget);
        if (!asMember) {
          const channel = MethodChannel('plugins.flutter.io/image_picker');
          final messenger = tester.binding.defaultBinaryMessenger;
          var galleryOpened = false;
          messenger.setMockMethodCallHandler(channel, (call) async {
            galleryOpened =
                call.method == 'pickImage' && call.arguments['source'] == 1;
            return null;
          });
          addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
          await tester.tap(changePhoto);
          await tester.pumpAndSettle();
          expect(galleryOpened, isTrue);
          expect(
            (await league.getMyLeagues()).leagues.single.photoBytes,
            isNull,
          );
        }
        await tester.tap(find.byTooltip('Opciones de la liga'));
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        expect(
          find.descendant(of: sheet, matching: find.text('Invitar amigos')),
          findsNothing,
        );
        expect(
          find.text(asMember ? 'Tu rol · Integrante' : 'Tu rol · Creador'),
          findsOneWidget,
        );
        expect(find.text('5 de 10 integrantes'), findsOneWidget);
        expect(find.text('Reto de la liga'), findsOneWidget);
        expect(find.text('Cambiar imagen'), findsNothing);
        expect(
          find.text('Cambiar reto'),
          asMember ? findsNothing : findsOneWidget,
        );
        if (!asMember) {
          await tester.tap(find.text('Cambiar reto'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), 'Completar 20 series');
          await tester.tap(find.text('Guardar reto'));
          await tester.pumpAndSettle();
          expect(
            (await league.getMyLeagues()).leagues.single.socialBet,
            'Completar 20 series',
          );
          await tester.tap(find.byTooltip('Opciones de la liga'));
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: sheet,
              matching: find.text('Completar 20 series'),
            ),
            findsOneWidget,
          );
        }
        await tester.ensureVisible(find.text('Salir de la liga'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Salir de la liga'));
        await tester.pumpAndSettle();
        expect(find.text('¿Salir de la liga?'), findsOneWidget);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(find.text('Escuadra Rival'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('shared photo preview saves only after confirmation', (
    tester,
  ) async {
    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPhotoPreview(
                context,
                title: 'Vista previa',
                preview: const SizedBox.square(dimension: 114),
                onSave: () async {
                  saves++;
                  return null;
                },
              ),
              child: const Text('Editar foto'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Editar foto'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(saves, 0);
    await tester.tap(find.text('Editar foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar foto'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(find.text('Foto actualizada.'), findsOneWidget);
  });

  test('demo only lets the creator replace the league image', () async {
    final owner = DemoLeagueRepository(() => 'demo-user');
    final member = DemoLeagueRepository(() => 'demo-user', asMember: true);
    final id = (await owner.getMyLeagues()).leagues.firstOrNull!.id;
    final bytes = Uint8List.fromList([1, 2, 3]);
    expect(
      await owner.uploadLeaguePhoto(
        leagueId: id,
        bytes: bytes,
        fileName: 'league.jpg',
      ),
      isNull,
    );
    expect((await owner.getMyLeagues()).leagues.single.photoBytes, bytes);
    expect(
      await member.uploadLeaguePhoto(
        leagueId: id,
        bytes: bytes,
        fileName: 'league.jpg',
      ),
      isNotNull,
    );
    expect(
      (await member.getMyLeagues()).leagues.single.photoBytes,
      isNull,
    );
  });

  test('demo ranks the signed-in user in a tie one point from first', () async {
    final repository = DemoLeagueRepository(() => 'demo-user');
    final league = (await repository.getMyLeagues()).leagues.firstOrNull!;
    final ranking = (await repository.getRanking(league.id)).items;
    expect(ranking.map((member) => member.weeklyPoints), [
      101,
      100,
      100,
      26,
      0,
    ]);
    expect(ranking[1].userId, 'demo-user');
    expect(ranking[1].position, ranking[2].position);
    expect(ranking.last.lastSession, isNull);
    expect(ranking.last.legReps, isNull);
    await repository.leave(league.id);
    expect((await repository.join('ABC123')).error, isNotNull);
    expect((await repository.getMyLeagues()).leagues.firstOrNull, isNull);
    expect((await repository.join(league.code)).league?.isDemo, isTrue);
  });
}
