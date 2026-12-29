import 'dart:math' as math;

import '../models/posture_readiness.dart';
import '../models/training_observation.dart';
import 'pose_tracking.dart';

enum PushUpSide { left, right }

enum PushUpPhase { waitingForTop, extended, lowering, bottom }

/// Initial projected thresholds. Calibrate on a real camera view.
///
/// Shoulder height barely changes with the camera angle, while the projected
/// elbow looks more open from a diagonal. Height therefore decides the depth
/// and the elbow only confirms that the arms bent.
abstract final class PushUpRules {
  static const enterBody = 150.0;
  static const holdBody = 145.0;
  static const extendedAngle = 145.0;
  static const bottomAngle = 140.0;

  /// Fractions of the shoulder height with the arms extended.
  static const descentHeight = 0.90;
  static const bottomHeight = 0.78;
  static const topHeight = 0.88;

  /// Weight of the newest sample when the top height is corrected.
  static const topHeightCorrection = 0.20;
  static const stability = Duration(milliseconds: 80);
  static const startStability = Duration(milliseconds: 700);
  static const rearmStability = Duration(milliseconds: 200);
  static const minimumCycle = Duration(milliseconds: 700);
  static const maximumCycle = Duration(seconds: 10);
}

class PushUpObservation extends TrainingObservation {
  const PushUpObservation({
    required super.timestamp,
    required super.readiness,
    required this.side,
    required this.elbowAngle,
    required this.shoulderHeight,
    required this.aligned,
    this.rearmReady = false,
  });

  final PushUpSide? side;
  final double elbowAngle;
  final double shoulderHeight;
  final bool aligned;

  /// Arms extended long enough to resume a series that already started.
  final bool rearmReady;
}

/// Landmarks are shoulder, elbow, wrist, hip and ankle, in that order. The
/// best visible side is measured, as the median of three frames.
class PushUpPoseGate {
  final _sides = BodySideSelector(const [
    upperBodyConfidence,
    upperBodyConfidence,
    upperBodyConfidence,
    lowerBodyConfidence,
    lowerBodyConfidence,
  ]);
  final _stable = StablePosture();
  final _horizontal = MedianFilter();
  final _vertical = MedianFilter();
  final _body = MedianFilter();
  final _elbow = MedianFilter();
  final _height = MedianFilter();
  int? _side;
  Duration? _lastMeasured;
  bool _holding = false;

  void reset() {
    _sides.reset();
    _restartMeasure();
  }

  void _restartMeasure() {
    for (final filter in [_horizontal, _vertical, _body, _elbow, _height]) {
      filter.reset();
    }
    _stable.reset();
    _side = null;
    _lastMeasured = null;
    _holding = false;
  }

  PushUpObservation evaluate({
    required List<BodyPoint> left,
    required List<BodyPoint> right,
    required Duration timestamp,
    required double aspectRatio,
    bool repInProgress = false,
  }) {
    final side = _sides.select(
      left: left,
      right: right,
      timestamp: timestamp,
      locked: repInProgress,
    );
    if (side == null) {
      _stable.update(timestamp, good: false);
      return PushUpObservation(
        timestamp: timestamp,
        readiness: const PostureReadiness(
          false,
          false,
          'Deja visibles el hombro, el codo, la mano, la cadera y el tobillo de un lado.',
        ),
        side: null,
        elbowAngle: double.nan,
        shoulderHeight: double.nan,
        aligned: false,
      );
    }
    final last = _lastMeasured;
    if (_side != side ||
        (last != null && timestamp - last > PoseTrackingRules.repGrace)) {
      _restartMeasure();
    }
    _side = side;
    _lastMeasured = timestamp;
    final [shoulder, elbow, wrist, hip, ankle] = side == 0 ? left : right;
    final frameHorizontal = ((shoulder.x - ankle.x) * aspectRatio).abs();
    final frameVertical = (shoulder.y - ankle.y).abs();
    final length = math.sqrt(
      frameHorizontal * frameHorizontal + frameVertical * frameVertical,
    );
    final horizontal = _horizontal.add(frameHorizontal);
    final vertical = _vertical.add(frameVertical);
    final body = _body.add(jointAngle([shoulder, hip, ankle], aspectRatio));
    final elbowAngle = _elbow.add(
      jointAngle([shoulder, elbow, wrist], aspectRatio),
    );
    final shoulderHeight = _height.add((wrist.y - shoulder.y) / length);
    final alignmentHint = switch (horizontal) {
      < 0.06 => 'Gira un poco de lado para que se vea el largo de tu cuerpo.',
      _
          when vertical > 0.85 * horizontal ||
              body <
                  (_holding ? PushUpRules.holdBody : PushUpRules.enterBody) =>
        'Alinea hombros, cadera y tobillos.',
      _ when !shoulderHeight.isFinite || shoulderHeight <= 0 =>
        'Apoya las manos y colócate con los hombros sobre ellas.',
      _ => null,
    };
    final aligned = alignmentHint == null;
    _holding = aligned;
    final extended = elbowAngle >= PushUpRules.extendedAngle;
    final held = _stable.update(timestamp, good: aligned && extended);
    final ready = held != null && held >= PushUpRules.startStability;
    return PushUpObservation(
      timestamp: timestamp,
      readiness: PostureReadiness(
        true,
        ready,
        alignmentHint ??
            (ready
                ? 'Postura lista'
                : extended
                ? 'Mantén la posición un momento.'
                : 'Extiende los brazos para empezar.'),
      ),
      side: side == 0 ? PushUpSide.left : PushUpSide.right,
      elbowAngle: elbowAngle,
      shoulderHeight: shoulderHeight,
      aligned: aligned,
      rearmReady: held != null && held >= PushUpRules.rearmStability,
    );
  }
}

