import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_session_controller.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/exercise/presentation/pages/training_session_page.dart';
import 'package:rivalfit/features/exercise/presentation/widgets/goal_celebration.dart';
import 'package:rivalfit/features/home/presentation/pages/full_body_routine_page.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
  });

  TrainingSessionPage page(WidgetTester tester) =>
      tester.widget(find.byType(TrainingSessionPage));

  Future<void> reachSquatGoal(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 660);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trainingSessionRepositoryProvider.overrideWith((_) async => null),
        ],
        child: const MaterialApp(
          home: FullBodyRoutinePage(level: FitnessLevel.beginner),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empezar con sentadillas'));
    await tester.pumpAndSettle();
    final session = tester
        .widgetList<ListenableBuilder>(find.byType(ListenableBuilder))
        .map((builder) => builder.listenable)
        .whereType<TrainingSessionController>()
        .single;
    session
      ..updatePosture(ready: true)
      ..start();
    final goal = page(tester).routine!.goal;
    for (var i = 1; i < goal; i++) {
      session.recordValidRep();
    }
    await tester.pump();
    expect(find.byType(GoalCelebration), findsNothing);
    expect(session.phase, TrainingPhase.active);
    session.recordValidRep();
    await tester.pump();
    expect(session.phase, TrainingPhase.finished);
    expect(session.reps, goal);
    expect(find.text('¡Meta cumplida!'), findsOneWidget);
    expect(find.text('Sigue: Lagartijas'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  }

  testWidgets('reaching the goal counts down to the next exercise', (
    tester,
  ) async {
    await reachSquatGoal(tester);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(GoalCelebration), findsOneWidget);
    expect(page(tester).movement, TrainingMovement.squat);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(page(tester).movement, TrainingMovement.pushUp);
    expect(find.text('Activar cámara'), findsOneWidget);
  });

  testWidgets('stopping the countdown keeps the series result', (tester) async {
    await reachSquatGoal(tester);
    await tester.tap(find.text('Detener y ver la serie'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('Serie terminada'), findsOneWidget);
    expect(page(tester).movement, TrainingMovement.squat);
  });

  testWidgets('waits for the series to be saved', (tester) async {
    var advances = 0;
    Widget app({required bool busy}) => MaterialApp(
      home: GoalCelebration(
        result: '30 s',
        nextLabel: null,
        busy: busy,
        onAdvance: () => advances++,
        onReview: () {},
      ),
    );
    await tester.pumpWidget(app(busy: true));
    await tester.pump(const Duration(seconds: 7));
    expect(advances, 0);
    expect(find.text('Guardando sesión…'), findsOneWidget);
    await tester.pumpWidget(app(busy: false));
    await tester.pump(const Duration(seconds: 3));
    expect(advances, 1);
  });
}
