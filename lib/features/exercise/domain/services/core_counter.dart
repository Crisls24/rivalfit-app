import 'dart:math' as math;

import '../models/posture_readiness.dart';
import '../models/training_observation.dart';
import 'pose_tracking.dart';

enum _CrunchPhase { bottom, lifting, top }

/// Initial projected thresholds. Calibrate on a real camera view.
abstract final class CrunchRules {
  static const startTilt = 18.0;
  static const liftStart = 8.0;
  static const liftTop = 16.0;
  static const topSamples = 2;
  static const returnLift = 6.0;
  static const returnPeakShare = 0.35;
  static const minKnee = 40.0;
  static const maxKnee = 145.0;
  static const maxKneeChange = 40.0;

  /// Fraction of the torso length.
  static const maxHipShift = 0.35;
  static const minimumCycle = Duration(milliseconds: 500);
  static const maximumCycle = Duration(seconds: 8);
}

abstract final class PlankRules {
  static const enterBody = 152.0;
  static const holdBody = 145.0;
  static const enterKnee = 145.0;
  static const holdKnee = 135.0;
  static const enterTilt = 30.0;
  static const holdTilt = 35.0;

  /// Fractions of the torso length.
  static const minElbowDrop = 0.25;
  static const maxElbowOffset = 0.80;

  /// Gaps up to [shortGap] always count. Gaps up to [maximumGap] count once
  /// every [longGapInterval], so resting on the floor does not add time.
  static const shortGap = Duration(milliseconds: 400);
  static const maximumGap = Duration(milliseconds: 1200);
  static const longGapInterval = Duration(seconds: 5);
}

class CoreObservation extends TrainingObservation {
  const CoreObservation({
    required super.timestamp,
    required super.readiness,
    required this.side,
    this.aligned = false,
    this.torsoTilt = 0,
    this.torsoLength = 0,
    this.hipHeight = 0,
    this.kneeAngle = 0,
  });

  final int side;
  final bool aligned;
  final double torsoTilt;
  final double torsoLength;
  final double hipHeight;
  final double kneeAngle;
}

/// Landmarks are shoulder, hip, knee and ankle, followed by the elbow for the
/// plank. Angles and lengths are the median of three frames.
class CorePoseGate {
  final _crunchSide = BodySideSelector(const [
    upperBodyConfidence,
    lowerBodyConfidence,
    lowerBodyConfidence,
    lowerBodyConfidence,
  ]);
  final _plankSide = BodySideSelector(const [
    upperBodyConfidence,
    lowerBodyConfidence,
    lowerBodyConfidence,
    lowerBodyConfidence,
    upperBodyConfidence,
  ]);
  final _stable = StablePosture();
  final _tilt = MedianFilter();
  final _torso = MedianFilter();
  final _hip = MedianFilter();
  final _ankleDrop = MedianFilter();
  final _knee = MedianFilter();
  final _body = MedianFilter();
  final _elbowDrop = MedianFilter();
  final _elbowOffset = MedianFilter();
  int? _side;
  Duration? _lastMeasured;
  bool _holding = false;

  void reset() {
    _crunchSide.reset();
    _plankSide.reset();
    _restartMeasure();
  }

  void _restartMeasure() {
    for (final filter in [
      _tilt,
      _torso,
      _hip,
      _ankleDrop,
      _knee,
      _body,
      _elbowDrop,
      _elbowOffset,
    ]) {
      filter.reset();
    }
    _stable.reset();
    _side = null;
    _lastMeasured = null;
    _holding = false;
  }

