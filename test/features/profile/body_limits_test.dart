import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/profile/domain/body_limits.dart';
import 'package:rivalfit/features/profile/presentation/weight_history.dart';
import 'package:rivalfit/features/profile/presentation/widgets/metrics_step.dart';

void main() {
  test('weight and height share one range', () {
    expect(parseWeightEntry('30'), 30);
    expect(parseWeightEntry(' 70,3 '), 70.3);
    expect(parseWeightEntry('300'), 300);
    for (final text in ['', '29,9', '300.1', 'NaN', 'abc']) {
      expect(parseWeightEntry(text), isNull, reason: text);
    }
    expect(BodyLimits.parseHeight('100'), 100);
    expect(BodyLimits.parseHeight('250'), 250);
    expect(BodyLimits.parseHeight('99'), isNull);
    expect(BodyLimits.parseHeight('251'), isNull);
    expect(BodyLimits.optionalWeightError(''), isNull);
    expect(BodyLimits.optionalHeightError('99'), BodyLimits.heightError);
  });

  testWidgets('onboarding keeps what was typed and explains the range', (
    tester,
  ) async {
    final weight = TextEditingController();
    final height = TextEditingController();
    addTearDown(weight.dispose);
    addTearDown(height.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => MetricsStep(
                  weightController: weight,
                  heightController: height,
                  healthAllowed: true,
                  permissionMissing: false,
                  onHealthChanged: (_) {},
                  fitnessLevel: FitnessLevel.beginner,
                  onMeasuresChanged: () => setState(() {}),
                  onFitnessLevelChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField).first;
    await tester.enterText(field, '20');
    await tester.pump();
    expect(find.text(BodyLimits.weightError), findsNothing);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(weight.text, '20');
    expect(find.text(BodyLimits.weightError), findsOneWidget);

    await tester.enterText(field, '70,3');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(weight.text, '70,3');
    expect(find.text(BodyLimits.weightError), findsNothing);
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pumpAndSettle();
    expect(weight.text, '70.8');
  });
}
