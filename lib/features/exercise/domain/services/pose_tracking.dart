import 'dart:math' as math;

import '../models/posture_readiness.dart';

/// Shared by push-ups, crunches and planks. Squats keep their own rules.
abstract final class PoseTrackingRules {
  /// A bad frame shorter than this does not discard the current repetition.
  static const repGrace = Duration(milliseconds: 900);

  /// A bad frame shorter than this does not restart the starting posture.
  static const startGrace = Duration(milliseconds: 600);

  /// Longest gap between usable samples before the series stops to recover.
  static const trackingGap = Duration(milliseconds: 1200);

  /// Time in posture that resumes a series after losing the person.
  static const rearmStability = Duration(milliseconds: 200);
  static const sideSwitchDelay = Duration(milliseconds: 500);
  static const sideSwitchMargin = 0.10;

  /// A side that is no longer visible is replaced sooner than a worse one.
  static const lostSideDelay = Duration(milliseconds: 200);

  /// In a small room a joint may touch the border or leave it for a moment.
  /// Once the person is found, it may be this far outside the image.
  static const holdOutside = 0.08;

  /// ML Kit's confidence is the chance of being inside the image, so close to
  /// the border it drops even when the position is right.
  static const edgeBand = 0.05;
  static const edgeEnterConfidence = 0.30;
  static const edgeHoldConfidence = 0.10;

  /// Without a visible ankle, the knee must stay off the floor: its height
  /// over the supporting joint, as a fraction of the shoulder height.
  static const enterKneeClearance = 0.15;
  static const holdKneeClearance = 0.08;

  /// Hip below the shoulder, as a fraction of the height of the shoulder over
  /// the supporting joint. Lying face down from any camera angle it stays
  /// small; standing or kneeling upright it does not.
  static const enterHipDrop = 0.75;
  static const holdHipDrop = 0.85;
}

/// How far the body may bend, in degrees away from a straight line. A straight
/// body looks straight from any camera angle, and a joint below that line looks
/// below it from all of them, so the bend also tells what to correct.
abstract final class BodyLineRules {
  static const enterHipHigh = 30.0;
  static const holdHipHigh = 36.0;
  static const enterHipLow = 18.0;
  static const holdHipLow = 22.0;

  /// Knee below the line from the shoulder to the ankle: resting on the knees.
  static const enterKneeLow = 22.0;
  static const holdKneeLow = 28.0;

  /// The other leg, with only one knee resting, while the measured one still
  /// looks straight. It is seen worse, so both the knee must be below the line
  /// and the leg clearly bent. Measured on a phone: up to 43 degrees in good
  /// reps, from 45 to 100 with that knee on the floor.
  static const otherKneeLow = 25.0;
  static const enterOtherKnee = 40.0;
  static const holdOtherKnee = 44.0;

  /// On the elbows the shoulders are lower and the knees bend the line less.
  static const enterPlankKneeLow = 12.0;
  static const holdPlankKneeLow = 15.0;

  /// The detector also draws a straight leg that low, but not close to the
  /// floor. Below [surePlankKneeLow] the height no longer matters.
  static const plankKneeHeight = 0.30;
  static const surePlankKneeLow = 36.0;

  /// How much more a plank must bend at the knees than at the hip.
  static const plankKneeShare = 15.0;

  /// Without a visible ankle the line ends at the knee, which bends more.
  static const kneeLineMargin = 6.0;

  /// Lying towards the camera the body looks short and steep, and the same bend
  /// or the same error of the detector takes many more degrees.
  static const steepSlope = 0.5;
  static const maxSteepHip = 1.35;
  static const maxSteepPlankKnee = 2.0;

  static const lowerHip = 'Baja la cadera.';
  static const raiseHip = 'Sube la cadera.';
  static const raiseKnees = 'Levanta las rodillas del piso.';
}

/// Degrees that [middle] is bent away from the line between the other two,
/// positive when it is above the line in the image and negative when below.
double lineBend(
  BodyPoint first,
  BodyPoint middle,
  BodyPoint last,
  double aspectRatio,
) {
  final bend = 180 - jointAngle([first, middle, last], aspectRatio);
  final dx = last.x - first.x;
  final cross =
      dx * (middle.y - first.y) - (last.y - first.y) * (middle.x - first.x);
  return (dx < 0 ? -cross : cross) <= 0 ? bend : -bend;
}

/// Says which part of a push-up or a plank is out of the line, if any.
class BodyLine {
  BodyLine({required this.plank});

  final bool plank;
  final _hip = MedianFilter();
  final _knee = MedianFilter();
  final _kneeShare = MedianFilter();
  final _clearance = MedianFilter();
  final _steepness = MedianFilter();

  void reset() {
    for (final filter in [_hip, _knee, _kneeShare, _clearance, _steepness]) {
      filter.reset();
    }
  }