  CoreObservation evaluate({
    required List<BodyPoint> left,
    required List<BodyPoint> right,
    required Duration timestamp,
    required double aspectRatio,
    required bool plank,
    bool repInProgress = false,
  }) {
    final side = (plank ? _plankSide : _crunchSide).select(
      left: left,
      right: right,
      timestamp: timestamp,
      locked: repInProgress,
    );
    if (side == null) {
      _stable.update(timestamp, good: false);
      return CoreObservation(
        timestamp: timestamp,
        readiness: PostureReadiness(
          false,
          false,
          plank
              ? 'Deja visibles el hombro, el codo, la cadera y el tobillo de un lado.'
              : 'Aléjate hasta que se vean los hombros, las rodillas y los tobillos.',
        ),
        side: -1,
      );
    }
    final last = _lastMeasured;
    if (_side != side ||
        (last != null && timestamp - last > PoseTrackingRules.repGrace)) {
      _restartMeasure();
    }
    _side = side;
    _lastMeasured = timestamp;
    final points = side == 0 ? left : right;
    final shoulder = points[0];
    final hip = points[1];
    final ankle = points[3];
    final horizontal = (shoulder.x - hip.x).abs() * aspectRatio;
    final rise = hip.y - shoulder.y;
    final frameTorso = math.sqrt(horizontal * horizontal + rise * rise);
    final torsoLength = _torso.add(frameTorso);
    final tilt = _tilt.add(math.atan2(rise, horizontal) * 180 / math.pi);
    final knee = _knee.add(jointAngle([hip, points[2], ankle], aspectRatio));
    final hipHeight = _hip.add(hip.y);
    final ankleDrop = _ankleDrop.add(ankle.y - hip.y);

    final String? alignmentHint;
    if (torsoLength < .075) {
      alignmentHint =
          'Gira un poco de lado para que se distingan tu hombro y tu cadera.';
    } else if (plank) {
      final elbow = points[4];
      final body = _body.add(jointAngle([shoulder, hip, ankle], aspectRatio));
      final elbowDrop = _elbowDrop.add((elbow.y - shoulder.y) / frameTorso);
      final elbowOffset = _elbowOffset.add(
        (elbow.x - shoulder.x).abs() * aspectRatio / frameTorso,
      );
      alignmentHint =
          knee < (_holding ? PlankRules.holdKnee : PlankRules.enterKnee)
          ? 'Estira las piernas y apóyate en los pies.'
          : tilt.abs() >
                    (_holding ? PlankRules.holdTilt : PlankRules.enterTilt) ||
                body < (_holding ? PlankRules.holdBody : PlankRules.enterBody)
          ? 'Alinea hombros, cadera y tobillos.'
          : elbowDrop < PlankRules.minElbowDrop ||
                elbowOffset >= PlankRules.maxElbowOffset
          ? 'Coloca los codos debajo de los hombros.'
          : null;
    } else {
      alignmentHint =
          knee < CrunchRules.minKnee ||
              knee > CrunchRules.maxKnee ||
              ankleDrop < -.03
          ? 'Flexiona las rodillas y mantén los pies apoyados.'
          : null;
    }
    final aligned = alignmentHint == null;
    _holding = aligned;
    final starting = aligned && (plank || tilt.abs() <= CrunchRules.startTilt);
    final held = _stable.update(timestamp, good: starting);
    final ready = held != null && held >= const Duration(milliseconds: 500);
    return CoreObservation(
      timestamp: timestamp,
      readiness: PostureReadiness(
        true,
        ready,
        alignmentHint ??
            (ready
                ? 'Postura lista'
                : starting
                ? 'Mantén la posición un momento.'
                : 'Baja los hombros para empezar.'),
      ),
      side: side,
      aligned: aligned,
      torsoTilt: tilt,
      torsoLength: torsoLength,
      hipHeight: hipHeight,
      kneeAngle: knee,
    );
  }
}

/// Adds up valid plank time. A gap is only added once the posture is back.
class PlankHoldTimer {
  Duration _total = Duration.zero;
  Duration? _lastValid;
  Duration? _lastLongGap;

  Duration get total => _total;

  void addValid(Duration timestamp) {
    final last = _lastValid;
    if (last != null) {
      final gap = timestamp - last;
      if (gap <= Duration.zero) return;
      if (gap <= PlankRules.shortGap) {
        _total += gap;
      } else if (gap <= PlankRules.maximumGap) {
        final previous = _lastLongGap;
        if (previous == null ||
            timestamp - previous >= PlankRules.longGapInterval) {
          _total += gap;
          _lastLongGap = timestamp;
        }
      }
    }
    _lastValid = timestamp;
  }

