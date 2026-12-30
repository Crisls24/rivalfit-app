import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/exercise/presentation/pages/training_session_page.dart';
import 'package:rivalfit/features/home/presentation/pages/full_body_routine_page.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets(
    'opens the three exercise guides in order and reports real results',
    (tester) async {
      final previousPreferences = SharedPreferencesAsyncPlatform.instance;
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      addTearDown(() {
        SharedPreferencesAsyncPlatform.instance = previousPreferences;
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 660);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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
      expect(find.text('Empezar con sentadillas'), findsOneWidget);
      expect(find.byType(TrainingSessionPage), findsNothing);
      for (final exercise in ['sentadillas', 'lagartijas', 'plancha']) {
        expect(
          find.image(AssetImage('assets/icons/pose-$exercise.png')),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('Empezar con sentadillas'));
      await tester.pumpAndSettle();

      final results = [12, 0, 20];
      final order = [
        TrainingMovement.squat,
        TrainingMovement.pushUp,
        TrainingMovement.plank,
      ];
      for (final (index, movement) in order.indexed) {
        final session = tester.widget<TrainingSessionPage>(
          find.byType(TrainingSessionPage),
        );
        expect(session.movement, movement);
        expect(
          find.textContaining('Ejercicio ${index + 1} de 3'),
          findsOneWidget,
        );
        expect(find.text('Activar cámara'), findsOneWidget);
        final advance = session.routine!.advance;
        advance(results[index]);
        advance(99);
        await tester.pumpAndSettle();
      }

      expect(find.text('2 de 3 metas alcanzadas'), findsOneWidget);
      expect(find.text('0 reps · Meta: 10 reps'), findsOneWidget);
      expect(find.text('Volver a Entrenar'), findsOneWidget);
    },
  );

  testWidgets('a free exercise shows the suggested goal', (tester) async {
    final previousPreferences = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() {
      SharedPreferencesAsyncPlatform.instance = previousPreferences;
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trainingSessionRepositoryProvider.overrideWith((_) async => null),
        ],
        child: const MaterialApp(
          home: TrainingSessionPage(
            movement: TrainingMovement.plank,
            suggestedGoal: 30,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Meta sugerida'), findsOneWidget);
    expect(find.text('30 s'), findsOneWidget);
  });
}
