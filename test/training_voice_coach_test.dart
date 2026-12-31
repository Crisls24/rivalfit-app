import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/domain/models/posture_readiness.dart';
import 'package:rivalfit/features/exercise/domain/models/squat_observation.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/domain/services/core_counter.dart';
import 'package:rivalfit/features/exercise/domain/services/push_up_counter.dart';
import 'package:rivalfit/features/exercise/domain/services/training_voice_coach.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_session_controller.dart';

/// Each sentence takes two seconds, like a real voice.
class _Voice {
  _Voice(this.tester) {
    final start = tester.binding.clock.now();
    coach = TrainingVoiceCoach(
      speak: (text) {
        expectSync(_playing?.isCompleted ?? true, isTrue, reason: 'overlap');
        spoken.add(text);
        final playing = _playing = Completer<void>();
        Timer(const Duration(seconds: 2), () {
          if (!playing.isCompleted) playing.complete();
        });
        return playing.future;
      },
      stop: () async {
        stops++;
        if (_playing?.isCompleted == false) _playing!.complete();
      },
      elapsed: () => tester.binding.clock.now().difference(start),
    );
  }

  final WidgetTester tester;
  late final TrainingVoiceCoach coach;
  final spoken = <String>[];
  int stops = 0;
  Completer<void>? _playing;

  Future<void> wait(int ms) async {
    for (var i = 0; i < ms; i += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close() async {
    coach.dispose();
    await wait(2100);
  }
}

void main() {
  testWidgets('a correction is spoken once stable and repeats slowly', (
    tester,
  ) async {
    final voice = _Voice(tester);
    voice.coach.update(const VoiceCue.correction('Alinea la cadera.'));
    await voice.wait(500);
    expect(voice.spoken, isEmpty);
    await voice.wait(1000);
    expect(voice.spoken, ['Alinea la cadera.']);
    await voice.wait(7000);
    expect(voice.spoken, hasLength(1));
    await voice.wait(4000);
    expect(voice.spoken, hasLength(2));
    await voice.close();
  });

  testWidgets('a problem of a few frames is not spoken', (tester) async {
    final voice = _Voice(tester);
    for (var i = 0; i < 10; i++) {
      voice.coach.update(const VoiceCue.correction('Alinea la cadera.'));
      await voice.wait(400);
      voice.coach.update(const VoiceCue.guidance('Baja el pecho.'));
      await voice.wait(400);
    }
    expect(voice.spoken, isEmpty);
    await voice.close();
  });

  testWidgets('the steps of a normal rep stay silent, a stuck one does not', (
    tester,
  ) async {
    final voice = _Voice(tester);
    for (var i = 0; i < 6; i++) {
      voice.coach.update(const VoiceCue.guidance('Baja despacio.'));
      await voice.wait(1500);
      voice.coach.update(const VoiceCue.guidance('Vuelve arriba.'));
      await voice.wait(1500);
    }
    expect(voice.spoken, isEmpty);
    await voice.wait(4500);
    expect(voice.spoken, ['Vuelve arriba.']);
    await voice.close();
  });

  testWidgets('a missed rep waits for the voice and is not repeated at once', (
    tester,
  ) async {
    final voice = _Voice(tester);
    voice.coach.announce('Listo.');
    await voice.wait(500);
    voice.coach.announce('Esa no contó.');
    expect(voice.spoken, ['Listo.']);
    await voice.wait(2000);
    expect(voice.spoken, ['Listo.', 'Esa no contó.']);
    await voice.wait(2500);
    voice.coach.announce('Esa no contó.');
    await voice.wait(500);
    expect(voice.spoken, hasLength(2));
    await voice.close();
  });

  testWidgets('silence stops the sentence and drops what was pending', (
    tester,
  ) async {
    final voice = _Voice(tester);
    voice.coach
      ..announce('Listo.')
      ..announce('Esa no contó.')
      ..update(const VoiceCue.correction('Alinea la cadera.'))
      ..silence();
    await voice.wait(5000);
    expect(voice.spoken, ['Listo.']);
    expect(voice.stops, 1);
    await voice.close();
  });

  group('the session tells why a rep did not count', () {
    test('squat without enough depth', () {
      final session = TrainingSessionController();
      addTearDown(session.dispose);
      void frame(int ms, double angle, {bool visible = true}) =>
          session.processObservation(
            SquatObservation(
              timestamp: Duration(milliseconds: ms),
              readiness: PostureReadiness(visible, visible && angle > 160, ''),
              leftKneeAngle: angle,
              rightKneeAngle: angle,
              hipHeight: .5,
            ),
          );
      frame(0, 170);
      session.start();
      expect(session.needsCorrection, isFalse);
      frame(200, 130);
      frame(400, 170);
      expect((session.reps, session.missedReps), (0, 1));
      expect(session.feedback, 'En la siguiente, baja un poco más.');
      frame(600, 130);
      frame(800, 170);
      expect(session.missedReps, 2);
      frame(1000, 0, visible: false);
      expect(session.needsCorrection, isTrue);
    });

    test('push-up without enough depth', () {
      final session = TrainingSessionController(
        movement: TrainingMovement.pushUp,
      );
      addTearDown(session.dispose);
      void frame(int ms, double height, double elbow) =>
          session.processObservation(
            PushUpObservation(
              timestamp: Duration(milliseconds: ms),
              readiness: const PostureReadiness(true, true, ''),
              side: PushUpSide.left,
              elbowAngle: elbow,
              shoulderHeight: height,
              wristY: .8,
              aligned: true,
            ),
          );
      frame(0, .3, 170);
      session.start();
      frame(200, .25, 140);
      frame(400, .3, 170);
      expect((session.reps, session.missedReps), (0, 1));
      expect(session.feedback, 'En la siguiente, baja un poco más.');
    });

    test('crunch too low or too fast', () {
      final session = TrainingSessionController(
        movement: TrainingMovement.crunch,
      );
      addTearDown(session.dispose);
      void frame(int ms, double tilt) => session.processObservation(
        CoreObservation(
          timestamp: Duration(milliseconds: ms),
          readiness: const PostureReadiness(true, true, ''),
          side: 0,
          aligned: true,
          torsoTilt: tilt,
          torsoLength: .2,
          hipHeight: .6,
          kneeAngle: 78,
        ),
      );
      frame(0, 4);
      session.start();
      frame(300, 13);
      frame(600, 4);
      expect((session.reps, session.missedReps), (0, 1));
      expect(session.feedback, 'En la siguiente, eleva más los hombros.');
      frame(900, 28);
      frame(1000, 4);
      expect((session.reps, session.missedReps), (0, 2));
      expect(session.feedback, 'En la siguiente, hazlo más despacio.');
      frame(1300, 28);
      frame(1800, 4);
      expect((session.reps, session.missedReps), (1, 2));
      expect(session.lastRepMissed, isFalse);
    });
  });
}
