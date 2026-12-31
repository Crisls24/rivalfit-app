import 'dart:math' as math;

import '../models/posture_readiness.dart';
import '../models/training_observation.dart';
import 'pose_tracking.dart';

enum _CrunchPhase { bottom, lifting, top }

enum _CrunchMiss { low, fast }

/// Initial projected thresholds. Calibrate on a real camera view.
abstract final class CrunchRules {
  static const startTilt = 28.0;
  static const liftStart = 8.0;
  static const liftTop = 16.0;
  static const topSamples = 2;

  /// One sample this high is enough: fast reps leave few of them.
  static const clearTop = 22.0;

  /// In a continuous series the shoulders do not rest on the floor, so half of
  /// the way down closes the rep. The next one needs a new rise of [liftStart].
  static const returnLift = 12.0;
  static const returnPeakShare = 0.50;
  static const enterMinKnee = 40.0;
  static const holdMinKnee = 30.0;
  static const enterMaxKnee = 145.0;
  static const holdMaxKnee = 160.0;
  static const maxKneeChange = 40.0;

  /// A real change of position lasts longer. After a slow frame the detector
  /// misplaces the hip and the knees for a moment, and that is only skipped.
  static const moveStability = Duration(milliseconds: 400);

  /// Fractions of the torso length. The feet may rise a little on the way up.
  static const maxHipShift = 0.50;
  static const enterFeetRise = 0.25;
  static const holdFeetRise = 0.60;

  /// Without a visible ankle, bent legs show as knees above the hip.
  static const enterKneeRise = 0.30;
  static const holdKneeRise = 0.15;

  /// Shortest torso expected for the height of the bent knees over the hip.
  static const torsoPerKneeRise = 1.25;
  static const minimumCycle = Duration(milliseconds: 400);
  static const maximumCycle = Duration(seconds: 8);
}

abstract final class PlankRules {
  static const enterKnee = 140.0;
  static const holdKnee = 130.0;

  /// Fractions of the torso length.
  static const enterElbowDrop = 0.20;
  static const holdElbowDrop = 0.12;
  static const enterElbowOffset = 0.90;
  static const holdElbowOffset = 1.10;

  /// Gaps up to [shortGap] always count. Gaps up to [maximumGap] count once
  /// every [longGapInterval], so resting on the floor does not add time.
  static const shortGap = Duration(milliseconds: 400);
  static const maximumGap = PoseTrackingRules.trackingGap;
  static const longGapInterval = Duration(seconds: 5);
}

/// Both movements start from a held posture.
abstract final class CorePoseRules {
  static const startStability = Duration(milliseconds: 300);

  /// Torso length in the image, as a fraction of its height.
  static const enterTorso = 0.045;
  static const holdTorso = 0.035;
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
    this.rearmReady = false,
  });

  final int side;
  final bool aligned;
  final double torsoTilt;
  final double torsoLength;
  final double hipHeight;

  /// Not a number while the ankle is out of the image.
  final double kneeAngle;

  /// In posture long enough to resume a series that already started.
  final bool rearmReady;
}

