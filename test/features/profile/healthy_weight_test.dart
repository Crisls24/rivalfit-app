import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/profile/domain/healthy_weight.dart';
import 'package:rivalfit/features/profile/presentation/pages/edit_profile_page.dart';
import 'package:rivalfit/features/profile/presentation/profile_activity.dart';
import 'package:rivalfit/features/profile/presentation/widgets/health_cards.dart';

class _AuthRepository extends Mock implements AuthRepository {}

void main() {
  HealthyWeight at(double kg, [int cm = 200]) =>
      HealthyWeight.of(kg: kg, heightCm: cm)!;

  test('the WHO limits are exact and the number matches the range', () {
    expect(at(73.99).range, BmiRange.under);
    expect(at(73.99).bmi, 18.4);
    expect(at(74).range, BmiRange.healthy);
    expect(at(99.99).range, BmiRange.healthy);
    expect(at(99.99).bmi, 24.9);
    expect(at(100).range, BmiRange.over);
    expect(at(119.99).range, BmiRange.over);
    expect(at(120).range, BmiRange.high);
  });

  test('both ends of the suggested weights are healthy at every height', () {
    for (var cm = 135; cm <= 250; cm++) {
      final result = at(70, cm);
      expect(at(result.minKg, cm).range, BmiRange.healthy, reason: '$cm');
      expect(at(result.maxKg, cm).range, BmiRange.healthy, reason: '$cm');
      expect(at(result.minKg - .1, cm).range, BmiRange.under, reason: '$cm');
      expect(at(result.maxKg + .1, cm).range, BmiRange.over, reason: '$cm');
    }
  });

  test('missing or impossible measures give no result', () {
    expect(HealthyWeight.of(kg: null, heightCm: 170), isNull);
    expect(HealthyWeight.of(kg: 70, heightCm: null), isNull);
    expect(HealthyWeight.of(kg: 70, heightCm: 17), isNull);
    expect(HealthyWeight.of(kg: 700, heightCm: 170), isNull);
  });

  Future<void> show(
    WidgetTester tester, {
    int? age = 30,
    int? height = 170,
    double? kg = 65,
    int daysAgo = 0,
  }) async {
    final now = DateTime(2026, 12, 31, 10);
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: HealthyWeightCard(
                user: User(
                  id: 'u',
                  displayName: 'Rival',
                  email: 'rival@example.com',
                  authProvider: AuthProviderType.email,
                  createdAt: DateTime.utc(2026),
                  heightCm: height,
                  ageYears: age,
                ),
                latest: kg == null
                    ? null
                    : (day: DateTime(2026, 12, 31 - daysAgo), kg: kg),
                loading: false,
                failed: false,
                now: now,
                formatDate: (day) => '${day.day}/${day.month}',
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  }

  testWidgets('adults see where they are and what they are missing', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Estás en tu rango sano'), findsOneWidget);
    expect(find.text('22,4'), findsOneWidget);
    expect(find.textContaining('53,5 a 72,2 kg'), findsOneWidget);
    expect(find.textContaining('último peso'), findsNothing);

    await show(tester, kg: 50);
    expect(find.text('Por debajo de tu rango sano'), findsOneWidget);
    expect(find.textContaining('Te faltan unos 3,5 kg'), findsOneWidget);

    await show(tester, kg: 75, daysAgo: 70);
    expect(find.textContaining('a unos 2,8 kg de tu rango'), findsOneWidget);
    expect(find.textContaining('Tu último peso es del'), findsOneWidget);

    await show(tester, kg: 200);
    expect(find.textContaining('Un médico puede ayudarte'), findsOneWidget);

    await tester.tap(find.byTooltip('Qué es el IMC'));
    await tester.pumpAndSettle();
    expect(find.textContaining('solo tú lo ves'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('minors and unknown ages never get a number or a range', (
    tester,
  ) async {
    for (final age in [13, 17, null]) {
      await show(tester, age: age);
      expect(find.text('22,4'), findsNothing);
      expect(find.textContaining('Peso sano'), findsNothing);
      expect(find.textContaining('rango sano'), findsNothing);
      expect(find.byTooltip('Qué es el IMC'), findsNothing);
    }
    await show(tester, age: 18);
    expect(find.text('22,4'), findsOneWidget);
  });

  testWidgets('missing data asks only for what is missing', (tester) async {
    await show(tester, height: null);
    expect(find.text('Agregar estatura'), findsOneWidget);
    await show(tester, kg: null);
    expect(find.textContaining('Añade tu peso'), findsOneWidget);
    await show(tester, age: null);
    expect(find.text('Agregar edad'), findsOneWidget);
  });

  testWidgets('the care message praises rest after many days', (tester) async {
    Future<void> care(int? days, int? age) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HealthCareCard(trainedDays: days, ageYears: age)),
      ),
    );
    await care(0, 30);
    expect(find.textContaining('Empieza a tu ritmo'), findsOneWidget);
    expect(find.textContaining('150 minutos'), findsOneWidget);
    await care(6, 15);
    expect(find.textContaining('Date un día suave'), findsOneWidget);
    expect(find.textContaining('60 minutos al día'), findsOneWidget);
    expect(find.textContaining('150 minutos'), findsNothing);
  });

  test('only different days of the last seven count as trained', () {
    final now = DateTime(2026, 12, 31, 10);
    SavedTrainingSession session(DateTime end, SavedSessionState state) =>
        SavedTrainingSession(
          ownerId: 'u',
          state: state,
          result: TrainingSessionResult(
            sessionId: createTrainingSessionId(),
            exerciseId: 'sentadillas',
            rulesVersion: 'sentadillas-v1',
            source: TrainingSource.camera,
            startedAtUtc: end.subtract(const Duration(minutes: 2)).toUtc(),
            endedAtUtc: end.toUtc(),
            activeDuration: const Duration(minutes: 1),
            validReps: 5,
          ),
        );
    const done = SavedSessionState.confirmed;
    expect(
      trainedDaysLately([
        session(DateTime(2026, 12, 31, 8), done),
        session(DateTime(2026, 12, 31, 9), done),
        session(DateTime(2026, 12, 25, 1), done),
        session(DateTime(2026, 12, 24, 23), done),
        session(DateTime(2026, 12, 30, 9), SavedSessionState.draft),
      ], now),
      2,
    );
  });

  testWidgets('the age can be corrected and rejects children under 13', (
    tester,
  ) async {
    final repo = _AuthRepository();
    User user(int age) => User(
      id: 'u',
      displayName: 'Rival',
      email: 'rival@example.com',
      authProvider: AuthProviderType.email,
      createdAt: DateTime.utc(2026),
      ageYears: age,
    );
    when(() => repo.currentUserSnapshot).thenReturn(user(17));
    when(() => repo.onAuthStateChange)
        .thenAnswer((_) => const Stream<User?>.empty());
    when(() => repo.updateProfile(displayName: 'Rival', ageYears: 18))
        .thenAnswer((_) async => (user: user(18), error: null));
    final controller = AuthController(repo);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authControllerProvider.overrideWith((_) => controller)],
        child: MaterialApp(
          home: EditProfilePage(
            user: user(17),
            section: ProfileEditSection.age,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '12');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe una edad entre 13 y 120 años.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '18');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    verify(() => repo.updateProfile(displayName: 'Rival', ageYears: 18))
        .called(1);
  });
}
