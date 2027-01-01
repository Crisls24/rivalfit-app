import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/domain/repositories/league_repository.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/league/presentation/pages/league_join_page.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_dialogs.dart';

class _Repository extends Mock implements LeagueRepository {}

class _AuthRepository extends Mock implements AuthRepository {}

Future<void> _openSheet(
  WidgetTester tester,
  void Function(BuildContext) open,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => open(context),
            child: const Text('Abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final platform =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(
    () => platform.setMockMethodCallHandler(SystemChannels.platform, null),
  );

  testWidgets('code sheet reports invalid input and submits a pasted code', (
    tester,
  ) async {
    String? submitted;
    var clipboard = 'NO';
    platform.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return call.method == 'Clipboard.getData' ? {'text': clipboard} : null;
    });
    await _openSheet(tester, (context) async {
      submitted = await showLeagueCodeSheet(context);
    });

    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    await tester.tap(find.text('Ver liga'));
    await tester.pumpAndSettle();
    expect(
      find.text('Escribe las 6 letras o números del código.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Pegar'));
    await tester.pumpAndSettle();
    expect(find.text('Copia un código de 6 letras o números.'), findsOneWidget);

    clipboard = ' abC123 ';
    await tester.tap(find.text('Pegar'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'ABC123',
    );
    await tester.tap(find.text('Ver liga'));
    await tester.pumpAndSettle();
    expect(submitted, 'ABC123');
  });

  testWidgets('copies the download link and keeps the share sheet open', (
    tester,
  ) async {
    Object? copied;
    platform.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'];
      }
      return null;
    });
    await _openSheet(tester, showShareRivalFitSheet);
    await tester.tap(find.text('Copiar enlace'));
    await tester.pumpAndSettle();
    expect(copied, 'https://rivalfit.iscx.site/#descargar');
    expect(find.text('Compartir RivalFit'), findsOneWidget);
    expect(find.text('Enlace copiado'), findsOneWidget);
  });

  testWidgets(
    'league preview requires a confirmation and keeps join errors inline',
    (tester) async {
      final repository = _Repository();
      final league = League(
        id: 'league',
        name: 'Equipo',
        code: 'ABC123',
        ownerId: 'owner',
        maxMembers: 10,
        memberCount: 2,
        createdAt: DateTime.utc(2026),
      );
      const failure = NetworkFailure();
      when(repository.getMyLeagues)
          .thenAnswer((_) async => (leagues: <League>[], error: null));
      when(() => repository.findByCode(league.code))
          .thenAnswer((_) async => (league: league, error: null));
      when(() => repository.join(league.code))
          .thenAnswer((_) async => (league: null, error: failure));

      final auth = _AuthRepository();
      when(() => auth.onAuthStateChange)
          .thenAnswer((_) => const Stream<User?>.empty());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith((_) => AuthController(auth)),
            leagueFileStoreProvider.overrideWithValue(null),
            leagueRepositoryProvider.overrideWithValue(repository),
          ],
          child: MaterialApp(home: LeagueJoinPage(code: league.code)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Equipo'), findsOneWidget);
      verifyNever(() => repository.join(league.code));

      await tester.tap(find.text('Unirme a la liga'));
      await tester.pumpAndSettle();
      verify(() => repository.join(league.code)).called(1);
      expect(find.text(failure.message), findsOneWidget);
      expect(find.text('Unirme a la liga'), findsOneWidget);
    },
  );
}