class PushUpCounter implements TrainingRepCounter {
  PushUpPhase _phase = PushUpPhase.waitingForTop;
  PushUpSide? _side;
  Duration? _lastSample;
  Duration? _cycleStarted;
  Duration? _stableSince;
  double? _topHeight;
  double _lowestHeight = double.infinity;
  bool _shortRep = false;

  bool get repInProgress =>
      _phase == PushUpPhase.lowering || _phase == PushUpPhase.bottom;

  @override
  PushUpPhase get phase => _phase;

  @override
  String get instruction => switch (_phase) {
    PushUpPhase.waitingForTop => 'Extiende los brazos en posición de plancha.',
    PushUpPhase.extended when _shortRep => 'En la siguiente, baja un poco más.',
    PushUpPhase.extended => 'Baja el pecho.',
    PushUpPhase.lowering => 'Completa el descenso.',
    PushUpPhase.bottom => 'Sube y extiende los brazos.',
  };

  @override
  bool isUsable(TrainingObservation sample) =>
      sample is PushUpObservation &&
      sample.readiness.bodyVisible &&
      sample.aligned &&
      sample.side != null &&
      sample.elbowAngle.isFinite &&
      sample.elbowAngle > 0 &&
      sample.elbowAngle <= 180 &&
      sample.shoulderHeight.isFinite &&
      sample.shoulderHeight > 0;

  static bool _canArm(PushUpObservation sample) =>
      sample.readiness.initialPostureReady || sample.rearmReady;

  @override
  void arm(PushUpObservation sample) {
    reset();
    if (!_canArm(sample) || !isUsable(sample)) return;
    _phase = PushUpPhase.extended;
    _side = sample.side;
    _topHeight = sample.shoulderHeight;
    _lastSample = sample.timestamp;
  }

  @override
  void interruptStability() => _stableSince = null;

  @override
  void reset() {
    _phase = PushUpPhase.waitingForTop;
    _side = null;
    _lastSample = null;
    _cycleStarted = null;
    _stableSince = null;
    _topHeight = null;
    _lowestHeight = double.infinity;
    _shortRep = false;
  }

  @override
  bool observe(PushUpObservation sample) {
    final now = sample.timestamp;
    final last = _lastSample;
    if (last != null && now <= last) return false;
    // A bad frame only breaks the stability. The rep survives until the gap
    // between two usable samples exceeds the grace period.
    if (!isUsable(sample)) {
      interruptStability();
      return false;
    }
    if ((last != null && now - last > PoseTrackingRules.repGrace) ||
        (_side != null && _side != sample.side) ||
        (_cycleStarted != null &&
            now - _cycleStarted! > PushUpRules.maximumCycle)) {
      reset();
    }
    _lastSample = now;
    if (_phase == PushUpPhase.waitingForTop) {
      if (_canArm(sample)) arm(sample);
      return false;
    }
    final height = sample.shoulderHeight / _topHeight!;
    final atTop =
        sample.elbowAngle >= PushUpRules.extendedAngle &&
        height >= PushUpRules.topHeight;
    final atBottom =
        sample.elbowAngle <= PushUpRules.bottomAngle &&
        height <= PushUpRules.bottomHeight;
    switch (_phase) {
      case PushUpPhase.waitingForTop:
        return false;
      case PushUpPhase.extended:
        if (height < PushUpRules.descentHeight) {
          _phase = PushUpPhase.lowering;
          _cycleStarted = now;
          _stableSince = atBottom ? now : null;
          _lowestHeight = height;
        } else if (atTop) {
          _topHeight =
              _topHeight! * (1 - PushUpRules.topHeightCorrection) +
              sample.shoulderHeight * PushUpRules.topHeightCorrection;
        }
      case PushUpPhase.lowering:
        _lowestHeight = math.min(_lowestHeight, height);
        if (atTop) {
          _phase = PushUpPhase.extended;
          _cycleStarted = null;
          _stableSince = null;
          // Jitter around the descent threshold is not a short rep.
          _shortRep = _lowestHeight < PushUpRules.topHeight;
        } else if (atBottom) {
          _stableSince ??= now;
          if (now - _stableSince! >= PushUpRules.stability) {
            _phase = PushUpPhase.bottom;
            _stableSince = null;
          }
        } else {
          _stableSince = null;
        }
      case PushUpPhase.bottom:
        if (!atTop) {
          _stableSince = null;
          return false;
        }
        _stableSince ??= now;
        if (now - _stableSince! >= PushUpRules.stability &&
            now - _cycleStarted! >= PushUpRules.minimumCycle) {
          _phase = PushUpPhase.extended;
          _cycleStarted = null;
          _stableSince = null;
          _shortRep = false;
          return true;
        }
    }
    return false;
  }
}