  /// [kneeClearance] is the height of the knee over the supporting joint and
  /// only matters while the [ankle] is not seen.
  String? hint({
    required Duration timestamp,
    required BodyPoint shoulder,
    required BodyPoint hip,
    required BodyPoint knee,
    required BodyPoint? ankle,
    required double kneeClearance,
    required double aspectRatio,
    required bool holding,
  }) {
    final hipBend = _hip.add(
      timestamp,
      lineBend(shoulder, hip, ankle ?? knee, aspectRatio),
    );
    final clearance = _clearance.add(timestamp, kneeClearance);
    final end = ankle ?? knee;
    final slope =
        (end.y - shoulder.y).abs() /
        math.max((end.x - shoulder.x).abs() * aspectRatio, 1e-6);
    final steepness = _steepness.add(
      timestamp,
      math.max(1, slope / BodyLineRules.steepSlope),
    );
    if (ankle == null) {
      if (clearance <
          (holding
              ? PoseTrackingRules.holdKneeClearance
              : PoseTrackingRules.enterKneeClearance)) {
        return BodyLineRules.raiseKnees;
      }
    } else {
      final kneeBend = _knee.add(
        timestamp,
        lineBend(shoulder, knee, ankle, aspectRatio),
      );
      // A sagging hip also pulls the knees down, but then the body bends at the
      // hip. On the knees it bends at the knees.
      final kneeShare = _kneeShare.add(
        timestamp,
        lineBend(shoulder, hip, knee, aspectRatio) -
            lineBend(hip, knee, ankle, aspectRatio),
      );
      final limit = plank
          ? (holding
                ? BodyLineRules.holdPlankKneeLow
                : BodyLineRules.enterPlankKneeLow)
          : (holding ? BodyLineRules.holdKneeLow : BodyLineRules.enterKneeLow);
      // Push-ups get no margin: resting on the knees is the usual cheat.
      final factor = plank
          ? math.min(steepness, BodyLineRules.maxSteepPlankKnee)
          : 1.0;
      final resting =
          !plank ||
          clearance < BodyLineRules.plankKneeHeight ||
          kneeBend < -BodyLineRules.surePlankKneeLow * factor;
      if (kneeBend < -limit * factor && resting) {
        return kneeShare > (plank ? BodyLineRules.plankKneeShare : 0)
            ? BodyLineRules.raiseKnees
            : BodyLineRules.raiseHip;
      }
    }
    final margin = ankle == null ? BodyLineRules.kneeLineMargin : 0.0;
    final factor = math.min(steepness, BodyLineRules.maxSteepHip);
    final high = holding
        ? BodyLineRules.holdHipHigh
        : BodyLineRules.enterHipHigh;
    final low = holding ? BodyLineRules.holdHipLow : BodyLineRules.enterHipLow;
    if (hipBend > (high + margin) * factor) return BodyLineRules.lowerHip;
    if (hipBend < -(low + margin) * factor) return BodyLineRules.raiseHip;
    return null;
  }
}

/// Keeps a correction on screen while the detector hesitates between two, as
/// when the person is still getting into position. It never delays knowing
/// whether the posture is right, only which correction is named.
class SteadyHint {
  static const switchDelay = Duration(milliseconds: 800);

  /// With no problem for this long, the next correction starts afresh.
  static const memory = Duration(milliseconds: 500);
  String? _shown;
  String? _candidate;
  Duration _shownAt = Duration.zero;
  Duration _candidateSince = Duration.zero;

  void reset() {
    _shown = null;
    _candidate = null;
  }

  String? update(Duration timestamp, String? hint) {
    if (hint == null) return null;
    if (_shown == null || timestamp - _shownAt > memory) {
      _shown = hint;
      _candidate = null;
    } else if (hint == _shown) {
      _candidate = null;
    } else if (hint != _candidate) {
      _candidate = hint;
      _candidateSince = timestamp;
    } else if (timestamp - _candidateSince >= switchDelay) {
      _shown = hint;
      _candidate = null;
    }
    _shownAt = timestamp;
    return _shown;
  }
}

/// Median of three close samples, so one misread frame cannot move it. On a
/// slow phone three samples span too much of the movement and would flatten
/// the top and the bottom of a rep, so the latest one is used as it is.
class MedianFilter {
  static const _window = Duration(milliseconds: 300);
  final _samples = <(Duration, double)>[];

  void reset() => _samples.clear();

  double add(Duration timestamp, double value) {
    if (value.isFinite) _samples.add((timestamp, value));
    if (_samples.isEmpty) return double.nan;
    _samples.removeWhere((sample) => timestamp - sample.$1 > _window);
    if (_samples.length > 3) _samples.removeAt(0);
    if (_samples.length < 3) return value.isFinite ? value : double.nan;
    return ([for (final sample in _samples) sample.$2]..sort())[1];
  }
}

/// Minimum confidence of a landmark, to start using it and to keep using it.
/// An [optional] landmark does not hide the side of the body when missing.
typedef LandmarkRule = ({double enter, double hold, bool optional});

