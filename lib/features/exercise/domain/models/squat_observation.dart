import 'training_observation.dart';

/// One local detector result. Does not contain images or remote payloads.
class SquatObservation extends TrainingObservation {
  final double leftKneeAngle;
  final double rightKneeAngle;

  /// Vertical distance from the midpoint of the ankles to the hips, in
  /// fractions of the image height.
  final double hipHeight;

  /// Height of each hip over its knee, as a fraction of the height of the knee
  /// over the ankle. It drops with the depth from any camera angle.
  final double? leftThighRise;
  final double? rightThighRise;

  const SquatObservation({
    required super.timestamp,
    required super.readiness,
    required this.leftKneeAngle,
    required this.rightKneeAngle,
    required this.hipHeight,
    this.leftThighRise,
    this.rightThighRise,
  });
}
