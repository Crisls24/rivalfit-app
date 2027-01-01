import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_providers.dart';
import 'package:rivalfit/features/home/presentation/tabs/progress_view.dart';
import 'package:rivalfit/features/home/presentation/training_progress.dart';
import 'package:rivalfit/features/home/presentation/widgets/muscle_map_card.dart';

class _AuthRepository extends Mock implements AuthRepository {}

User _user([FigureChoice? choice]) => User(
  id: 'me',
  displayName: 'Ana',
  email: '',
  authProvider: AuthProviderType.email,
  createdAt: DateTime.utc(2026),
  figureChoice: choice,
);

void main() {
  test('an unknown or missing stored figure counts as not chosen', () {
    expect(BodyFigure.fromStorage('female'), BodyFigure.female);
    expect(BodyFigure.fromStorage('male'), BodyFigure.male);
    expect(BodyFigure.fromStorage(null), isNull);
    expect(BodyFigure.fromStorage(3), isNull);
    expect(FigureChoice.fromStorage('undisclosed')?.figure, isNull);
    // Older versions and the server must not take it for a figure.
    expect(BodyFigure.fromStorage('undisclosed'), isNull);
  });

  testWidgets('choosing a figure saves it, and a failure keeps the old one', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = _AuthRepository();
    when(() => repo.currentUserSnapshot).thenReturn(_user());
    when(() => repo.onAuthStateChange).thenAnswer((_) => const Stream.empty());
    Future<({User? user, Failure? error})> save() => repo.updateProfile(
      displayName: 'Ana',
      figureChoice: FigureChoice.female,
    );
    when(save).thenAnswer(
      (_) async =>
          (user: null, error: const ServerFailure(message: 'sin conexión')),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          trainingProgressProvider.overrideWithValue(
            const AsyncData(TrainingProgress(0, 0)),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: ProgressView())),
      ),
    );
    BodyFigure shown() => tester
        .widget<MuscleMapCard>(find.byType(MuscleMapCard, skipOffstage: false))
        .figure;
    await tester.pump();
    expect(shown(), BodyFigure.male);

    await tester.tap(find.text('Elige tu figura').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mujer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo guardar'), findsOneWidget);
    expect(shown(), BodyFigure.male);

    when(
      save,
    ).thenAnswer((_) async => (user: _user(FigureChoice.female), error: null));
    await tester.tap(find.text('Mujer'));
    await tester.pumpAndSettle();
    expect(find.text('Elige tu figura'), findsNothing);
    expect(shown(), BodyFigure.female);
    // Already answered: from now on it is changed in Ajustes.
    expect(find.text('Elige tu figura'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('taps follow the shape of the female figure', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MuscleMapCard(
              figure: BodyFigure.female,
              core: (reps: 0, plankSeconds: 0),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final body = tester.getRect(find.byType(MuscleBodyMap));
    Future<void> tapArt(double x, double y) async {
      await tester.tapAt(body.topLeft + Offset(x, y) * (body.width / 1024));
      await tester.pumpAndSettle();
    }

    bool selected(String label) => tester
        .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
        .selected;

    await tapArt(512, 560);
    expect(selected('Abdomen'), isTrue);
    await tapArt(512, 430); // The sports top is not a muscle group.
    expect(selected('Abdomen'), isTrue);
    await tapArt(680, 390);
    expect(selected('Pecho y brazos'), isTrue);
    await tapArt(410, 900);
    expect(selected('Piernas'), isTrue);
  });
}
