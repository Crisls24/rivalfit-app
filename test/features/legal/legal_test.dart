import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/app/router.dart';
import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_providers.dart';
import 'package:rivalfit/features/auth/presentation/pages/signup_page.dart';
import 'package:rivalfit/features/auth/presentation/widgets/glass_input_field.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/tabs/profile_view.dart';
import 'package:rivalfit/features/legal/legal_details.dart';
import 'package:rivalfit/features/legal/legal_permission.dart';
import 'package:rivalfit/features/legal/legal_texts.dart';
import 'package:rivalfit/features/legal/presentation/accept_terms_page.dart';
import 'package:rivalfit/features/legal/presentation/legal_page.dart';
import 'package:rivalfit/features/profile/presentation/pages/complete_profile_page.dart';
import 'package:rivalfit/features/profile/presentation/pages/edit_profile_page.dart';
import 'package:rivalfit/features/profile/presentation/profile_activity.dart';
import 'package:rivalfit/features/profile/presentation/profile_alias.dart';
import 'package:rivalfit/features/profile/presentation/weight_history.dart';
import 'package:rivalfit/features/profile/presentation/widgets/volt_button.dart';

class _AuthRepository extends Mock implements AuthRepository {}

User _user({String? accepted, int? age, bool complete = false}) => User(
  id: 'me',
  displayName: 'Ana',
  alias: 'ana_fit',
  email: '',
  authProvider: AuthProviderType.google,
  createdAt: DateTime.utc(2026),
  legalVersion: accepted,
  ageYears: age,
  isProfileComplete: complete,
);

_AuthRepository _repository(User? user) {
  final repo = _AuthRepository();
  when(() => repo.currentUserSnapshot).thenReturn(user);
  when(() => repo.onAuthStateChange).thenAnswer((_) => const Stream.empty());
  return repo;
}

/// The real router, with somebody already signed in.
Future<GoRouter> _open(
  WidgetTester tester,
  _AuthRepository repo, {
  String? version = '2',
  String location = '/home',
}) async {
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(repo),
      legalVersionProvider.overrideWithValue(version),
      oauthPendingProvider.overrideWithValue(true),
    ],
  );
  addTearDown(container.dispose);
  final router = container.read(routerProvider)..go(location);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
  return router;
}

void _tapLink(WidgetTester tester, String title) {
  tester.renderObject(find.textContaining('Acepto los'));
  final text = tester.widget<RichText>(
    find.descendant(
      of: find.textContaining('Acepto los'),
      matching: find.byType(RichText),
    ),
  );
  text.text.visitChildren((span) {
    if (span is TextSpan && span.text == title) {
      (span.recognizer! as dynamic).onTap();
      return false;
    }
    return true;
  });
}

