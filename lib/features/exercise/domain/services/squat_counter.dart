import '../models/squat_observation.dart';
import '../models/training_observation.dart';
import '../models/training_session.dart';

enum SquatPhase { waitingForStart, standing, descending, depthReached }

/// Second way to reach the depth. Facing the phone the thigh points at the
/// camera and the projected knee angle only closes well below the usual depth,
/// so the height of the thigh is measured instead. "Parallel or almost
/// parallel" thighs are the depth advised by ACE for a bodyweight squat.
abstract final class SquatDepthRules {
  /// Height of the hip over the knee, as a fraction of the shin in the image.
  /// About 1 standing and 0 with the thighs parallel to the floor.
  static const thighRise = 0.52;
  static const hipDrop = 0.30;

  /// Starts the descent when the projected knees still look extended.
  static const descentHipDrop = 0.16;

  /// Turned a little, one projected knee closes much more than the other while
  /// both thighs are at the same height.
  static const maxThighDifference = 0.30;

  /// Standing time that closes a rep. The first posture takes longer.
  static const returnStability = Duration(milliseconds: 100);
}

/// Conservative initial thresholds, pending device calibration. This validates
/// a visible movement cycle, not complete exercise technique or identity.
class SquatCounter implements TrainingRepCounter {
  SquatPhase _phase = SquatPhase.waitingForStart;
  Duration? _lastSample;
  Duration? _topSince;
  Duration? _bottomSince;
  Duration? _cycleStarted;
  double? _standingHipHeight;
  bool _missedDepth = false;

  @override
  SquatPhase get phase => _phase;

  @override
  String get instruction => switch (_phase) {
    SquatPhase.waitingForStart => 'Ponte de pie y mantén la postura inicial.',
    SquatPhase.standing when _missedDepth =>
      'En la siguiente, baja un poco más.',
    SquatPhase.standing => 'Baja despacio.',
    SquatPhase.descending => 'Completa el descenso a tu ritmo.',
    SquatPhase.depthReached => 'Vuelve a la postura inicial.',
  };

  @override
  bool get missedRep => _phase == SquatPhase.standing && _missedDepth;

  @override
  void reset() {
    _phase = SquatPhase.waitingForStart;
    _lastSample = null;
    _topSince = null;
    _bottomSince = null;
    _cycleStarted = null;
    _standingHipHeight = null;
    _missedDepth = false;
  }

  @override
  void arm(SquatObservation sample) {
    reset();
    if (!sample.readiness.initialPostureReady || !usable(sample)) return;
    _lastSample = sample.timestamp;
    _standingHipHeight = sample.hipHeight;
    _phase = SquatPhase.standing;
  }

  static bool usable(SquatObservation sample) {
    final left = sample.leftKneeAngle;
    final right = sample.rightKneeAngle;
    return sample.readiness.bodyVisible &&
        sample.hipHeight.isFinite &&
        sample.hipHeight > 0 &&
        left.isFinite &&
        right.isFinite &&
        left >= 0 &&
        right >= 0 &&
        left <= 180 &&
        right <= 180 &&
        ((left - right).abs() <= SquatSessionRules.maxLegAngleDifference ||
            _thighsLevel(sample));
  }

  static bool _thighsLevel(SquatObservation sample) {
    final left = sample.leftThighRise;
    final right = sample.rightThighRise;
    return left != null &&
        right != null &&
        (left - right).abs() <= SquatDepthRules.maxThighDifference;
  }

  static bool _thighsLow(SquatObservation sample) {
    final left = sample.leftThighRise;
    final right = sample.rightThighRise;
    return left != null &&
        right != null &&
        (left + right) / 2 <= SquatDepthRules.thighRise &&
        _thighsLevel(sample);
  }

  @override
  bool isUsable(TrainingObservation sample) =>
      sample is SquatObservation && usable(sample);

  @override
  void interruptStability() {
    _topSince = null;
    _bottomSince = null;
  }

  /// Returns true exactly once for a complete, continuous cycle.
  @override
  bool observe(SquatObservation sample) {
    final time = sample.timestamp;
    final left = sample.leftKneeAngle;
    final right = sample.rightKneeAngle;
    if (_lastSample != null && time <= _lastSample!) return false;
    final gap =
        _lastSample != null &&
        time - _lastSample! > SquatSessionRules.maximumFrameGap;
    if (gap) reset();
    _lastSample = time;
    if (!usable(sample)) {
      reset();
      return false;
    }
    if (_cycleStarted != null &&
        time - _cycleStarted! > SquatSessionRules.maximumCycle) {
      reset();
      _lastSample = time;
    }
    final standingHeight = _standingHipHeight;
    final hipDrop = standingHeight == null
        ? 0.0
        : (standingHeight - sample.hipHeight) / standingHeight;
    final legsExtended =
        left >= SquatSessionRules.standingAngle &&
        right >= SquatSessionRules.standingAngle;
    final standing =
        legsExtended &&
        hipDrop.abs() <= SquatSessionRules.maximumStandingHeightDifference;
    final deep =
        (left <= SquatSessionRules.depthAngle &&
            right <= SquatSessionRules.depthAngle &&
            hipDrop >= SquatSessionRules.minimumHipDrop) ||
        (_thighsLow(sample) && hipDrop >= SquatDepthRules.hipDrop);
    switch (_phase) {
      case SquatPhase.waitingForStart:
        if (!standing) {
          _topSince = null;
          return false;
        }
        _topSince ??= time;
        if (time - _topSince! >= SquatSessionRules.topStability) {
          _standingHipHeight = sample.hipHeight;
          _phase = SquatPhase.standing;
          _topSince = null;
        }
      case SquatPhase.standing:
        if ((left < SquatSessionRules.descentAngle &&
                right < SquatSessionRules.descentAngle) ||
            hipDrop >= SquatDepthRules.descentHipDrop) {
          _phase = SquatPhase.descending;
          _missedDepth = false;
          _cycleStarted = time;
          _bottomSince = deep ? time : null;
        }
      case SquatPhase.descending:
        if (standing) {
          // A partial descent ends the attempt without counting.
          _phase = SquatPhase.standing;
          _cycleStarted = null;
          _bottomSince = null;
          _missedDepth = true;
        } else if (deep) {
          _bottomSince ??= time;
          if (time - _bottomSince! >= SquatSessionRules.depthStability) {
            _phase = SquatPhase.depthReached;
            _topSince = null;
          }
        } else {
          _bottomSince = null;
        }
      case SquatPhase.depthReached:
        if (!standing) {
          _topSince = null;
          return false;
        }
        _topSince ??= time;
        if (time - _topSince! >= SquatDepthRules.returnStability &&
            time - _cycleStarted! >= SquatSessionRules.minimumCycle) {
          _phase = SquatPhase.standing;
          _cycleStarted = null;
          _topSince = null;
          _bottomSince = null;
          return true;
        }
    }
    return false;
  }
}
