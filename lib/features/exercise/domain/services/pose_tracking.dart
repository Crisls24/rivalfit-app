import '../models/posture_readiness.dart';

/// Shared by push-ups, crunches and planks. Squats keep their own rules.
abstract final class PoseTrackingRules {
  /// A bad frame shorter than this does not discard the current repetition.
  static const repGrace = Duration(milliseconds: 600);

  /// A bad frame shorter than this does not restart the starting posture.
  static const startGrace = Duration(milliseconds: 400);
  static const sideSwitchDelay = Duration(milliseconds: 500);
  static const sideSwitchMargin = 0.10;
  static const frameMargin = 0.02;
}

/// Median of the last three samples. One misread frame cannot move it.
class MedianFilter {
  final _values = <double>[];

  void reset() => _values.clear();

  double add(double value) {
    if (value.isFinite) {
      if (_values.length == 3) _values.removeAt(0);
      _values.add(value);
    }
    if (_values.isEmpty) return double.nan;
    final sorted = [..._values]..sort();
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }
}

/// Minimum confidence of a landmark, to start using it and to keep using it.
typedef LandmarkConfidence = ({double enter, double hold});

const upperBodyConfidence = (enter: 0.55, hold: 0.40);
const lowerBodyConfidence = (enter: 0.50, hold: 0.35);

/// Follows the side of the body that the camera sees best: 0 left, 1 right.
class BodySideSelector {
  BodySideSelector(this._confidence);

  /// One entry per landmark, in the order the points arrive.
  final List<LandmarkConfidence> _confidence;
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
      if (timestamp - since >= PoseTrackingRules.sideSwitchDelay) {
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
    if (points.length != _confidence.length) return false;
    const margin = PoseTrackingRules.frameMargin;
    for (final (index, point) in points.indexed) {
      final limits = _confidence[index];
      if (!point.x.isFinite ||
          !point.y.isFinite ||
          point.confidence < (holding ? limits.hold : limits.enter) ||
          point.x <= margin ||
          point.x >= 1 - margin ||
          point.y <= margin ||
          point.y >= 1 - margin) {
        return false;
      }
    }
    return true;
  }

  /// ML Kit's confidence says that a landmark is inside the image, not that it
  /// is uncovered, so a near tie is decided by the side closer to the camera.
  static int _best(List<BodyPoint> left, List<BodyPoint> right) {
    final difference = _score(left) - _score(right);
    if (difference.abs() >= PoseTrackingRules.sideSwitchMargin) {
      return difference > 0 ? 0 : 1;
    }
    return _depth(right) < _depth(left) ? 1 : 0;
  }

  static double _score(List<BodyPoint> points) =>
      points.fold(0.0, (sum, p) => sum + p.confidence) / points.length;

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
