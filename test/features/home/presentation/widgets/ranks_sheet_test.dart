import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/domain/repositories/auth_repository.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_providers.dart';
import 'package:rivalfit/features/home/presentation/tabs/progress_view.dart';
import 'package:rivalfit/features/home/presentation/training_progress.dart';
import 'package:rivalfit/features/home/presentation/widgets/muscle_map_card.dart';
import 'package:rivalfit/features/home/presentation/rank_tiers.dart';

class _SignedOut extends Fake implements AuthRepository {
  @override
  User? get currentUserSnapshot => null;

  @override
  Stream<User?> get onAuthStateChange => const Stream.empty();
}

Future<void> _openProgress(
  WidgetTester tester,
  AsyncValue<TrainingProgress> state, {
  double textScale = 1,
}) async {
  await tester.binding.setSurfaceSize(const Size(320, 568));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        trainingProgressProvider.overrideWithValue(state),
        authRepositoryProvider.overrideWithValue(_SignedOut()),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: ProgressView()),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _tapRanks(WidgetTester tester, {required bool global}) async {
  final label = find.text('Ver todos los rangos');
  final target = global ? label.last : label.first;
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Finder _inSheet(Finder finder) =>
    find.descendant(of: find.byType(BottomSheet), matching: finder);

void main() {
  test('both ladders climb and every rank has its own art', () {
    for (final tiers in [globalRanks, muscleRanks]) {
      expect(tiers.first.minReps, 0);
      for (var i = 1; i < tiers.length; i++) {
        expect(tiers[i].minReps, greaterThan(tiers[i - 1].minReps));
      }
    }
    final all = [...globalRanks, ...muscleRanks];
    expect({for (final tier in all) tier.asset}.length, all.length);
    expect({for (final tier in all) tier.name}.length, all.length);
    for (final tier in all) {
      expect(File(tier.asset).existsSync(), isTrue, reason: tier.asset);
    }
    for (final tier in muscleRanks.skip(1)) {
      for (final figure in BodyFigure.values) {
        final asset = tier.bodyAsset(figure);
        expect(File(asset).existsSync(), isTrue, reason: asset);
      }
    }
  });

  test('nobody drops below the global rank they already had', () {
    const before = {
      'Novato': 0,
      'Principiante': 50,
      'Intermedio': 500,
      'Avanzado': 2000,
      'Maestro': 10000,
    };
    for (final entry in before.entries) {
      expect(TrainingProgress(entry.value, 0).rank, entry.key);
    }
  });

  test('muscle ranks change exactly at their first rep', () {
    expect(const MuscleRank(0).label, 'Sin entrenar');
    expect(const MuscleRank(1).label, 'Bronce');
    expect(const MuscleRank(49).label, 'Bronce');
    expect(const MuscleRank(50).label, 'Plata');
    expect(const MuscleRank(999999).label, 'Divino');
    expect(rankProgress(muscleRanks, 40000).missing, isNull);
  });

  testWidgets('global rank opens every rank and marks the current one', (
    tester,
  ) async {
    await _openProgress(
      tester,
      const AsyncData(TrainingProgress(620, 0, legReps: 620)),
    );
    await _tapRanks(tester, global: true);

    for (final rank in globalRanks) {
      expect(_inSheet(find.text(rank.name)), findsOneWidget);
    }
    expect(
      _inSheet(find.byType(RankEmblem)),
      findsNWidgets(globalRanks.length),
    );
    expect(find.text('Tu rango'), findsOneWidget);
    expect(find.text('Te faltan 380 reps para Aguerrido'), findsOneWidget);
    expect(find.text('Desde 10,000 reps'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(3));

    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('muscle rank opens the ranks of the selected group', (
    tester,
  ) async {
    await _openProgress(
      tester,
      const AsyncData(TrainingProgress(0, 0)),
      textScale: 1.6,
    );
    await _tapRanks(tester, global: false);

    expect(find.text('Rangos de piernas'), findsOneWidget);
    expect(
      _inSheet(find.byType(RankEmblem)),
      findsNWidgets(muscleRanks.length),
    );
    expect(find.text('Te falta 1 rep para Bronce'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no rank is marked while progress is unavailable', (
    tester,
  ) async {
    await _openProgress(
      tester,
      AsyncError(Exception('sin datos'), StackTrace.empty),
    );
    await _tapRanks(tester, global: true);
    expect(
      _inSheet(find.byType(RankEmblem)),
      findsNWidgets(globalRanks.length),
    );
    expect(find.text('Tu rango'), findsNothing);
  });

  testWidgets('another member\'s map does not open ranks', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: MuscleMapCard(legReps: 3)),
        ),
      ),
    );
    expect(find.text('Ver todos los rangos'), findsNothing);
  });

  testWidgets('the light rests between passes and stops when covered', (
    tester,
  ) async {
    Widget app({bool reduced = false}) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: const Scaffold(
        body: SingleChildScrollView(child: MuscleMapCard(legReps: 1200)),
      ),
    );
    Future<bool> movesAfterRest() async {
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 100));
      return tester.hasRunningAnimations;
    }

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    expect(await movesAfterRest(), isTrue);
    await tester.pumpAndSettle();
    expect(await movesAfterRest(), isTrue);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, _, _) => const SizedBox(),
      ),
    );
    await tester.pumpAndSettle();
    expect(await movesAfterRest(), isFalse);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(await movesAfterRest(), isTrue);

    await tester.pumpWidget(app(reduced: true));
    await tester.pumpAndSettle();
    expect(await movesAfterRest(), isFalse);
  });
}
