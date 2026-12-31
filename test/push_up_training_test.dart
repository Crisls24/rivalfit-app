import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/domain/models/posture_readiness.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/domain/services/push_up_counter.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_session_controller.dart';
import 'package:rivalfit/features/home/presentation/training_progress.dart';

PushUpObservation frame(
  int ms,
  double angle,
  double height, {
  bool visible = true,
  bool aligned = true,
  PushUpSide side = PushUpSide.left,
}) => PushUpObservation(
  timestamp: Duration(milliseconds: ms),
  readiness: PostureReadiness(visible, visible && aligned && angle >= 155, ''),
  elbowAngle: angle,
  shoulderHeight: height,
  side: visible ? side : null,
  aligned: aligned,
);

void main() {
  test('a side-on plank needs stable landmarks and arm extension to start', () {
    final gate = PushUpPoseGate();
    const points = [
      BodyPoint(.25, .50, .9),
      BodyPoint(.25, .60, .9),
      BodyPoint(.25, .70, .9),
      BodyPoint(.50, .55, .9),
      BodyPoint(.63, .575, .9),
      BodyPoint(.76, .60, .9),
    ];
    PushUpObservation observe(
      int ms,
      List<BodyPoint> left,
      List<BodyPoint> right,
    ) => gate.evaluate(
      left: left,
      right: right,
      timestamp: Duration(milliseconds: ms),
      aspectRatio: .65,
    );

    expect(observe(0, points, []).readiness.initialPostureReady, isFalse);
    expect(observe(200, points, []).readiness.initialPostureReady, isFalse);
    expect(observe(350, points, points).readiness.initialPostureReady, isTrue);
    // The other arm takes over after 200 ms, with its own stability.
    expect(observe(500, [], points).side, isNull);
    expect(observe(600, [], points).side, isNull);
    expect(observe(700, [], points).side, PushUpSide.right);
    expect(observe(900, [], points).readiness.initialPostureReady, isFalse);
    expect(observe(1050, [], points).readiness.initialPostureReady, isTrue);
    // One misread frame is ignored; a sustained change is not.
    final bent = [...points]..[1] = const BodyPoint(.4, .6, .9);
    expect(observe(1150, [], bent).readiness.initialPostureReady, isTrue);
    expect(observe(1250, [], bent).readiness.initialPostureReady, isFalse);
    final vertical = [...points]
      ..[3] = const BodyPoint(.25, .69, .9)
      ..[4] = const BodyPoint(.25, .79, .9)
      ..[5] = const BodyPoint(.25, .89, .9);
    expect(observe(1350, [], vertical).aligned, isTrue);
    expect(observe(1450, [], vertical).aligned, isFalse);
  });

  group('in a small room', () {
    // The feet do not fit: ML Kit places the ankle outside with low confidence.
    const hiddenAnkle = BodyPoint(1.12, .60, .05);
    const top = [
      BodyPoint(.45, .50, .9),
      BodyPoint(.45, .60, .9),
      BodyPoint(.45, .70, .9),
      BodyPoint(.70, .55, .9),
      BodyPoint(.83, .575, .9),
      hiddenAnkle,
    ];
    PushUpObservation observe(
      PushUpPoseGate gate,
      int ms,
      List<BodyPoint> pose,
    ) => gate.evaluate(
      left: pose,
      right: const [],
      timestamp: Duration(milliseconds: ms),
      aspectRatio: .65,
    );

    test('the knee replaces a hidden ankle', () {
      final gate = PushUpPoseGate();
      observe(gate, 0, top);
      observe(gate, 200, top);
      expect(observe(gate, 400, top).readiness.initialPostureReady, isTrue);
    });

    test('knees on the floor are not accepted without the ankle', () {
      final kneeling = [...top]
        ..[3] = const BodyPoint(.70, .60, .9)
        ..[4] = const BodyPoint(.83, .69, .9);
      final gate = PushUpPoseGate();
      for (var ms = 0; ms <= 1000; ms += 100) {
        final sample = observe(gate, ms, kneeling);
        expect(sample.aligned, isFalse);
        expect(sample.readiness.instruction, 'Levanta las rodillas del piso.');
      }
    });

    test('a hand at the border does not start but keeps the series', () {
      List<BodyPoint> hand(double x) => [...top]..[2] = BodyPoint(x, .70, .15);
      List<BodyPoint> moved(double x) => [
        for (final p in hand(x)) BodyPoint(p.x - .43, p.y, p.confidence),
      ];
      final outside = moved(.40);
      expect(outside[2].x, lessThan(0));
      expect(
        observe(PushUpPoseGate(), 0, outside).readiness.bodyVisible,
        isFalse,
      );
      final gate = PushUpPoseGate();
      final inside = [...moved(.45)]..[2] = const BodyPoint(.02, .70, .4);
      expect(observe(gate, 0, inside).readiness.bodyVisible, isTrue);
      expect(observe(gate, 100, outside).readiness.bodyVisible, isTrue);
      final far = [...outside]..[2] = const BodyPoint(-.12, .70, .15);
      expect(observe(gate, 200, far).readiness.bodyVisible, isFalse);
    });

    test('losing the ankle does not change the measured height', () {
      final gate = PushUpPoseGate();
      final visible = [...top]..[5] = const BodyPoint(.96, .60, .9);
      final before = observe(gate, 0, visible).shoulderHeight;
      for (var ms = 100; ms <= 400; ms += 100) {
        expect(observe(gate, ms, top).shoulderHeight, closeTo(before, 1e-9));
      }
    });
  });

  group('with the whole body in view', () {
    const straight = [
      BodyPoint(.25, .50, .9),
      BodyPoint(.25, .60, .9),
      BodyPoint(.25, .70, .9),
      BodyPoint(.50, .55, .9),
      BodyPoint(.63, .575, .9),
      BodyPoint(.76, .60, .9),
    ];
    PushUpObservation observe(PushUpPoseGate gate, int ms, List<BodyPoint> p) =>
        gate.evaluate(
          left: p,
          right: const [],
          timestamp: Duration(milliseconds: ms),
          aspectRatio: .65,
        );
    List<BodyPoint> lower(double hip, double knee, {double ankle = .60}) =>
        [...straight]
          ..[3] = BodyPoint(.50, hip, .9)
          ..[4] = BodyPoint(.63, knee, .9)
          ..[5] = BodyPoint(.76, ankle, .9);
    final kneeling = lower(.62, .69, ankle: .68);

    test('knees on the floor never start, feet down or raised', () {
      for (final pose in [kneeling, lower(.62, .69, ankle: .50)]) {
        final gate = PushUpPoseGate();
        for (var ms = 0; ms <= 1000; ms += 100) {
          final sample = observe(gate, ms, pose);
          expect(sample.aligned, isFalse);
          expect(
            sample.readiness.instruction,
            'Levanta las rodillas del piso.',
          );
        }
      }
    });

    test('dropping the knees during the series stops being accepted', () {
      final gate = PushUpPoseGate();
      for (var ms = 0; ms <= 500; ms += 100) {
        expect(observe(gate, ms, straight).aligned, isTrue);
      }
      observe(gate, 600, kneeling);
      expect(observe(gate, 700, kneeling).aligned, isFalse);
      expect(observe(gate, 800, kneeling).aligned, isFalse);
    });

    test('one knee on the floor is seen on the other leg', () {
      PushUpObservation both(PushUpPoseGate gate, int ms, List<BodyPoint> r) =>
          gate.evaluate(
            left: straight,
            right: r,
            timestamp: Duration(milliseconds: ms),
            aspectRatio: .65,
            repInProgress: true,
          );
      BodyPoint far(BodyPoint p) => BodyPoint(p.x, p.y, .7);
      final resting = [for (final p in lower(.57, .69, ankle: .62)) far(p)];
      final gate = PushUpPoseGate();
      both(gate, 0, resting);
      final sample = both(gate, 100, resting);
      expect(sample.aligned, isFalse);
      expect(sample.readiness.instruction, 'Levanta las rodillas del piso.');
      // The far leg of a good rep is drawn somewhat bent.
      final noisy = [for (final p in lower(.57, .615)) far(p)];
      final good = PushUpPoseGate();
      both(good, 0, noisy);
      expect(both(good, 100, noisy).aligned, isTrue);
    });

    test('a hip out of the line is told which way to move', () {
      expect(
        observe(PushUpPoseGate(), 0, lower(.62, .60)).readiness.instruction,
        'Sube la cadera.',
      );
      expect(
        observe(PushUpPoseGate(), 0, lower(.42, .52)).readiness.instruction,
        'Baja la cadera.',
      );
    });
  });

  test('a rep does not end until the arms are extended', () {
    final counter = PushUpCounter()..arm(frame(0, 165, .30));
    var ms = 0;
    bool go(double angle, double height) =>
        counter.observe(frame(ms += 200, angle, height));
    for (final (angle, height) in [(120.0, .25), (85.0, .20), (85.0, .20)]) {
      expect(go(angle, height), isFalse);
    }
    expect(go(125, .27), isFalse);
    expect(go(125, .27), isFalse);
    expect(go(160, .295), isFalse);
    expect(go(160, .295), isTrue);
  });

  test('diagonal camera landmarks can start and count a complete rep', () {
    final gate = PushUpPoseGate();
    const points = [
      BodyPoint(.40, .47, .9),
      BodyPoint(.40, .56, .9),
      BodyPoint(.40, .65, .9),
      BodyPoint(.46, .50, .9),
      BodyPoint(.495, .518, .9),
      BodyPoint(.53, .535, .9),
    ];
    const lowered = [
      BodyPoint(.395, .56, .9),
      BodyPoint(.50, .57, .9),
      BodyPoint(.40, .65, .9),
      BodyPoint(.46, .548, .9),
      BodyPoint(.495, .542, .9),
      BodyPoint(.53, .535, .9),
    ];
    PushUpObservation observe(int ms, [List<BodyPoint> pose = points]) =>
        gate.evaluate(
          left: pose,
          right: [],
          timestamp: Duration(milliseconds: ms),
          aspectRatio: .65,
        );

    expect(observe(0).aligned, isTrue);
    observe(350);
    final ready = observe(700);
    expect(ready.readiness.initialPostureReady, isTrue);
    final counter = PushUpCounter()..arm(ready);
    expect(counter.observe(observe(800)), isFalse);
    expect(counter.observe(observe(900, lowered)), isFalse);
    expect(counter.observe(observe(1000, lowered)), isFalse);
    expect(counter.observe(observe(1100, lowered)), isFalse);
    expect(counter.phase, PushUpPhase.bottom);
    expect(counter.observe(observe(1400)), isFalse);
    expect(counter.observe(observe(1600)), isFalse);
    expect(counter.observe(observe(1700)), isTrue);
  });

  group('a steep diagonal, as in a small room,', () {
    List<BodyPoint> pose(List<(double, double)> points) => [
      for (final (x, y) in points) BodyPoint(x, y, .9),
    ];
    // Projected with a perspective camera on the floor: head towards the phone
    // at 60 degrees and feet towards the phone at 40 degrees.
    final views = {
      'head first': (
        top: pose([
          (.597, .221),
          (.514, .407),
          (.492, .594),
          (.433, .403),
          (.328, .495),
          (.266, .558),
        ]),
        bottom: pose([
          (.638, .348),
          (.355, .433),
          (.480, .594),
          (.446, .465),
          (.332, .521),
          (.266, .558),
        ]),
      ),
      'feet first': (
        top: pose([
          (.612, .423),
          (.582, .503),
          (.578, .576),
          (.475, .460),
          (.310, .502),
          (.104, .556),
        ]),
        bottom: pose([
          (.631, .482),
          (.517, .512),
          (.572, .576),
          (.490, .502),
          (.318, .526),
          (.104, .556),
        ]),
      ),
    };

    int countReps(Iterable<List<BodyPoint>> poses, {int interval = 100}) {
      final gate = PushUpPoseGate();
      final counter = PushUpCounter();
      var ms = 0;
      var reps = 0;
      for (final pose in poses) {
        final sample = gate.evaluate(
          left: pose,
          right: const [],
          timestamp: Duration(milliseconds: ms += interval),
          aspectRatio: 2 / 3,
          repInProgress: counter.repInProgress,
        );
        if (counter.observe(sample)) reps++;
      }
      return reps;
    }

    List<BodyPoint> between(
      List<BodyPoint> a,
      List<BodyPoint> b,
      double share,
    ) => [
      for (var i = 0; i < a.length; i++)
        BodyPoint(
          a[i].x + (b[i].x - a[i].x) * share,
          a[i].y + (b[i].y - a[i].y) * share,
          .9,
        ),
    ];

    for (final MapEntry(key: name, value: view) in views.entries) {
      test('$name counts every rep at two camera speeds', () {
        for (final (interval, half) in [(100, 10), (220, 5)]) {
          final poses = [
            for (var i = 0; i < 8; i++) view.top,
            for (var rep = 0; rep < 5; rep++)
              for (var i = 0; i < half * 2; i++)
                between(
                  view.top,
                  view.bottom,
                  i < half ? i / half : 2 - i / half,
                ),
            for (var i = 0; i < 5; i++) view.top,
          ];
          expect(countReps(poses, interval: interval), 5);
        }
      });

      test('$name ignores half reps and lifted hands', () {
        List<BodyPoint> lifted(double share) {
          final drop = (view.bottom[0].y - view.top[0].y) * share;
          return [...view.top]
            ..[1] = view.bottom[1]
            ..[2] = BodyPoint(view.top[2].x, view.top[2].y - drop, .9);
        }

        Iterable<List<BodyPoint>> series(
          List<BodyPoint> Function(double share) pose,
        ) => [
          for (var i = 0; i < 8; i++) view.top,
          for (var rep = 0; rep < 5; rep++)
            for (var i = 0; i < 20; i++) pose(i < 10 ? i / 10 : 2 - i / 10),
        ];
        expect(
          countReps(series((s) => between(view.top, view.bottom, s * .45))),
          0,
        );
        expect(countReps(series(lifted)), 0);
      });
    }
  });

  test('a full push-up counts once and holding the top does not repeat it', () {
    final counter = PushUpCounter()..arm(frame(0, 170, .5));
    expect(counter.observe(frame(150, 135, .43)), isFalse);
    expect(counter.observe(frame(300, 90, .32)), isFalse);
    expect(counter.observe(frame(500, 90, .32)), isFalse);
    expect(counter.observe(frame(700, 170, .5)), isFalse);
    expect(counter.observe(frame(1000, 170, .5)), isTrue);
    expect(counter.observe(frame(1300, 170, .5)), isFalse);
  });

  test('a shallow descent and isolated elbow bend do not count', () {
    for (final bottom in [frame(300, 150, .32), frame(300, 90, .46)]) {
      final counter = PushUpCounter()..arm(frame(0, 170, .5));
      expect(counter.observe(frame(150, 135, .43)), isFalse);
      expect(counter.observe(bottom), isFalse);
      expect(counter.observe(frame(500, 110, .40)), isFalse);
      expect(counter.observe(frame(700, 170, .5)), isFalse);
      expect(counter.observe(frame(1000, 170, .5)), isFalse);
      expect(counter.phase, PushUpPhase.extended);
    }
  });

  test('one bad frame keeps the rep; a long gap or a side switch does not', () {
    PushUpCounter atBottom() {
      final counter = PushUpCounter()..arm(frame(0, 170, .5));
      counter.observe(frame(150, 135, .43));
      counter.observe(frame(300, 90, .32));
      counter.observe(frame(500, 90, .32));
      expect(counter.phase, PushUpPhase.bottom);
      return counter;
    }

    for (final interruption in [
      frame(650, 90, .32, visible: false),
      frame(650, 90, .32, aligned: false),
    ]) {
      final tolerant = atBottom();
      expect(tolerant.observe(interruption), isFalse);
      expect(tolerant.observe(frame(800, 170, .5)), isFalse);
      expect(tolerant.observe(frame(900, 170, .5)), isTrue);

      final interrupted = atBottom();
      expect(interrupted.observe(interruption), isFalse);
      expect(interrupted.observe(frame(1401, 170, .5)), isFalse);
      expect(interrupted.observe(frame(1600, 170, .5)), isFalse);
    }

    final switched = atBottom();
    for (final ms in [650, 800, 1100]) {
      final sample = frame(ms, 170, .5, side: PushUpSide.right);
      expect(switched.observe(sample), isFalse);
    }
  });

  test('a brief alignment error keeps the push-up and a long one voids it', () {
    int repsAfter(List<PushUpObservation> samples) {
      final session = TrainingSessionController(
        movement: TrainingMovement.pushUp,
      );
      addTearDown(session.dispose);
      session.processObservation(frame(0, 170, .5));
      session.start();
      for (final sample in [
        frame(150, 135, .43),
        frame(300, 90, .32),
        frame(500, 90, .32),
        ...samples,
      ]) {
        session.processObservation(sample);
      }
      expect(session.phase, TrainingPhase.active);
      return session.reps;
    }

    expect(
      repsAfter([
        frame(650, 90, .32, aligned: false),
        frame(800, 170, .5),
        frame(1100, 170, .5),
      ]),
      1,
    );
    expect(
      repsAfter([
        for (var ms = 600; ms <= 1400; ms += 100)
          frame(ms, 90, .32, aligned: false),
        frame(1450, 170, .5),
        frame(1600, 170, .5),
      ]),
      0,
    );
  });

  test('a diagonal elbow that never looks closed still counts by depth', () {
    final counter = PushUpCounter()..arm(frame(0, 175, .5));
    expect(counter.observe(frame(200, 150, .43)), isFalse);
    expect(counter.observe(frame(400, 130, .36)), isFalse);
    expect(counter.observe(frame(500, 128, .35)), isFalse);
    expect(counter.phase, PushUpPhase.bottom);
    expect(counter.observe(frame(900, 172, .49)), isFalse);
    expect(counter.observe(frame(1000, 174, .5)), isTrue);
  });

  test('after a reset the series resumes without the initial wait', () {
    final gate = PushUpPoseGate();
    const points = [
      BodyPoint(.25, .50, .9),
      BodyPoint(.25, .60, .9),
      BodyPoint(.25, .70, .9),
      BodyPoint(.50, .55, .9),
      BodyPoint(.63, .575, .9),
      BodyPoint(.76, .60, .9),
    ];
    final counter = PushUpCounter();
    for (var ms = 0; ms <= 200; ms += 100) {
      expect(counter.phase, PushUpPhase.waitingForTop);
      counter.observe(
        gate.evaluate(
          left: points,
          right: const [],
          timestamp: Duration(milliseconds: ms),
          aspectRatio: .65,
        ),
      );
    }
    expect(counter.phase, PushUpPhase.extended);
  });

  test('a visible side switch discards the partial rep and re-arms', () {
    final session = TrainingSessionController(
      movement: TrainingMovement.pushUp,
    );
    addTearDown(session.dispose);
    session.processObservation(frame(0, 170, .5));
    session.start();
    for (final sample in [
      frame(150, 135, .43),
      frame(300, 90, .32),
      frame(500, 90, .32),
      frame(650, 90, .32, side: PushUpSide.right),
      frame(800, 170, .5, side: PushUpSide.right),
      frame(950, 135, .43, side: PushUpSide.right),
      frame(1100, 90, .32, side: PushUpSide.right),
      frame(1300, 90, .32, side: PushUpSide.right),
      frame(1500, 170, .5, side: PushUpSide.right),
      frame(1800, 170, .5, side: PushUpSide.right),
    ]) {
      session.processObservation(sample);
    }
    expect(session.reps, 1);
    expect(session.phase, TrainingPhase.active);
  });

  test('push-up series retains its exercise and only confirmed reps count', () {
    final session = TrainingSessionController(
      movement: TrainingMovement.pushUp,
    );
    addTearDown(session.dispose);
    session.processObservation(frame(0, 170, .5));
    session.start();
    for (final sample in [
      frame(150, 135, .43),
      frame(300, 90, .32),
      frame(500, 90, .32),
      frame(700, 170, .5),
      frame(1000, 170, .5),
    ]) {
      session.processObservation(sample);
    }
    session.finish();
    final result = TrainingSessionResult.fromJson(session.result!.toJson());
    expect(result.exerciseId, 'lagartijas');
    expect(result.rulesVersion, 'lagartijas-v1');
    expect(result.validReps, 1);
    final pending = SavedTrainingSession(
      ownerId: 'athlete',
      result: result,
      state: SavedSessionState.pending,
    );
    expect(TrainingProgress.fromSessions([pending]).chestArmReps, 0);
    final squat = TrainingSessionResult.fromJson({
      ...result.toJson(),
      'session_id': 'squat',
      'exercise_id': TrainingMovement.squat.id,
      'rules_version': TrainingMovement.squat.rulesVersion,
      'valid_reps': 3,
    });
    final progress = TrainingProgress.fromSessions([
      pending,
      pending.withSync(state: SavedSessionState.confirmed),
      SavedTrainingSession(
        ownerId: 'athlete',
        result: squat,
        state: SavedSessionState.confirmed,
      ),
    ]);
    expect(progress.chestArmReps, 1);
    expect(progress.legReps, 3);
    expect(progress.confirmedReps, 4);
    expect(progress.pendingReps, 0);
  });
}