const upperBodyLandmark = (enter: 0.45, hold: 0.25, optional: false);
const lowerBodyLandmark = (enter: 0.40, hold: 0.20, optional: false);
const ankleLandmark = (enter: 0.40, hold: 0.20, optional: true);

bool isLandmarkUsable(
  BodyPoint point,
  LandmarkRule rule, {
  required bool holding,
}) {
  if (!point.x.isFinite || !point.y.isFinite) return false;
  final border = [point.x, 1 - point.x, point.y, 1 - point.y].reduce(math.min);
  if (border < (holding ? -PoseTrackingRules.holdOutside : 0)) return false;
  final atEdge = border < PoseTrackingRules.edgeBand;
  final minimum = holding
      ? (atEdge ? PoseTrackingRules.edgeHoldConfidence : rule.hold)
      : (atEdge ? PoseTrackingRules.edgeEnterConfidence : rule.enter);
  return point.confidence >= minimum;
}

/// Follows the side of the body that the camera sees best: 0 left, 1 right.
class BodySideSelector {
  BodySideSelector(this._rules);

  /// One entry per landmark, in the order the points arrive.
  final List<LandmarkRule> _rules;
  int? _side;
  Duration? _otherBetterSince;
  Duration? _lastSeen;

  void reset() {
    _side = null;
    _otherBetterSince = null;
    _lastSeen = null;
  }

  /// Returns the side to measure, or null when this frame cannot be used.
  /// With [locked] the side does not change, so a rep is measured on one arm.
  int? select({
    required List<BodyPoint> left,
    required List<BodyPoint> right,
    required Duration timestamp,
    required bool locked,
  }) {
    final sides = [left, right];
    bool visible(int side) => _visible(sides[side], holding: side == _side);

    final current = _side;
    if (current == null) {
      final leftVisible = visible(0);
      final rightVisible = visible(1);
      if (!leftVisible && !rightVisible) return null;
      final side = leftVisible && rightVisible
          ? _best(left, right)
          : leftVisible
          ? 0
          : 1;
      _side = side;
      _lastSeen = timestamp;
      return side;
    }

    final other = 1 - current;
    final currentVisible = visible(current);
    final otherBetter =
        visible(other) &&
        (!currentVisible ||
            _score(sides[other]) - _score(sides[current]) >=
                PoseTrackingRules.sideSwitchMargin);
    if (currentVisible) _lastSeen = timestamp;
    if (!otherBetter || locked) {
      _otherBetterSince = null;
    } else {
      final since = _otherBetterSince ??= timestamp;
      final delay = currentVisible
          ? PoseTrackingRules.sideSwitchDelay
          : PoseTrackingRules.lostSideDelay;
      if (timestamp - since >= delay) {
        _side = other;
        _otherBetterSince = null;
        _lastSeen = timestamp;
        return other;
      }
    }
    if (currentVisible) return current;
    // Nobody in frame for a while: the next person starts from scratch.
    if (!locked &&
        !visible(other) &&
        timestamp - _lastSeen! >= PoseTrackingRules.repGrace) {
      reset();
    }
    return null;
  }

  bool _visible(List<BodyPoint> points, {required bool holding}) {
    if (points.length != _rules.length) return false;
    for (final (index, point) in points.indexed) {
      final rule = _rules[index];
      if (!rule.optional && !isLandmarkUsable(point, rule, holding: holding)) {
        return false;
      }
    }
    return true;
  }

  /// ML Kit's confidence says that a landmark is inside the image, not that it
  /// is uncovered, so a near tie is decided by the side closer to the camera.
  int _best(List<BodyPoint> left, List<BodyPoint> right) {
    final difference = _score(left) - _score(right);
    if (difference.abs() >= PoseTrackingRules.sideSwitchMargin) {
      return difference > 0 ? 0 : 1;
    }
    return _depth(right) < _depth(left) ? 1 : 0;
  }

  /// Mean confidence of the landmarks that this movement needs.
  double _score(List<BodyPoint> points) {
    var sum = 0.0;
    var count = 0;
    for (final (index, point) in points.indexed) {
      if (_rules[index].optional) continue;
      sum += point.confidence;
      count++;
    }
    return sum / count;
  }

  static double _depth(List<BodyPoint> points) =>
      points.fold(0.0, (sum, p) => sum + p.z) / points.length;
}

/// Time spent in the starting posture, tolerant to an isolated bad frame.
class StablePosture {
  Duration? _since;
  Duration? _lastGood;
  bool _interrupted = false;

  void reset() {
    _since = null;
    _lastGood = null;
    _interrupted = false;
  }

  /// Returns how long the posture has been held, or null when it is not held.
  Duration? update(Duration timestamp, {required bool good}) {
    final last = _lastGood;
    if ((!good || _interrupted) &&
        last != null &&
        timestamp - last > PoseTrackingRules.startGrace) {
      reset();
    }
    _interrupted = !good;
    if (!good) return null;
    _lastGood = timestamp;
    return timestamp - (_since ??= timestamp);
  }
}
