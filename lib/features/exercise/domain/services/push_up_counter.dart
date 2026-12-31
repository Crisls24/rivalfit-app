import 'dart:math' as math;

import '../models/posture_readiness.dart';
import '../models/training_observation.dart';
import 'pose_tracking.dart';

enum PushUpSide { left, right }

enum PushUpPhase { waitingForTop, extended, lowering, bottom }

/// Initial projected thresholds. Calibrate with recordings from a real phone.
///
/// The hands do not move and neither does the phone, so the height of the
/// shoulder over the hand is compared with itself at the top of the rep. That
/// works from the side, in diagonal and with the head towards the phone. The
/// projected elbow depends on the camera angle and only confirms a bend.
abstract final class PushUpRules {
  static const extendedAngle = 140.0;
  static const minElbowBend = 8.0;

  /// Shoulder to knee in the image, as a fraction of its height.
  static const minBodyLength = 0.05;

  /// Fractions of the shoulder height with the arms extended.
  static const descentHeight = 0.90;
  static const bottomHeight = 0.78;
  static const topHeight = 0.92;

  /// How far the shoulder itself must come down. Lifting the hands instead
  /// shortens the same distance and does not count.
  static const minShoulderDrop = 0.14;

  /// Weight of the newest sample when the top is corrected.
  static const topCorrection = 0.20;
  static const stability = Duration(milliseconds: 80);
  static const startStability = Duration(milliseconds: 350);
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
    this.wristY = 0,
    this.rearmReady = false,
  });

  final PushUpSide? side;
  final double elbowAngle;

  /// Shoulder over the hand, as a fraction of the image height.
  final double shoulderHeight;

  /// Vertical position of the hand, from the top of the image.
  final double wristY;
  final bool aligned;

  /// Arms extended long enough to resume a series that already started.
  final bool rearmReady;
}

/// Landmarks are shoulder, elbow, wrist, hip, knee and ankle, in that order.
/// The best visible side is measured, as the median of three frames. The ankle
/// is optional: in a small room the feet often do not fit.
class PushUpPoseGate {
  final _sides = BodySideSelector(const [
    upperBodyLandmark,
    upperBodyLandmark,
    upperBodyLandmark,
    lowerBodyLandmark,
    lowerBodyLandmark,
    ankleLandmark,
  ]);
  final _stable = StablePosture();
  final _length = MedianFilter();
  final _hipDrop = MedianFilter();
  final _wrist = MedianFilter();
  final _line = BodyLine(plank: false);
  final _otherKnee = MedianFilter();
  final _otherLeg = MedianFilter();
  final _hint = SteadyHint();
  final _elbow = MedianFilter();
  final _height = MedianFilter();
  int? _side;
  Duration? _lastMeasured;
  Duration? _lastAligned;
  bool _ankleSeen = false;

  void reset() {
    _sides.reset();
    _restartMeasure();
  }