  /// Time stays frozen until the next valid sample.
  void interrupt() => _lastValid = null;

  void reset() {
    _total = Duration.zero;
    _lastValid = null;
    _lastLongGap = null;
  }
}

class CoreCounter implements TrainingRepCounter {
  CoreCounter({required this.plank});

  final bool plank;
  _CrunchPhase _phase = _CrunchPhase.bottom;
  CoreObservation? _base;

  /// Lowest torso tilt seen in this series. It never rises after a rep.
  double _baseTilt = 0;

  /// Lowest tilt since the last rep, so the way down does not start a new one.
  double _floorTilt = 0;
  double _peakLift = 0;
  int _topSamples = 0;
  Duration? _liftStarted;
  Duration? _lastSample;

  bool get repInProgress => _phase != _CrunchPhase.bottom;

  @override
  Enum get phase => _phase;

  @override
  String get instruction => plank
      ? 'Mantén el cuerpo alineado'
      : _phase == _CrunchPhase.top
      ? 'Baja los hombros con control'
      : 'Eleva los hombros';

  @override
  bool isUsable(TrainingObservation observation) =>
      observation is CoreObservation && observation.aligned;

  @override
  void arm(CoreObservation observation) {
    reset();
    _base = observation;
    _baseTilt = observation.torsoTilt;
    _floorTilt = observation.torsoTilt;
    _lastSample = observation.timestamp;
  }

  @override
  bool observe(CoreObservation observation) {
    if (plank) return false;
    if (!isUsable(observation)) {
      interruptStability();
      return false;
    }
    final now = observation.timestamp;
    final last = _lastSample;
    if (last != null && now <= last) return false;
    final base = _base;
    if (base == null ||
        base.side != observation.side ||
        (last != null && now - last > PoseTrackingRules.repGrace) ||
        (base.hipHeight - observation.hipHeight).abs() >
            base.torsoLength * CrunchRules.maxHipShift ||
        (base.kneeAngle - observation.kneeAngle).abs() >
            CrunchRules.maxKneeChange ||
        (_liftStarted != null &&
            now - _liftStarted! > CrunchRules.maximumCycle)) {
      reset();
      if (observation.torsoTilt.abs() <= CrunchRules.startTilt) {
        arm(observation);
      }
      return false;
    }
    _lastSample = now;
    final tilt = observation.torsoTilt;
    if (_phase == _CrunchPhase.bottom) {
      _baseTilt = math.min(_baseTilt, tilt);
      _floorTilt = math.min(_floorTilt, tilt);
      if (tilt - _floorTilt < CrunchRules.liftStart) return false;
      _phase = _CrunchPhase.lifting;
      _liftStarted = now;
      _peakLift = 0;
      _topSamples = 0;
    }
    final lift = tilt - _baseTilt;
    _peakLift = math.max(_peakLift, lift);
    if (_phase == _CrunchPhase.lifting) {
      _topSamples = lift >= CrunchRules.liftTop ? _topSamples + 1 : 0;
      if (_topSamples >= CrunchRules.topSamples) _phase = _CrunchPhase.top;
    }
    final counts = _phase == _CrunchPhase.top;
    final returned =
        lift <=
        (counts
            ? math.max(
                CrunchRules.returnLift,
                _peakLift * CrunchRules.returnPeakShare,
              )
            : CrunchRules.returnLift);
    if (!returned) return false;
    final completed = counts && now - _liftStarted! >= CrunchRules.minimumCycle;
    // The body may slide along the floor between reps; the tilt may not rise.
    _base = observation;
    _phase = _CrunchPhase.bottom;
    _liftStarted = null;
    _floorTilt = tilt;
    _baseTilt = math.min(_baseTilt, tilt);
    return completed;
  }

  @override
  void interruptStability() => _topSamples = 0;

  @override
  void reset() {
    _phase = _CrunchPhase.bottom;
    _base = null;
    _baseTilt = 0;
    _floorTilt = 0;
    _peakLift = 0;
    _topSamples = 0;
    _liftStarted = null;
    _lastSample = null;
  }
}
