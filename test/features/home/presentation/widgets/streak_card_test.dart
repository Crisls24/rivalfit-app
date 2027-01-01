import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/widgets/streak_card.dart';
import 'package:rivalfit/features/home/presentation/widgets/streak_flame.dart';

SavedTrainingSession _squats(DateTime ended) => SavedTrainingSession(
  ownerId: 'me',
  state: SavedSessionState.pending,
  result: TrainingSessionResult(
    sessionId: '$ended',
    exerciseId: TrainingMovement.squat.id,
    rulesVersion: TrainingMovement.squat.rulesVersion,
    source: TrainingSource.camera,
    startedAtUtc: ended.subtract(const Duration(minutes: 1)),
    endedAtUtc: ended,
    activeDuration: const Duration(minutes: 1),
    validReps: 10,
  ),
);

void main() {
  final saved = StateProvider<List<SavedTrainingSession>>((_) => []);
  late DateTime now;
  late ProviderContainer container;

  setUp(() {
    now = DateTime(2027, 1, 1, 9);
    container = ProviderContainer(
      overrides: [
        savedTrainingSessionsProvider.overrideWith(
          (ref) => Stream.value(ref.watch(saved)),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> show(
    WidgetTester tester, {
    bool still = false,
    double width = 370,
    double textScale = 1,
  }) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            disableAnimations: still,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: StreakCard(now: () => now),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  FlameMood mood(WidgetTester tester) =>
      tester.widget<StreakFlame>(find.byType(StreakFlame)).mood;

  testWidgets('goes from the first set to a broken streak', (tester) async {
    await show(tester);
    await tester.pumpAndSettle();
    expect(find.text('Enciende tu racha'), findsOneWidget);
    expect(mood(tester), FlameMood.out);

    container.read(saved.notifier).state = [
      _squats(DateTime(2026, 12, 31, 12)),
    ];
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    expect(find.text('día de racha'), findsOneWidget);
    expect(find.text('Una serie hoy y llegas a 2.'), findsOneWidget);
    expect(mood(tester), FlameMood.asleep);

    container.read(saved.notifier).state = [
      _squats(DateTime(2027, 1, 1, 8)),
      _squats(DateTime(2026, 12, 31, 12)),
    ];
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1'), findsNothing);
    expect(find.text('días de racha'), findsOneWidget);
    expect(mood(tester), FlameMood.happy);

    now = DateTime(2027, 1, 3, 9);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Hoy empieza otra'), findsOneWidget);
    expect(find.text('Tu mejor racha: 2 días.'), findsOneWidget);
    expect(mood(tester), FlameMood.out);
  });

  testWidgets('midnight puts the flame to sleep with the app open', (
    tester,
  ) async {
    now = DateTime(2027, 1, 1, 23, 59);
    container.read(saved.notifier).state = [_squats(DateTime(2027, 1, 1, 8))];
    await show(tester);
    await tester.pumpAndSettle();
    expect(mood(tester), FlameMood.happy);
    now = DateTime(2027, 1, 2);
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(mood(tester), FlameMood.asleep);
  });

  testWidgets('stays still when the phone reduces motion', (tester) async {
    container.read(saved.notifier).state = [_squats(DateTime(2027, 1, 1, 8))];
    await show(tester, still: true);
    await tester.pump();
    await tester.pump();
    expect(mood(tester), FlameMood.happy);
    await tester.tap(find.byType(StreakFlame));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a long streak fits a narrow phone with large text', (
    tester,
  ) async {
    container.read(saved.notifier).state = [
      for (var day = 0; day < 1000; day++)
        _squats(DateTime(2027, 1, 1 - day, 8)),
    ];
    await show(tester, width: 300, textScale: 2);
    await tester.pumpAndSettle();
    expect(find.text('1000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reads as one sentence', (tester) async {
    final semantics = tester.ensureSemantics();
    container.read(saved.notifier).state = [_squats(DateTime(2027, 1, 1, 8))];
    await show(tester);
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('1\ndía de racha\nHoy ya sumaste. ¡Así se hace!'),
      findsOneWidget,
    );
    semantics.dispose();
  });
}