  void _restartMeasure() {
    for (final filter in [_length, _hipDrop, _wrist, _elbow, _height]) {
      filter.reset();
    }
    _line.reset();
    _otherKnee.reset();
    _otherLeg.reset();
    _stable.reset();
    _side = null;
    _lastMeasured = null;
    _lastAligned = null;
    _ankleSeen = false;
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
          'Deja visibles el hombro, el codo, la mano, la cadera y la rodilla de un lado.',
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
    final [shoulder, elbow, wrist, hip, knee, ankle] = side == 0 ? left : right;
    _ankleSeen = isLandmarkUsable(ankle, ankleLandmark, holding: _ankleSeen);
    final holding =
        _lastAligned != null &&
        timestamp - _lastAligned! <= PoseTrackingRules.repGrace;
    final dx = (shoulder.x - knee.x) * aspectRatio;
    final dy = shoulder.y - knee.y;
    final length = _length.add(timestamp, math.sqrt(dx * dx + dy * dy));
    final armHeight = wrist.y - shoulder.y;
    final lineHint = _line.hint(
      timestamp: timestamp,
      shoulder: shoulder,
      hip: hip,
      knee: knee,
      ankle: _ankleSeen ? ankle : null,
      kneeClearance: (wrist.y - knee.y) / armHeight,
      aspectRatio: aspectRatio,
      holding: holding,
    );
    final otherKneeDown = _otherKneeDown(
      side == 0 ? right : left,
      timestamp,
      aspectRatio,
      holding: holding,
    );
    final elbowAngle = _elbow.add(
      timestamp,
      jointAngle([shoulder, elbow, wrist], aspectRatio),
    );
    final shoulderHeight = _height.add(timestamp, armHeight);
    final wristY = _wrist.add(timestamp, wrist.y);
    final hipDrop = _hipDrop.add(timestamp, (hip.y - shoulder.y) / armHeight);
    final String? alignmentHint;
    if (length < PushUpRules.minBodyLength) {
      alignmentHint =
          'Gira un poco de lado para que se vea el largo de tu cuerpo.';
    } else if (!shoulderHeight.isFinite || shoulderHeight <= 0) {
      alignmentHint = 'Apoya las manos y colócate con los hombros sobre ellas.';
    } else if (otherKneeDown || lineHint != null) {
      alignmentHint = otherKneeDown ? BodyLineRules.raiseKnees : lineHint;
    } else if (hipDrop >
        (holding
            ? PoseTrackingRules.holdHipDrop
            : PoseTrackingRules.enterHipDrop)) {
      alignmentHint = 'Alinea hombros, cadera y piernas.';
    } else {
      alignmentHint = null;
    }
    final aligned = alignmentHint == null;
    if (aligned) _lastAligned = timestamp;
    final extended = elbowAngle >= PushUpRules.extendedAngle;
    final held = _stable.update(timestamp, good: aligned && extended);
    final ready = held != null && held >= PushUpRules.startStability;
    return PushUpObservation(
      timestamp: timestamp,
      readiness: PostureReadiness(
        true,
        ready,
        _hint.update(timestamp, alignmentHint) ??
            (ready
                ? 'Postura lista'
                : extended
                ? 'Mantén la posición un momento.'
                : 'Extiende los brazos para empezar.'),
      ),
      side: side == 0 ? PushUpSide.left : PushUpSide.right,
      elbowAngle: elbowAngle,
      shoulderHeight: shoulderHeight,
      wristY: wristY,
      aligned: aligned,
      rearmReady: held != null && held >= PoseTrackingRules.rearmStability,
    );
  }

  /// False when the other leg cannot be seen well enough to judge it.
  bool _otherKneeDown(
    List<BodyPoint> points,
    Duration timestamp,
    double aspectRatio, {
    required bool holding,
  }) {
    if (points.length != 6 ||
        !points
            .skip(3)
            .every((p) => isLandmarkUsable(p, ankleLandmark, holding: false))) {
      return false;
    }
    final [_, _, _, hip, knee, ankle] = points;
    final low = _otherKnee.add(
      timestamp,
      lineBend(points[0], knee, ankle, aspectRatio),
    );
    final bend = _otherLeg.add(
      timestamp,
      lineBend(hip, knee, ankle, aspectRatio),
    );
    return low < -BodyLineRules.otherKneeLow &&
        bend <
            -(holding
                ? BodyLineRules.holdOtherKnee
                : BodyLineRules.enterOtherKnee);
  }
}

class PushUpCounter implements TrainingRepCounter {
  PushUpPhase _phase = PushUpPhase.waitingForTop;
  PushUpSide? _side;
  Duration? _lastSample;
  Duration? _cycleStarted;
  Duration? _stableSince;
  double? _topHeight;
  double _topWrist = 0;
  double _topElbow = 180;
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
  bool get missedRep => _phase == PushUpPhase.extended && _shortRep;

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
    _topWrist = sample.wristY;
    _topElbow = sample.elbowAngle;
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
    final top = _topHeight!;
    final height = sample.shoulderHeight / top;
    final shoulderDrop =
        ((sample.wristY - sample.shoulderHeight) - (_topWrist - top)) / top;
    final atTop = height >= PushUpRules.topHeight;
    final atBottom =
        height <= PushUpRules.bottomHeight &&
        shoulderDrop >= PushUpRules.minShoulderDrop &&
        sample.elbowAngle <= _topElbow - PushUpRules.minElbowBend;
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
          double correct(double previous, double latest) =>
              previous + (latest - previous) * PushUpRules.topCorrection;
          _topHeight = correct(top, sample.shoulderHeight);
          _topWrist = correct(_topWrist, sample.wristY);
          _topElbow = correct(_topElbow, sample.elbowAngle);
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
