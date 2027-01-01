import 'body_limits.dart';

/// WHO ranges for adults: under 18.5, 18.5 to 24.9, from 25 and from 30.
enum BmiRange { under, healthy, over, high }

/// Body mass index of an adult. It is a guide, not a diagnosis, and it is only
/// worked out on the phone: it is never stored nor sent anywhere.
class HealthyWeight {
  const HealthyWeight._({
    required this.bmi,
    required this.range,
    required this.minKg,
    required this.maxKg,
    required this.kgToRange,
  });

  /// The WHO uses growth charts by age and sex for younger people.
  static const adultAge = 18;

  /// Cut to one decimal, so 24.96 reads as 24.9 and never as 25.
  final double bmi;
  final BmiRange range;

  /// Healthy weights for this height, to one decimal.
  final double minKg, maxKg;

  /// What separates the weight from the healthy range; zero inside it.
  final double kgToRange;

  /// Null when the measures are missing or outside what the app accepts.
  static HealthyWeight? of({required double? kg, required int? heightCm}) {
    if (kg == null ||
        heightCm == null ||
        kg < BodyLimits.minWeightKg ||
        kg > BodyLimits.maxWeightKg ||
        heightCm < BodyLimits.minHeightCm ||
        heightCm > BodyLimits.maxHeightCm) {
      return null;
    }
    // Whole numbers keep the limits exact: a BMI of 25 is never 24.999.
    final area = heightCm * heightCm;
    final bmiTenths = (kg * 100).round() * 1000 ~/ area;
    final minKg = (185 * area / 10000).ceil() / 10;
    final maxKg = (250 * area - 1) ~/ 10000 / 10;
    return HealthyWeight._(
      bmi: bmiTenths / 10,
      range: switch (bmiTenths) {
        < 185 => BmiRange.under,
        < 250 => BmiRange.healthy,
        < 300 => BmiRange.over,
        _ => BmiRange.high,
      },
      minKg: minKg,
      maxKg: maxKg,
      kgToRange: switch (bmiTenths) {
        < 185 => minKg - kg,
        >= 250 => kg - maxKg,
        _ => 0,
      },
    );
  }
}
