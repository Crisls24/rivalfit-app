import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/tabs/profile_view.dart';
import 'package:rivalfit/features/profile/presentation/profile_activity.dart';
import 'package:rivalfit/features/profile/presentation/weight_history.dart';

class _AuthRepository extends Mock implements AuthRepository {}

void main() {
  test(
    'calories use the weight on record for each day and omit future days',
    () {
      final now = DateTime(2026, 12, 2);
      final summary = summarizeProfileActivity(
        const [],
        {'2026-11-30': 6000, '2026-12-01': 6000, '2026-12-03': 6000},
        [(day: DateTime(2026, 12, 1), kg: 70)],
        now,
      );
      expect(summary.days[0], isNull);
      expect(summary.days[1]?.walking, closeTo(140, .01));
      expect(summary.days[3], isNull);
      expect(summary.average, 140);
    },
  );

  testWidgets(
    'narrow profile renders real sample data and opens account settings',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 710));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _AuthRepository();
      when(() => repo.currentUserSnapshot).thenReturn(
        User(
          id: 'profile-user',
          displayName: 'Rival',
          alias: 'alias_largo_para_probar_ajuste',
          email: 'rival@example.com',
          authProvider: AuthProviderType.email,
          createdAt: DateTime.utc(2026),
        ),
      );
      when(() => repo.onAuthStateChange)
          .thenAnswer((_) => const Stream<User?>.empty());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith((_) => AuthController(repo)),
            savedTrainingSessionsProvider.overrideWith((_) => Stream.value([])),
            profileStepsProvider.overrideWith((_) async => {}),
            weightHistoryProvider.overrideWith(
              (_) async => [
                (day: DateTime(2026, 12, 1), kg: 70.0),
                (day: DateTime(2026, 11, 29), kg: 70.8),
              ],
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: ProfileView())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Esta semana'), findsOneWidget);
      expect(find.text('70,0 kg'), findsOneWidget);
      expect(find.text('-0,8 kg'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Ajustes de cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(find.text('Eliminar cuenta'), findsOneWidget);
    },
  );
}
