import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/posture_readiness.dart';

/// On in debug and profile builds. A release build needs
/// `--dart-define=POSE_LOG=true`.
const poseLogEnabled = bool.fromEnvironment(
  'POSE_LOG',
  defaultValue: !kReleaseMode,
);

/// Landmark numbers of the last minutes, kept in memory to calibrate the
/// detectors with a real phone. It never holds images and is only sent when
/// the person shares it.
class PoseLog {
  PoseLog({required this.movement});

  /// About four minutes at the fastest frame rate.
  static const maximumFrames = 2600;

  final String movement;
  final _frames = ListQueue<String>();

  bool get isEmpty => _frames.isEmpty;

  /// [landmarks] is empty when no person was found in the frame.
  void add({
    required Duration timestamp,
    required double aspectRatio,
    required Duration detection,
    required Map<String, BodyPoint> landmarks,
    required PostureReadiness readiness,
    required bool repInProgress,
  }) {
    if (_frames.length == maximumFrames) _frames.removeFirst();
    double short(double value) => (value * 10000).roundToDouble() / 10000;
    _frames.add(
      jsonEncode({
        't': timestamp.inMilliseconds,
        'ms': detection.inMilliseconds,
        'a': short(aspectRatio),
        'ready': readiness.initialPostureReady,
        'rep': repInProgress,
        'hint': readiness.instruction,
        'p': {
          for (final MapEntry(:key, value: point) in landmarks.entries)
            key: [short(point.x), short(point.y), short(point.confidence)],
        },
      }),
    );
  }

  /// One JSON object per line; the first one describes the recording.
  Uint8List export() => utf8.encode(
    [
      jsonEncode({'log': 1, 'movement': movement, 'frames': _frames.length}),
      ..._frames,
    ].join('\n'),
  );
}