/// Landmarks are shoulder, hip, knee and ankle, followed by the elbow for the
/// plank. Angles and lengths are the median of three frames. The ankle is
/// optional: in a small room the feet often do not fit.
class CorePoseGate {
  final _crunchSide = BodySideSelector(const [
    upperBodyLandmark,
    lowerBodyLandmark,
    lowerBodyLandmark,
    ankleLandmark,
  ]);
  final _plankSide = BodySideSelector(const [
    upperBodyLandmark,
    lowerBodyLandmark,
    lowerBodyLandmark,
    ankleLandmark,
    upperBodyLandmark,
  ]);
  final _stable = StablePosture();
  final _resumable = StablePosture();
  final _tilt = MedianFilter();
  final _torso = MedianFilter();
  final _hip = MedianFilter();
  final _ankleDrop = MedianFilter();
  final _kneeRise = MedianFilter();
  final _knee = MedianFilter();
  final _line = BodyLine(plank: true);
  final _hint = SteadyHint();
  final _elbowDrop = MedianFilter();
  final _elbowOffset = MedianFilter();
  final _hipDrop = MedianFilter();
  int? _side;
  Duration? _lastMeasured;
  Duration? _lastAligned;
  bool _ankleSeen = false;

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
      _kneeRise,
      _knee,
      _elbowDrop,
      _elbowOffset,
      _hipDrop,
    ]) {
      filter.reset();
    }
    _line.reset();
    _stable.reset();
    _resumable.reset();
    _side = null;
    _lastMeasured = null;
    _lastAligned = null;
    _ankleSeen = false;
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
      _resumable.update(timestamp, good: false);
      return CoreObservation(
        timestamp: timestamp,
        readiness: PostureReadiness(
          false,
          false,
          plank
              ? 'Deja visibles el hombro, el codo, la cadera y la rodilla de un lado.'
              : 'Deja visibles el hombro, la cadera y la rodilla de un lado.',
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
    final holding =
        _lastAligned != null &&
        timestamp - _lastAligned! <= PoseTrackingRules.repGrace;
    final points = side == 0 ? left : right;
    final shoulder = points[0];
    final hip = points[1];
    final knee = points[2];
    final ankle = points[3];
    _ankleSeen = isLandmarkUsable(ankle, ankleLandmark, holding: _ankleSeen);
    final horizontal = (shoulder.x - hip.x).abs() * aspectRatio;
    final rise = hip.y - shoulder.y;
    final frameTorso = math.sqrt(horizontal * horizontal + rise * rise);
    final torsoLength = _torso.add(timestamp, frameTorso);
    // In diagonal the torso looks shorter and its tilt larger than it is. The
    // height of the knees does not shrink, so it gives the shortest base.
    final reach = plank ? 0.0 : (hip.y - knee.y) * CrunchRules.torsoPerKneeRise;
    final base = math.max(
      horizontal,
      math.sqrt(math.max(0, reach * reach - rise * rise)),
    );
    final tilt = _tilt.add(timestamp, math.atan2(rise, base) * 180 / math.pi);
    final hipHeight = _hip.add(timestamp, hip.y);
    final kneeAngle = _ankleSeen
        ? _knee.add(timestamp, jointAngle([hip, knee, ankle], aspectRatio))
        : double.nan;

    final String? alignmentHint;
    if (torsoLength <
        (holding ? CorePoseRules.holdTorso : CorePoseRules.enterTorso)) {
      alignmentHint =
          'Gira un poco de lado para que se distingan tu hombro y tu cadera.';
    } else if (plank) {
      final elbow = points[4];
      final lineHint = _line.hint(
        timestamp: timestamp,
        shoulder: shoulder,
        hip: hip,
        knee: knee,
        ankle: _ankleSeen ? ankle : null,
        kneeClearance: (elbow.y - knee.y) / (elbow.y - shoulder.y),
        aspectRatio: aspectRatio,
        holding: holding,
      );
      final elbowDrop = _elbowDrop.add(
        timestamp,
        (elbow.y - shoulder.y) / frameTorso,
      );
      final elbowOffset = _elbowOffset.add(
        timestamp,
        (elbow.x - shoulder.x).abs() * aspectRatio / frameTorso,
      );
      alignmentHint = _plankHint(
        holding: holding,
        hipDrop: _hipDrop.add(
          timestamp,
          (hip.y - shoulder.y) / (elbow.y - shoulder.y),
        ),
        lineHint: lineHint,
        elbowDrop: elbowDrop,
        elbowOffset: elbowOffset,
        legsStraight:
            !_ankleSeen ||
            kneeAngle >= (holding ? PlankRules.holdKnee : PlankRules.enterKnee),
      );
    } else {
      final kneeRise = _kneeRise.add(timestamp, (hip.y - knee.y) / frameTorso);
      // Seen from the head or the feet the knee angle is distorted, but the
      // knees still show above the hip.
      var legsBent =
          kneeRise >=
          (holding ? CrunchRules.holdKneeRise : CrunchRules.enterKneeRise);
      if (_ankleSeen) {
        final feetRise = -_ankleDrop.add(
          timestamp,
          (ankle.y - hip.y) / frameTorso,
        );
        final bentAngle =
            kneeAngle >=
                (holding
                    ? CrunchRules.holdMinKnee
                    : CrunchRules.enterMinKnee) &&
            kneeAngle <=
                (holding ? CrunchRules.holdMaxKnee : CrunchRules.enterMaxKnee);
        legsBent =
            (legsBent || bentAngle) &&
            feetRise <=
                (holding
                    ? CrunchRules.holdFeetRise
                    : CrunchRules.enterFeetRise);
      }
      alignmentHint = legsBent
          ? null
          : 'Flexiona las rodillas y mantén los pies apoyados.';
    }
    final aligned = alignmentHint == null;
    if (aligned) _lastAligned = timestamp;
    final starting = aligned && (plank || tilt.abs() <= CrunchRules.startTilt);
    final held = _stable.update(timestamp, good: starting);
    final ready = held != null && held >= CorePoseRules.startStability;
    // After a loss the person is often found again with the torso raised.
    final resumable = _resumable.update(timestamp, good: aligned);
    return CoreObservation(
      timestamp: timestamp,
      readiness: PostureReadiness(
        true,
        ready,
        _hint.update(timestamp, alignmentHint) ??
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
      kneeAngle: kneeAngle,
      rearmReady:
          resumable != null && resumable >= PoseTrackingRules.rearmStability,
    );
  }

  String? _plankHint({
    required bool holding,
    required double hipDrop,
    required String? lineHint,
    required double elbowDrop,
    required double elbowOffset,
    required bool legsStraight,
  }) {
    if (lineHint != null) return lineHint;
    if (!legsStraight) return 'Estira las piernas y apóyate en los pies.';
    if (hipDrop >
        (holding
            ? PoseTrackingRules.holdHipDrop
            : PoseTrackingRules.enterHipDrop)) {
      return 'Alinea hombros, cadera y piernas.';
    }
    if (elbowDrop <
            (holding ? PlankRules.holdElbowDrop : PlankRules.enterElbowDrop) ||
        elbowOffset >=
            (holding
                ? PlankRules.holdElbowOffset
                : PlankRules.enterElbowOffset)) {
      return 'Coloca los codos debajo de los hombros.';
    }
    return null;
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
  _CrunchMiss? _miss;
  Duration? _liftStarted;
  Duration? _lastSample;
  Duration? _movedSince;

  bool get repInProgress => _phase != _CrunchPhase.bottom;

  @override
  Enum get phase => _phase;

  @override
  String get instruction => plank
      ? 'Mantén el cuerpo alineado'
      : _phase == _CrunchPhase.top
      ? 'Baja los hombros con control'
      : _phase == _CrunchPhase.bottom && _miss == _CrunchMiss.low
      ? 'En la siguiente, eleva más los hombros.'
      : _phase == _CrunchPhase.bottom && _miss == _CrunchMiss.fast
      ? 'En la siguiente, hazlo más despacio.'
      : 'Eleva los hombros';

  @override
  bool get missedRep => _phase == _CrunchPhase.bottom && _miss != null;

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
        (_liftStarted != null &&
            now - _liftStarted! > CrunchRules.maximumCycle)) {
      // At any height: the base follows the torso down before the next rep.
      arm(observation);
      return false;
    }
    final moved =
        (base.hipHeight - observation.hipHeight).abs() >
            base.torsoLength * CrunchRules.maxHipShift ||
        // False while either ankle was hidden and the angle is not a number.
        (base.kneeAngle - observation.kneeAngle).abs() >
            CrunchRules.maxKneeChange;
    if (moved) {
      final since = _movedSince ??= now;
      if (now - since >= CrunchRules.moveStability) {
        arm(observation);
      } else {
        interruptStability();
      }
      return false;
    }
    _movedSince = null;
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
      if (_topSamples >= CrunchRules.topSamples ||
          lift >= CrunchRules.clearTop) {
        _phase = _CrunchPhase.top;
      }
    }
    final counts = _phase == _CrunchPhase.top;
    final returned = counts
        ? lift <=
              math.max(
                CrunchRules.returnLift,
                _peakLift * CrunchRules.returnPeakShare,
              )
        : tilt - _floorTilt < CrunchRules.liftStart / 2;
    if (!returned) return false;
    // Moving with the torso always up is not a rep.
    final lowered = _baseTilt <= CrunchRules.startTilt;
    final completed =
        counts && lowered && now - _liftStarted! >= CrunchRules.minimumCycle;
    _miss = completed || !lowered
        ? null
        : counts
        ? _CrunchMiss.fast
        : _CrunchMiss.low;
    // The body may slide along the floor between reps; the tilt may not rise.
    // Only a full rep updates it: a misread frame may look like a short lift.
    if (counts) _base = observation;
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
    _miss = null;
    _liftStarted = null;
    _lastSample = null;
    _movedSince = null;
  }
}
