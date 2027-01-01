import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rivalfit/core/steps/daily_steps.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/pages/home_page.dart';
import 'package:rivalfit/features/home/presentation/tabs/profile_view.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/domain/repositories/league_repository.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/profile/presentation/profile_activity.dart';
import 'package:rivalfit/features/profile/presentation/weight_history.dart';

class _AuthRepository extends Mock implements AuthRepository {}

class _LeagueRepository extends Mock implements LeagueRepository {}

SavedTrainingSession _squats(DateTime ended, int minutes) =>
    SavedTrainingSession(
      ownerId: 'profile-user',
      state: SavedSessionState.confirmed,
      result: TrainingSessionResult(
        sessionId: ended.toIso8601String(),
        exerciseId: TrainingMovement.squat.id,
        rulesVersion: TrainingMovement.squat.rulesVersion,
        source: TrainingSource.camera,
        startedAtUtc: ended.subtract(Duration(minutes: minutes)),
        endedAtUtc: ended,
        activeDuration: Duration(minutes: minutes),
        validReps: 10,
      ),
    );

void main() {
  test('walking and exercise are kept apart and add up to the total', () {
    final now = DateTime(2026, 12, 2, 20);
    final sessions = [_squats(DateTime(2026, 12, 2, 12), 12)];
    const steps = {'2026-12-01': 9000, '2026-12-02': 3000, '2026-12-03': 500};
    final summary = summarizeProfileActivity(sessions, steps, [
      (day: DateTime(2026, 12, 1), kg: 65),
    ], now);
    expect(summary.steps, [null, 9000, 3000, null, null, null, null]);
    expect(summary.exercise, [
      Duration.zero,
      Duration.zero,
      const Duration(minutes: 12),
      null,
      null,
      null,
      null,
    ]);
    expect(summary.walkingCalories, 260);
    expect(summary.exerciseCalories, 36);
    expect(summary.calories, 296);

    // Steps and minutes do not need a weight, only the calories do.
    final unweighed = summarizeProfileActivity(
      sessions,
      steps,
      const [],
      now,
    );
    expect(unweighed.steps, summary.steps);
    expect(unweighed.exercise, summary.exercise);
    expect(unweighed.calories, isNull);
    expect(unweighed.walkingCalories, isNull);
    expect(unweighed.exerciseCalories, isNull);
  });

  testWidgets('the rings show today and the average of a past week', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(392, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    DateTime lastWeek(int day) =>
        DateTime(monday.year, monday.month, monday.day - 7 + day, 12);
    final status = StateProvider<String>((_) => 'ready');
    final repo = _AuthRepository();
    when(() => repo.currentUserSnapshot).thenReturn(
      User(
        id: 'profile-user',
        displayName: 'Rival',
        alias: 'rival',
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
          savedTrainingSessionsProvider.overrideWith(
            (_) => Stream.value([
              _squats(now, 12),
              _squats(lastWeek(0), 28),
              _squats(lastWeek(3), 42),
            ]),
          ),
          profileStepsProvider.overrideWith((ref, period) async {
            final current = ref.watch(status);
            return (
              status: current,
              days: current == 'permission'
                  ? <String, int>{}
                  : {
                      if (period.start == monday) stepsDayKey(now): 3400,
                      if (period.start != monday) ...{
                        stepsDayKey(lastWeek(0)): 8000,
                        stepsDayKey(lastWeek(1)): 5000,
                      },
                    },
            );
          }),
          weightHistoryProvider.overrideWith(
            (_) => Stream.value([(day: lastWeek(0), kg: 65.0)]),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: ProfileView())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pasos de hoy'), findsOneWidget);
    expect(find.text('3,400'), findsOneWidget);
    expect(find.text('12 min'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Pasos, hoy: 3,400 de 6,000'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Ejercicio, hoy: 12 min de 20 min'),
      findsOneWidget,
    );
    expect(find.text('74 kcal en la semana'), findsOneWidget);
    expect(find.text('36 kcal en la semana'), findsOneWidget);

    await tester.tap(find.byTooltip('Semana anterior'));
    await tester.pumpAndSettle();
    // Steps average the days with a reading; exercise counts the rest days.
    expect(
      find.bySemanticsLabel('Pasos, promedio por día: 6,500 de 6,000'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Ejercicio, promedio por día: 10 min de 20 min'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Lunes, 8,000 pasos'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Jueves, 42 min de ejercicio'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Semana siguiente'));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ProfileView)),
    );
    container.read(status.notifier).state = 'permission';
    await tester.pumpAndSettle();
    expect(find.text('Conéctalos en Entrenar'), findsOneWidget);
    expect(find.bySemanticsLabel('Pasos, hoy: sin datos'), findsOneWidget);
    expect(find.text('12 min'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'days before the first weight use it and future days are omitted',
    () {
      final now = DateTime(2026, 12, 2);
      final summary = summarizeProfileActivity(
        const [],
        {'2026-11-30': 6000, '2026-12-01': 6000, '2026-12-03': 6000},
        [(day: DateTime(2026, 12, 1), kg: 70)],
        now,
      );
      expect(summary.days[0]?.walking, closeTo(140, .01));
      expect(summary.days[1]?.walking, closeTo(140, .01));
      expect(summary.days[3], isNull);
      expect(summary.average, 140);
    },
  );

  for (final scale in [1.5, 2.0]) {
    testWidgets('weight labels do not overlap with text at $scale', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final now = DateTime.now();
      final repo = _AuthRepository();
      when(() => repo.currentUserSnapshot).thenReturn(
        User(
          id: 'profile-user',
          displayName: 'Rival',
          alias: 'rival',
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
            savedTrainingSessionsProvider.overrideWith(
              (_) => Stream.value([]),
            ),
            profileStepsProvider.overrideWith(
              (_, _) async => (status: 'ready', days: <String, int>{}),
            ),
            weightHistoryProvider.overrideWith(
              (_) => Stream.value([(day: now, kg: 65.0)]),
            ),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const Scaffold(body: ProfileView()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('64,3'), 100);
      expect(
        tester.getBottomLeft(find.text('65,7')).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('65,0')).dy),
      );
      expect(
        tester.getBottomLeft(find.text('65,0')).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('64,3')).dy),
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final (size, scale, byMonth) in const [
    (Size(392, 760), 1.0, false),
    (Size(320, 640), 1.0, true),
    (Size(320, 1000), 2.0, false),
    (Size(320, 1000), 2.0, true),
  ]) {
    testWidgets('huge values stay in place at $size x$scale month $byMonth', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final today = DateUtils.dateOnly(DateTime.now());
      final days = [for (var i = 0; i < 62; i++) DateUtils.addDaysToDate(today, -i)];
      final repo = _AuthRepository();
      when(() => repo.currentUserSnapshot).thenReturn(
        User(
          id: 'profile-user',
          displayName: 'Rival',
          alias: 'rival',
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
            savedTrainingSessionsProvider.overrideWith(
              (_) => Stream.value([
                for (final day in days)
                  _squats(day.add(const Duration(hours: 23, minutes: 59)), 1439),
              ]),
            ),
            profileStepsProvider.overrideWith(
              (_, _) async => (
                status: 'ready',
                days: {for (final day in days) stepsDayKey(day): 100000},
              ),
            ),
            weightHistoryProvider.overrideWith(
              (_) => Stream.value([
                for (final (i, day) in days.indexed)
                  (day: day, kg: i.isEven ? 300.0 : 30.0),
              ]),
            ),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const Scaffold(body: ProfileView()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (byMonth) {
        await tester.tap(find.byTooltip('Cambiar periodo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mes').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Mes anterior'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      for (final (value, goal) in [
        ('100,000', 'de 6,000'),
        ('23h 59m', 'de 20 min'),
      ]) {
        final ring = tester.getRect(
          find
              .ancestor(
                of: find.text(value),
                matching: find.byType(CustomPaint),
              )
              .first,
        );
        for (final text in [value, goal]) {
          final box = tester.getRect(find.text(text));
          for (final corner in [
            box.topLeft,
            box.topRight,
            box.bottomLeft,
            box.bottomRight,
          ]) {
            expect(
              (corner - ring.center).distance,
              lessThanOrEqualTo(ring.width / 2 - 8),
              reason: '$text touches its circle',
            );
          }
        }
      }
    });
  }

  testWidgets(
    'narrow profile renders real sample data and opens account settings',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 710));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const stepsChannel = MethodChannel('rivalfit/daily_steps');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        stepsChannel,
        (_) async => {'status': 'unsupported'},
      );
      addTearDown(() => messenger.setMockMethodCallHandler(stepsChannel, null));
      final repo = _AuthRepository();
      final leagueRepo = _LeagueRepository();
      when(leagueRepo.getMyLeagues)
          .thenAnswer((_) async => (leagues: <League>[], error: null));
      final today = DateUtils.dateOnly(DateTime.now());
      final previousMonth = DateTime(today.year, today.month - 1);
      final hasEarlierSteps = StateProvider<bool>((_) => true);
      final historyReady = Completer<void>();
      var historyLoads = 0;
      var stepsLoads = 0;
      double? savedWeight;
      final history = StateProvider<List<WeightEntry>>(
        (_) => [
          (day: today, kg: 70.0),
          (day: DateTime(previousMonth.year, previousMonth.month, 3), kg: 70.0),
          (day: previousMonth, kg: 70.8),
        ],
      );
      when(() => repo.currentUserSnapshot).thenReturn(
        User(
          id: 'profile-user',
          displayName: 'Rival',
          alias: 'alias_largo_para_probar_ajuste',
          email: 'rival@example.com',
          authProvider: AuthProviderType.email,
          weightKg: 72,
          createdAt: DateTime.utc(2026),
        ),
      );
      when(() => repo.onAuthStateChange)
          .thenAnswer((_) => const Stream<User?>.empty());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith((_) => AuthController(repo)),
            leagueFileStoreProvider.overrideWithValue(null),
            leagueRepositoryProvider.overrideWithValue(leagueRepo),
            savedTrainingSessionsProvider.overrideWith((_) => Stream.value([])),
            profileStepsProvider.overrideWith((ref, period) async {
              stepsLoads++;
              final current = today.toIso8601String().split('T').first;
              final historical = previousMonth
                  .toIso8601String()
                  .split('T')
                  .first;
              return (
                status: 'ready',
                days: {
                  current: 6000,
                  if (ref.watch(hasEarlierSteps)) historical: 1000,
                },
              );
            }),
            weightHistoryProvider.overrideWith((ref) async* {
              final entries = ref.watch(history);
              historyLoads++;
              await historyReady.future;
              yield entries;
            }),
            saveWeightEntryProvider.overrideWithValue((userId, kg) async {
              expect(userId, 'profile-user');
              savedWeight = kg;
              return (day: today, kg: kg);
            }),
          ],
          child: MaterialApp(
            theme: ThemeData(
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 52),
                ),
              ),
            ),
            home: const HomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProfileView), findsNothing);
      final profileTab = find.widgetWithText(NavigationDestination, 'Perfil');
      await tester.tap(profileTab);
      await tester.pumpAndSettle();
      expect(find.text('72,0 kg'), findsNothing);
      expect(find.text('– kg'), findsOneWidget);
      expect(find.text('Cargando historial…'), findsOneWidget);
      await tester.tap(find.text('Añadir registro'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).controller?.text, isEmpty);
      expect(find.textContaining('72,0 kg'), findsNothing);
      await tester.tap(find.byTooltip('Cerrar'));
      historyReady.complete();
      await tester.pumpAndSettle();
      expect(find.text('140 kcal'), findsOneWidget);
      final navigationTop = tester.getTopLeft(find.byType(NavigationBar)).dy;
      expect(
        tester
            .getBottomRight(
              find.widgetWithText(FilledButton, 'Añadir registro'),
            )
            .dy,
        lessThan(navigationTop),
      );
      expect(
        tester
            .getBottomRight(find.bySemanticsLabel(RegExp(r'^Peso por fecha\.')))
            .dy,
        lessThan(navigationTop),
      );
      await tester.tap(find.byTooltip('Cambiar periodo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mes anterior'));
      await tester.pumpAndSettle();
      expect(find.text('24 kcal'), findsOneWidget);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Entrenar'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileView), findsNothing);
      final loadsBeforeReturning = stepsLoads;
      await tester.tap(profileTab);
      await tester.pumpAndSettle();
      expect(stepsLoads, greaterThan(loadsBeforeReturning));
      expect(find.text('24 kcal'), findsOneWidget);
      expect(find.text('70,0 kg'), findsOneWidget);
      expect(find.textContaining('-0,8 kg'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'Peso por fecha\. .*70,8 kg.*70,0 kg')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ProfileView)),
      );
      await tester.tap(find.byTooltip('Mes siguiente'));
      container.read(history.notifier).state = [(day: today, kg: 70)];
      await tester.pumpAndSettle();
      // Entrenar already shows more steps today than the period query.
      expect(find.text('140 kcal'), findsOneWidget);
      container.read(todayStepsProvider.notifier).state = (
        day: today,
        steps: 12000,
      );
      await tester.pumpAndSettle();
      expect(find.text('280 kcal'), findsOneWidget);
      container.read(todayStepsProvider.notifier).state = null;
      await tester.pumpAndSettle();
      expect(find.textContaining('-0,8 kg'), findsNothing);
      expect(
        find.text('Registra tu peso otro día para ver el cambio.'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'Peso por fecha\. .*70,0 kg$')),
        findsOneWidget,
      );
      await tester.tap(find.text('Añadir registro'));
      await tester.pumpAndSettle();
      expect(find.text('Registrar peso'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'^Hoy · \d+ [a-z]{3} \d{4}$')),
        findsOneWidget,
      );
      expect(find.text('Registrado hoy · 70,0 kg'), findsOneWidget);
      expect(
        find.text('Al guardar, actualizas el peso de hoy.'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(field).controller?.text, isEmpty);
      expect(
        (tester.widget<TextField>(field).decoration?.focusedBorder
                as OutlineInputBorder)
            .borderSide
            .color,
        Theme.of(tester.element(field)).colorScheme.primary,
      );
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();

      container.read(history.notifier).state = [];
      await tester.pumpAndSettle();
      expect(find.text('72,0 kg'), findsNothing);
      expect(find.text('– kg'), findsOneWidget);
      expect(find.text('Sin registros en este periodo.'), findsOneWidget);
      container.read(hasEarlierSteps.notifier).state = false;
      await tester.pumpAndSettle();
      expect(find.byTooltip('Cambiar periodo'), findsNothing);
      expect(find.byTooltip('Mes anterior'), findsNothing);
      expect(find.textContaining('Este mes'), findsOneWidget);
      expect(find.byTooltip('Cambiar foto de perfil'), findsOneWidget);
      expect(find.byTooltip('Editar perfil'), findsNothing);
      expect(find.text('Rival'), findsOneWidget);
      container.read(history.notifier).state = [(day: today, kg: 70)];
      await tester.pumpAndSettle();
      final loadsBeforeSaving = historyLoads;
      await tester.tap(find.text('Añadir registro'));
      await tester.pumpAndSettle();
      await tester.enterText(field, '29');
      await tester.tap(find.text('Guardar peso'));
      await tester.pumpAndSettle();
      expect(find.text('Escribe un peso entre 30 y 300 kg.'), findsOneWidget);
      expect(savedWeight, isNull);
      await tester.enterText(field, '70,6');
      await tester.tap(find.text('Guardar peso'));
      await tester.pumpAndSettle();
      expect(savedWeight, 70.6);
      expect(historyLoads, loadsBeforeSaving);
      expect(find.text('70,6 kg'), findsOneWidget);
      expect(find.text('70,0 kg'), findsNothing);
      await tester.tap(find.byTooltip('Ajustes de cuenta'));
      await tester.pumpAndSettle();
      final settings = find.byType(Scrollable).last;
      expect(find.text('Edad'), findsOneWidget);
      await tester.drag(settings, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(find.text('Eliminar cuenta'), findsOneWidget);
      await tester.drag(settings, const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alias de Liga'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar alias de Liga'), findsOneWidget);
      expect(
        find.text('Tu alias es público y aparece en el ranking de Liga.'),
        findsOneWidget,
      );
    },
  );
}
