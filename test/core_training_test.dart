import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/domain/models/posture_readiness.dart';
import 'package:rivalfit/features/exercise/domain/models/training_observation.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/domain/services/core_counter.dart';
import 'package:rivalfit/features/exercise/domain/services/pose_tracking.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_session_controller.dart';

void main() {
  CoreObservation crunch(
    int ms,
    double tilt, {
    int side = 0,
    double hip = .6,
    double knee = 78,
  }) => CoreObservation(
    timestamp: Duration(milliseconds: ms),
    readiness: const PostureReadiness(true, true, ''),
    side: side,
    aligned: true,
    torsoTilt: tilt,
    torsoLength: .2,
    hipHeight: hip,
    kneeAngle: knee,
  );

  int countReps(CoreCounter counter, Iterable<CoreObservation> samples) =>
      samples.where(counter.observe).length;

  const lying = [
    BodyPoint(.30, .59, .9),
    BodyPoint(.55, .60, .9),
    BodyPoint(.70, .42, .9),
    BodyPoint(.80, .61, .9),
  ];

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

  test('continuous crunches count without lying back completely', () {
    final counter = CoreCounter(plank: false)..arm(crunch(0, 3));
    var ms = 0;
    final samples = [
      for (var i = 0; i < 15; i++)
        for (final tilt in [16.0, 24.0, 29.0, 29.0, 22.0, 14.0, 11.0])
          crunch(ms += 200, tilt),
    ];
    expect(countReps(counter, samples), 15);
  });

  test('staying up or lifting the head a little does not count', () {
    for (final cycle in [
      [24.0, 28.0, 32.0, 28.0],
      [4.0, 8.0, 11.0, 8.0],
    ]) {
      final counter = CoreCounter(plank: false)..arm(crunch(0, 3));
      var ms = 0;
      final samples = [
        for (var i = 0; i < 15; i++)
          for (final tilt in cycle) crunch(ms += 150, tilt),
      ];
      expect(countReps(counter, samples), 0);
    }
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
    for (final (gap, reps) in [(800, 1), (901, 0)]) {
      final counter = CoreCounter(plank: false)..arm(crunch(0, 4));
      counter
        ..observe(crunch(200, 17))
        ..observe(crunch(350, 27))
        ..observe(crunch(500, 29))
        ..interruptStability();
      expect(countReps(counter, [crunch(500 + gap, 5)]), reps);
    }
  });

  test('a crunch survives the misplaced legs that follow a slow frame', () {
    // As recorded on a phone: 0.7 s without a frame, then a false dip and the
    // hip and knees out of place while the torso keeps rising.
    final counter = CoreCounter(plank: false)..arm(crunch(0, 5));
    final samples = [
      crunch(100, 24),
      crunch(790, 32, knee: 57),
      crunch(900, 19, knee: 46, hip: .56),
      crunch(1000, 29, knee: 31, hip: .53),
      crunch(1080, 38, knee: 31, hip: .52),
      crunch(1160, 47, knee: 40),
      crunch(1240, 57, knee: 53),
      crunch(1400, 57, knee: 61),
      crunch(1600, 35, knee: 66),
      crunch(1700, 22, knee: 72),
      crunch(1800, 9),
    ];
    expect(countReps(counter, samples), 1);
  });

  test('a lasting change of position starts over', () {
    final counter = CoreCounter(plank: false)..arm(crunch(0, 5));
    final samples = [
      crunch(100, 24),
      crunch(200, 40),
      for (var ms = 300; ms <= 900; ms += 100) crunch(ms, 40, hip: .4),
      crunch(1000, 9, hip: .4),
      crunch(1100, 5, hip: .4),
    ];
    expect(countReps(counter, samples), 0);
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
    pose(450);
    expect(pose(550).readiness.initialPostureReady, isTrue);
    // One misread hip is ignored; a sustained one is not.
    expect(pose(650, hip: .40).aligned, isTrue);
    expect(pose(750, hip: .40).aligned, isFalse);
    expect(pose(850).aligned, isFalse);
    expect(pose(950).aligned, isTrue);
    for (var ms = 1050; ms <= 1450; ms += 100) {
      pose(ms);
    }
    pose(1550, elbowX: .6);
    final misplacedElbow = pose(1650, elbowX: .6);
    expect(misplacedElbow.aligned, isFalse);
    expect(
      misplacedElbow.readiness.instruction,
      'Coloca los codos debajo de los hombros.',
    );
  });

  test('plank names the part of the body to correct', () {
    String? hint(BodyPoint hip, BodyPoint knee) => CorePoseGate()
        .evaluate(
          left: [
            const BodyPoint(.20, .50, .99),
            hip,
            knee,
            const BodyPoint(.80, .62, .99),
            const BodyPoint(.20, .64, .99),
          ],
          right: const [],
          timestamp: Duration.zero,
          aspectRatio: 1,
          plank: true,
        )
        .readiness
        .instruction;
    const knee = BodyPoint(.61, .582, .99);
    expect(
      hint(const BodyPoint(.42, .544, .99), knee),
      'Mantén la posición un momento.',
    );
    expect(hint(const BodyPoint(.42, .42, .99), knee), 'Baja la cadera.');
    expect(
      hint(const BodyPoint(.42, .64, .99), const BodyPoint(.61, .62, .99)),
      'Sube la cadera.',
    );
    expect(
      hint(const BodyPoint(.40, .58, .99), const BodyPoint(.58, .65, .99)),
      'Levanta las rodillas del piso.',
    );
  });

  test('a correction does not alternate with another one', () {
    final steady = SteadyHint();
    String? at(int ms, String? hint) =>
        steady.update(Duration(milliseconds: ms), hint);
    for (var ms = 0; ms < 3000; ms += 200) {
      expect(at(ms, ms % 400 == 0 ? 'Sube' : 'Levanta'), 'Sube');
    }
    // A good posture is known at once, and a lasting problem replaces it.
    expect(at(3000, null), isNull);
    expect(at(3100, 'Levanta'), 'Sube');
    expect(at(3500, 'Levanta'), 'Sube');
    expect(at(3900, 'Levanta'), 'Levanta');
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
    // Hip slightly sagging.
    const sagging = .59;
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

  test('floor movements stay active through 1.2 s without a usable frame', () {
    CoreObservation sample(int ms, {bool aligned = true}) => CoreObservation(
      timestamp: Duration(milliseconds: ms),
      readiness: PostureReadiness(true, aligned, ''),
      side: 0,
      aligned: aligned,
      torsoLength: .2,
    );
    for (final movement in [TrainingMovement.plank, TrainingMovement.crunch]) {
      final session = TrainingSessionController(movement: movement);
      addTearDown(session.dispose);
      session.processObservation(sample(0));
      session.start();
      session.processObservation(sample(1200, aligned: false));
      expect(session.phase, TrainingPhase.active);
      session.processObservation(sample(1201, aligned: false));
      expect(session.phase, TrainingPhase.recovering);
    }
  });

  test('a crunch series resumes after 200 ms lying down again', () {
    final gate = CorePoseGate();
    final session = TrainingSessionController(
      movement: TrainingMovement.crunch,
    );
    addTearDown(session.dispose);
    void feed(int ms, {bool visible = true}) => session.processObservation(
      gate.evaluate(
        left: visible ? lying : const [],
        right: const [],
        timestamp: Duration(milliseconds: ms),
        aspectRatio: 1,
        plank: false,
      ),
    );
    for (var ms = 0; ms <= 300; ms += 100) {
      feed(ms);
    }
    session.start();
    expect(session.phase, TrainingPhase.active);
    feed(1600, visible: false);
    expect(session.phase, TrainingPhase.recovering);
    feed(1700);
    feed(1800);
    expect(session.phase, TrainingPhase.recovering);
    feed(1900);
    expect(session.phase, TrainingPhase.active);
  });

  test('a crunch series resumes with the torso raised', () {
    final gate = CorePoseGate();
    final session = TrainingSessionController(
      movement: TrainingMovement.crunch,
    );
    addTearDown(session.dispose);
    var ms = 0;
    void feed(double? shoulderY) => session.processObservation(
      gate.evaluate(
        left: shoulderY == null
            ? const []
            : [BodyPoint(.34, shoulderY, .9), ...lying.skip(1)],
        right: const [],
        timestamp: Duration(milliseconds: ms += 100),
        aspectRatio: 1,
        plank: false,
      ),
    );
    for (var i = 0; i < 5; i++) {
      feed(.59);
    }
    session.start();
    for (var i = 0; i < 14; i++) {
      feed(null);
    }
    expect(session.phase, TrainingPhase.recovering);
    for (var i = 0; i < 3; i++) {
      feed(.42);
    }
    expect(session.phase, TrainingPhase.active);
    void repeat(List<double> heights) {
      for (final y in heights) {
        feed(y);
      }
    }

    // Moving without lowering the torso does not count.
    for (var i = 0; i < 3; i++) {
      repeat([.42, .39, .35, .33, .33, .36, .40, .42]);
    }
    expect(session.reps, 0);
    repeat([.46, .52, .57, .59]);
    expect(session.reps, 0);
    repeat([.57, .52, .46, .42, .42, .46, .52, .57, .59]);
    expect(session.reps, 1);
  });

  group('crunch in a small room', () {
    CoreObservation observe(CorePoseGate gate, int ms, List<BodyPoint> pose) =>
        gate.evaluate(
          left: pose,
          right: const [],
          timestamp: Duration(milliseconds: ms),
          aspectRatio: 1,
          plank: false,
        );
    const hiddenAnkle = BodyPoint(1.15, .60, .05);

    test('starts without the ankle when the knees are up', () {
      final gate = CorePoseGate();
      final pose = [...lying]..[3] = hiddenAnkle;
      for (var ms = 0; ms < 300; ms += 100) {
        observe(gate, ms, pose);
      }
      final ready = observe(gate, 300, pose);
      expect(ready.readiness.initialPostureReady, isTrue);
      expect(ready.kneeAngle, isNaN);
      final flat = [...pose]..[2] = const BodyPoint(.75, .60, .9);
      expect(observe(CorePoseGate(), 0, flat).aligned, isFalse);
    });

    test('keeps counting while the feet leave the image', () {
      final gate = CorePoseGate();
      var ms = 0;
      observe(gate, ms, lying);
      final counter = CoreCounter(plank: false)
        ..arm(observe(gate, ms += 100, lying));
      var reps = 0;
      for (var rep = 0; rep < 5; rep++) {
        for (final y in [.57, .53, .50, .49, .50, .53, .57, .59, .59]) {
          final sample = observe(gate, ms += 150, [
            BodyPoint(.32, y, .9),
            lying[1],
            lying[2],
            y < .55 ? hiddenAnkle : lying[3],
          ]);
          expect(sample.aligned, isTrue);
          if (counter.observe(sample)) reps++;
        }
      }
      expect(reps, 5);
    });
  });

  test('the countdown posture tolerates 600 ms, except for squats', () {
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
    crunches.processObservation(lost(600));
    expect(crunches.postureReady, isTrue);
    crunches.processObservation(lost(601));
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
      upperBodyLandmark,
      lowerBodyLandmark,
      lowerBodyLandmark,
      lowerBodyLandmark,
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
      expect(select(selector(), 0, side(.35), const []), isNull);
      final sides = selector();
      expect(select(sides, 0, side(.6), const []), 0);
      expect(select(sides, 100, side(.35), const []), 0);
      expect(select(sides, 200, side(.15), const []), isNull);
    });
  });

  test('plank without a visible ankle needs the knees off the floor', () {
    bool aligned(double hipY, double kneeY) => CorePoseGate()
        .evaluate(
          left: [
            const BodyPoint(.35, .48, .9),
            BodyPoint(.60, hipY, .9),
            BodyPoint(.82, kneeY, .9),
            const BodyPoint(1.1, .62, .05),
            const BodyPoint(.36, .64, .9),
          ],
          right: const [],
          timestamp: Duration.zero,
          aspectRatio: 1,
          plank: true,
        )
        .aligned;
    expect(aligned(.52, .56), isTrue);
    expect(aligned(.56, .63), isFalse);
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