void main() {
  setUpAll(() => registerFallbackValue(<LegalPermission>{}));

  test('the texts are ready only without blanks', () {
    final blanks = RegExp(r'\[[A-ZÁÉÍÓÚÑ ]+\]');
    final pending = LegalDocument.values.any((d) => blanks.hasMatch(d.text));
    if (legalReady) expect(pending, isFalse);
    if (pending) expect(legalReady, isFalse);
    expect(
      ProviderContainer().read(legalVersionProvider),
      legalReady ? LegalDetails.version : null,
    );
    // The server only records versions written like this.
    expect(LegalDetails.version, matches(r'^[A-Za-z0-9.-]{1,30}$'));
    // Personal data never lives in the public repository.
    final source = File('lib/features/legal/legal_details.dart')
        .readAsStringSync();
    for (final name in ['owner', 'address', 'phone', 'email', 'courts']) {
      expect(source, contains('$name = String.fromEnvironment('));
    }
  });

  for (final accepted in [null, '1']) {
    testWidgets('whoever accepted $accepted must accept version 2', (
      tester,
    ) async {
      final repo = _repository(_user(accepted: accepted));
      when(() => repo.acceptLegal('2'))
          .thenAnswer((_) async => (user: _user(accepted: '2'), error: null));
      final router = await _open(tester, repo);

      expect(find.byType(AcceptTermsPage), findsOneWidget);
      expect(
        find.text(
          accepted == null ? 'Antes de seguir' : 'Actualizamos los términos',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Aceptar y seguir'));
      verifyNever(() => repo.acceptLegal(any()));

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.text('Aceptar y seguir'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      verify(() => repo.acceptLegal('2')).called(1);
      expect(find.byType(CompleteProfilePage), findsOneWidget);
      expect(router.state.uri.path, '/complete-profile');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('nobody gets in when the acceptance is not saved', (
    tester,
  ) async {
    final repo = _repository(_user());
    when(() => repo.acceptLegal('2')).thenAnswer(
      (_) async => (user: null, error: const ServerFailure(message: 'x')),
    );
    await _open(tester, repo);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Aceptar y seguir'));
    await tester.pumpAndSettle();
    expect(find.byType(AcceptTermsPage), findsOneWidget);
    expect(find.textContaining('No pudimos guardar'), findsOneWidget);
    expect(find.text('Aceptar y seguir'), findsOneWidget);
  });

  testWidgets('an invitation is kept until the terms are accepted', (
    tester,
  ) async {
    final router = await _open(
      tester,
      _repository(_user()),
      location: '/join/ABC123',
    );
    expect(find.byType(AcceptTermsPage), findsOneWidget);
    expect(router.state.uri.queryParameters['next'], '/join/ABC123');
  });

  for (final version in ['2', null]) {
    testWidgets('sign-up asks for adults and for the health permission, version $version', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(480, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _repository(_user(accepted: version));
      const health = {LegalPermission.health};
      Future<Object?> allow() => repo.acceptLegal('2', permissions: health);
      Future<Object?> save() => repo.completeProfile(
        displayName: 'Ana',
        ageYears: 18,
        alias: 'ana_fit',
        fitnessLevel: FitnessLevel.beginner,
        heightCm: 165,
        figureChoice: FigureChoice.female,
      );
      when(allow).thenAnswer((_) async => (user: _user(), error: null));
      when(save).thenAnswer(
        (_) async => (user: _user(complete: true), error: null),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            legalVersionProvider.overrideWithValue(version),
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
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.widgetWithText(ChoiceChip, FigureChoice.female.label));
      final age = find.byType(TextField).last;
      await tester.enterText(age, '17');
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsNothing);
      expect(canContinue(), isFalse);
      await tester.enterText(age, '18');
      await tester.pumpAndSettle();
      expect(find.byType(Checkbox), findsNothing);
      expect(canContinue(), isTrue);

      await tap(find.byType(VoltButton));
      expect(canContinue(), isTrue);
      await tester.enterText(find.byType(TextField).last, '165');
      await tester.pumpAndSettle();
      expect(canContinue(), isFalse);
      expect(find.textContaining('Marca la casilla'), findsOneWidget);
      await tap(find.byType(Checkbox));
      await tap(find.byType(VoltButton));
      if (version == null) {
        verifyNever(
          () => repo.acceptLegal(any(), permissions: any(named: 'permissions')),
        );
        verify(save).called(1);
      } else {
        verifyInOrder([allow, save]);
      }
      expect(find.text('inicio'), findsOneWidget);
    });
  }

  testWidgets('the height is not saved without permission', (tester) async {
    const health = {LegalPermission.health};
    final repo = _repository(_user(accepted: '2', age: 30));
    Future<Object?> save() =>
        repo.updateProfile(displayName: 'Ana', heightCm: 165);
    Future<Object?> allow() => repo.acceptLegal('2', permissions: health);
    when(save).thenAnswer((_) async => (user: _user(), error: null));
    when(allow).thenAnswer(
      (_) async => (user: null, error: const ServerFailure(message: 'x')),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          legalVersionProvider.overrideWithValue('2'),
        ],
        child: MaterialApp(
          home: EditProfilePage(
            user: _user(age: 30),
            section: ProfileEditSection.height,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), '165');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(find.text('Marca la casilla para guardar.'), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(find.textContaining('tu permiso'), findsOneWidget);
    verifyNever(save);

    when(allow).thenAnswer((_) async => (user: _user(), error: null));
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    verify(save).called(1);
  });

  testWidgets('the first weight needs permission', (tester) async {
    await tester.binding.setSurfaceSize(const Size(480, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const health = {LegalPermission.health};
    final repo = _repository(_user(accepted: '2', age: 30, complete: true));
    Future<Object?> allow() => repo.acceptLegal('2', permissions: health);
    when(allow).thenAnswer(
      (_) async => (user: null, error: const ServerFailure(message: 'x')),
    );
    double? saved;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          legalVersionProvider.overrideWithValue('2'),
          savedTrainingSessionsProvider.overrideWith((_) => Stream.value([])),
          profileStepsProvider.overrideWith(
            (_, _) async => (status: 'ready', days: <String, int>{}),
          ),
          weightHistoryProvider.overrideWith((_) => Stream.value(const [])),
          saveWeightEntryProvider.overrideWithValue((_, kg) async {
            saved = kg;
            return (day: DateTime(2027), kg: kg);
          }),
        ],
        child: const MaterialApp(home: Scaffold(body: ProfileView())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Añadir registro'));
    await tester.tap(find.text('Añadir registro'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '70');
    await tester.tap(find.text('Guardar peso'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Marca la casilla'), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Guardar peso'));
    await tester.pumpAndSettle();
    expect(find.textContaining('tu permiso'), findsOneWidget);
    expect(saved, isNull);

    when(allow).thenAnswer((_) async => (user: _user(), error: null));
    await tester.tap(find.text('Guardar peso'));
    await tester.pumpAndSettle();
    expect(saved, 70);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('a draft is never asked for', (tester) async {
    await _open(tester, _repository(_user()), version: null);
    expect(find.byType(AcceptTermsPage), findsNothing);
    expect(find.byType(CompleteProfilePage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  for (final version in ['2', null]) {
    testWidgets('sign-up opens both texts and sends version $version', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(480, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _repository(null);
      Future<Object?> signUp() => repo.signUpWithEmail(
        email: 'ana@example.com',
        password: 'Segura123!',
        displayName: 'ana',
        legalVersion: version,
      );
      when(signUp).thenAnswer(
        (_) async => (user: null, error: const ServerFailure(message: 'x')),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            legalVersionProvider.overrideWithValue(version),
          ],
          child: const MaterialApp(home: SignUpPage()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      for (final document in LegalDocument.values) {
        _tapLink(tester, document.title);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(LegalPage), findsOneWidget);
        expect(
          find.textContaining('Borrador'),
          version == null ? findsOneWidget : findsNothing,
        );
        Navigator.of(tester.element(find.byType(LegalPage))).pop();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      expect(
        find.textContaining('tu aceptación no se guarda'),
        version == null ? findsOneWidget : findsNothing,
      );

      final fields = find.byType(GlassInputField);
      await tester.enterText(fields.at(0), 'ana@example.com');
      await tester.enterText(fields.at(1), 'ana');
      await tester.enterText(fields.at(2), 'Segura123!');
      await tester.pump();
      await tester.tap(find.text('Crear Cuenta'));
      verifyNever(signUp);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.text('Crear Cuenta'));
      await tester.pump();
      verify(signUp).called(1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
