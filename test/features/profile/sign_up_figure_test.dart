import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_providers.dart';
import 'package:rivalfit/features/profile/presentation/pages/complete_profile_page.dart';
import 'package:rivalfit/features/profile/presentation/profile_alias.dart';
import 'package:rivalfit/features/profile/presentation/widgets/volt_button.dart';

class _AuthRepository extends Mock implements AuthRepository {}

User _user({FigureChoice? choice, bool complete = false}) => User(
  id: 'me',
  displayName: 'Ana',
  alias: 'ana_fit',
  email: '',
  authProvider: AuthProviderType.google,
  createdAt: DateTime.utc(2026),
  isProfileComplete: complete,
  figureChoice: choice,
);

void main() {
  for (final choice in FigureChoice.values) {
    testWidgets('sign-up asks for the figure and saves ${choice.name}', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(480, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _AuthRepository();
      when(() => repo.currentUserSnapshot).thenReturn(_user());
      when(() => repo.onAuthStateChange)
          .thenAnswer((_) => const Stream.empty());
      Future<Object?> save() => repo.completeProfile(
        displayName: 'Ana',
        ageYears: 25,
        alias: 'ana_fit',
        fitnessLevel: FitnessLevel.beginner,
        figureChoice: choice,
      );
      when(save).thenAnswer(
        (_) async => (user: _user(choice: choice, complete: true), error: null),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            aliasAvailabilityProvider.overrideWith(
              (_, _) async => AliasAvailability.available,
            ),
          ],
          child: MaterialApp.router(
            routerConfig: GoRouter(
              routes: [
                GoRoute(
                  path: '/',
                  builder: (_, _) => const CompleteProfilePage(),
                ),
                GoRoute(path: '/home', builder: (_, _) => const Text('inicio')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      bool canContinue() =>
          tester.widget<VoltButton>(find.byType(VoltButton)).onPressed != null;

      await tester.enterText(find.byType(TextField).last, '25');
      await tester.pumpAndSettle();
      expect(canContinue(), isFalse);

      final option = find.widgetWithText(ChoiceChip, choice.label);
      await tester.ensureVisible(option);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(canContinue(), isTrue);

      await tester.tap(find.byType(VoltButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar sin medidas'));
      await tester.pumpAndSettle();
      verify(save).called(1);
      expect(find.text('inicio'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
