import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/domain/models/posture_readiness.dart';
import 'package:rivalfit/features/exercise/domain/services/pose_log.dart';

void main() {
  test('exports one line per frame and keeps only the latest ones', () {
    final log = PoseLog(movement: 'pushUp');
    expect(log.isEmpty, isTrue);
    for (var i = 0; i <= PoseLog.maximumFrames; i++) {
      log.add(
        timestamp: Duration(milliseconds: i * 90),
        aspectRatio: 2 / 3,
        detection: const Duration(milliseconds: 35),
        landmarks: i.isEven
            ? const {'leftHip': BodyPoint(.123456, -.5, .98765)}
            : const {},
        readiness: const PostureReadiness(true, false, 'Mantén la posición.'),
        repInProgress: false,
      );
    }
    final lines = utf8.decode(log.export()).split('\n').map(jsonDecode);
    expect(lines.first, {
      'log': 1,
      'movement': 'pushUp',
      'frames': PoseLog.maximumFrames,
    });
    expect(lines, hasLength(PoseLog.maximumFrames + 1));
    expect(lines.elementAt(1), containsPair('t', 90));
    expect(lines.elementAt(1), containsPair('p', isEmpty));
    expect(lines.last, {
      't': PoseLog.maximumFrames * 90,
      'ms': 35,
      'a': .6667,
      'ready': false,
      'rep': false,
      'hint': 'Mantén la posición.',
      'p': {
        'leftHip': [.1235, -.5, .9877],
      },
    });
  });
}
