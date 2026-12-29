import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/domain/models/posture_readiness.dart';
import 'package:rivalfit/features/exercise/domain/models/training_observation.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/domain/services/core_counter.dart';
import 'package:rivalfit/features/exercise/domain/services/pose_tracking.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_session_controller.dart';

void main() {
  CoreObservation crunch(int ms, double tilt, {int side = 0}) =>
      CoreObservation(
        timestamp: Duration(milliseconds: ms),
        readiness: const PostureReadiness(true, true, ''),
        side: side,
        aligned: true,
        torsoTilt: tilt,
        torsoLength: .2,
        hipHeight: .6,
        kneeAngle: 78,
      );

  int countReps(CoreCounter counter, Iterable<CoreObservation> samples) =>
      samples.where(counter.observe).length;

  test('crunch counts a complete lift and return once', () {
    final counter = CoreCounter(plank: false)..arm(crunch(0, 4));
    expect(counter.observe(crunch(200, 17)), isFalse);
    expect(counter.observe(crunch(350, 27)), isFalse);
    expect(counter.observe(crunch(500, 29)), isFalse);
    expect(counter.observe(crunch(740, 5)), isTrue);
    expect(counter.observe(crunch(900, 4)), isFalse);
  });

  test('a long series of crunches does not raise the base', () {
    final counter = CoreCounter(plank: false)..arm(crunch(0, 4));
    var ms = 0;
    // The first sample of each return is still well above the floor.
    const rep = [9.0, 16.0, 23.0, 26.0, 23.0, 16.0, 11.0, 6.0, 4.0];
    final samples = [
      for (var i = 0; i < 20; i++)
        for (final tilt in rep) crunch(ms += 150, tilt),
    ];
    expect(countReps(counter, samples), 20);
  });

  test('a full sit-up counts once on its way down', () {
    final counter = CoreCounter(plank: false)..arm(crunch(0, 4));
    var ms = 0;
    final samples = [
      for (final tilt in [20.0, 45.0, 70.0, 80.0, 70.0, 45.0, 28.0, 24.0])
        crunch(ms += 150, tilt),
      for (final tilt in [20.0, 16.0, 10.0, 4.0]) crunch(ms += 150, tilt),
    ];
    expect(countReps(counter, samples), 1);
  });

  test('a crunch survives a short bad gap but not a long one', () {
    for (final (gap, reps) in [(500, 1), (700, 0)]) {
      final counter = CoreCounter(plank: false)..arm(crunch(0, 4));
      counter
        ..observe(crunch(200, 17))
        ..observe(crunch(350, 27))
        ..observe(crunch(500, 29))
        ..interruptStability();
      expect(countReps(counter, [crunch(500 + gap, 5)]), reps);
    }
  });

  test('a partial lift or camera-side change cannot complete a crunch', () {
    final counter = CoreCounter(plank: false)..arm(crunch(0, 4));
    expect(counter.observe(crunch(300, 18)), isFalse);
    expect(counter.observe(crunch(450, 18)), isFalse);
    expect(counter.observe(crunch(900, 4)), isFalse);
    expect(counter.observe(crunch(1150, 30)), isFalse);
    expect(counter.observe(crunch(1300, 30)), isFalse);
    expect(counter.observe(crunch(1750, 5, side: 1)), isFalse);
  });

  test('plank requires aligned legs and an elbow under the shoulder', () {
    final gate = CorePoseGate();
    CoreObservation pose(int ms, {double hip = .54, double elbowX = .26}) =>
        gate.evaluate(
          left: [
            const BodyPoint(.25, .48, .99),
            BodyPoint(.46, hip, .99),
            const BodyPoint(.63, .59, .99),
            const BodyPoint(.79, .64, .99),
            BodyPoint(elbowX, .64, .99),
          ],
          right: const [],
          timestamp: Duration(milliseconds: ms),
          aspectRatio: 1,
          plank: true,
        );
    expect(pose(0).readiness.initialPostureReady, isFalse);
    expect(pose(550).readiness.initialPostureReady, isTrue);
    // One misread hip is ignored; a sustained one is not.
    expect(pose(650, hip: .40).aligned, isTrue);
    expect(pose(750, hip: .40).aligned, isFalse);
    expect(pose(850).aligned, isFalse);
    expect(pose(950).aligned, isTrue);
    pose(1050, elbowX: .6);
    final misplacedElbow = pose(1150, elbowX: .6);
    expect(misplacedElbow.aligned, isFalse);
    expect(
      misplacedElbow.readiness.instruction,
      'Coloca los codos debajo de los hombros.',
    );
  });

  test('plank keeps a posture it would not accept to start', () {
    List<BodyPoint> body(double hip) => [
      const BodyPoint(.25, .48, .99),
      BodyPoint(.46, hip, .99),
      const BodyPoint(.63, .59, .99),
      const BodyPoint(.79, .64, .99),
      const BodyPoint(.26, .64, .99),
    ];
    CoreObservation evaluate(CorePoseGate gate, int ms, double hip) =>
        gate.evaluate(
          left: body(hip),
          right: const [],
          timestamp: Duration(milliseconds: ms),
          aspectRatio: 1,
          plank: true,
        );
    // Hip slightly sagging: about 150 degrees, torso at 34.
    const sagging = .62;
    expect(evaluate(CorePoseGate(), 0, sagging).aligned, isFalse);
    final gate = CorePoseGate();
    evaluate(gate, 0, .54);
    for (var ms = 100; ms <= 400; ms += 100) {
      expect(evaluate(gate, ms, sagging).aligned, isTrue);
    }
  });

  test('plank time bridges short gaps only once the posture is back', () {
    Duration ms(int value) => Duration(milliseconds: value);
    final timer = PlankHoldTimer()..addValid(Duration.zero);
    timer.addValid(ms(400));
    expect(timer.total, ms(400));
    timer.addValid(ms(1600));
    expect(timer.total, ms(1600), reason: 'first long gap');
    timer.addValid(ms(2600));
    expect(timer.total, ms(1600), reason: 'second long gap within 5 s');
    for (var t = 3000; t <= 6600; t += 400) {
      timer.addValid(ms(t));
    }
    expect(timer.total, ms(5600));
    timer.addValid(ms(7801));
    expect(timer.total, ms(5600), reason: 'gap over 1.2 s');
    timer.addValid(ms(8801));
    expect(timer.total, ms(6600), reason: '5 s after the last long gap');
  });

  test(
    'plank stays active through 1.2 s and other movements through 0.7 s',
    () {
      CoreObservation sample(int ms, {bool aligned = true}) => CoreObservation(
        timestamp: Duration(milliseconds: ms),
        readiness: PostureReadiness(true, aligned, ''),
        side: 0,
        aligned: aligned,
        torsoLength: .2,
      );
      for (final (movement, limit) in [
        (TrainingMovement.plank, 1200),
        (TrainingMovement.crunch, 700),
      ]) {
        final session = TrainingSessionController(movement: movement);
        addTearDown(session.dispose);
        session.processObservation(sample(0));
        session.start();
        session.processObservation(sample(limit, aligned: false));
        expect(session.phase, TrainingPhase.active);
        session.processObservation(sample(limit + 1, aligned: false));
        expect(session.phase, TrainingPhase.recovering);
      }
    },
  );

  test('the countdown posture tolerates 400 ms, except for squats', () {
    TrainingSessionController prepared(TrainingMovement movement) {
      final session = TrainingSessionController(movement: movement);
      addTearDown(session.dispose);
      return session;
    }

    final crunches = prepared(TrainingMovement.crunch)
      ..processObservation(crunch(0, 4));
    TrainingObservation lost(int ms) => TrainingObservation(
      timestamp: Duration(milliseconds: ms),
      readiness: const PostureReadiness(false, false, ''),
    );
    crunches.processObservation(lost(400));
    expect(crunches.postureReady, isTrue);
    crunches.processObservation(lost(401));
    expect(crunches.postureReady, isFalse);

    final squats = prepared(TrainingMovement.squat)..updatePosture(ready: true);
    squats.processObservation(lost(100));
    expect(squats.postureReady, isFalse);
  });

  group('visible side', () {
    List<BodyPoint> side(double confidence, [double z = 0]) => [
      for (var i = 0; i < 4; i++) BodyPoint(.5, .5, confidence, z),
    ];
    BodySideSelector selector() => BodySideSelector(const [
      upperBodyConfidence,
      lowerBodyConfidence,
      lowerBodyConfidence,
      lowerBodyConfidence,
    ]);
    int? select(
      BodySideSelector selector,
      int ms,
      List<BodyPoint> left,
      List<BodyPoint> right, {
      bool locked = false,
    }) => selector.select(
      left: left,
      right: right,
      timestamp: Duration(milliseconds: ms),
      locked: locked,
    );

    test('prefers confidence and breaks near ties with depth', () {
      expect(select(selector(), 0, side(.7, -1), side(.9)), 1);
      expect(select(selector(), 0, side(.9), side(.88, -.2)), 1);
      expect(select(selector(), 0, side(.9, -.2), side(.92)), 0);
    });

    test('switches after 500 ms, never during a rep', () {
      final sides = selector();
      expect(select(sides, 0, side(.9), side(.7)), 0);
      expect(select(sides, 100, side(.7), side(.9)), 0);
      expect(select(sides, 500, side(.7), side(.9)), 0);
      expect(select(sides, 600, side(.7), side(.9)), 1);
      for (var ms = 700; ms <= 2000; ms += 100) {
        expect(select(sides, ms, side(.9), side(.7), locked: true), 1);
      }
      expect(select(sides, 2100, side(.9), side(.7)), 1);
      expect(select(sides, 2600, side(.9), side(.7)), 0);
    });

    test('keeps a landmark that is no longer good enough to start', () {
      expect(select(selector(), 0, side(.45), const []), isNull);
      final sides = selector();
      expect(select(sides, 0, side(.6), const []), 0);
      expect(select(sides, 100, side(.45), const []), 0);
      expect(select(sides, 200, side(.3), const []), isNull);
    });
  });

  test('personal results retain their units without league eligibility', () {
    TrainingSessionResult roundTrip(
      String exercise,
      TrainingSource source, {
      int reps = 0,
      int steps = 0,
      Duration hold = Duration.zero,
    }) {
      final result = TrainingSessionResult(
        sessionId: 'personal-session',
        exerciseId: exercise,
        rulesVersion: '$exercise-v1',
        source: source,
        startedAtUtc: DateTime.utc(2026),
        endedAtUtc: DateTime.utc(2026, 1, 1, 0, 0, 8),
        activeDuration: const Duration(seconds: 8),
        validReps: reps,
        steps: steps,
        holdDuration: hold,
      );
      return TrainingSessionResult.fromJson(result.toJson());
    }

    final plank = roundTrip(
      'plancha',
      TrainingSource.camera,
      hold: const Duration(seconds: 5),
    );
    final cardio = roundTrip('cardio', TrainingSource.stepSensor, steps: 12);
    final abdominal = roundTrip('abdominales', TrainingSource.camera, reps: 1);
    expect(plank.measurementLabel, '5 s');
    expect(cardio.measurementLabel, '12 pasos');
    expect(abdominal.measurementLabel, '1 repetición');
    for (final result in [plank, cardio, abdominal]) {
      expect(result.eligibleForLocalHistory, isTrue);
      expect(result.eligibleForSubmission, isFalse);
    }
  });
}
