/// Single source for the weight and height the app accepts. Older records
/// outside these ranges are still shown; the limits only apply to new input.
abstract final class BodyLimits {
  static const minWeightKg = 30.0;
  static const maxWeightKg = 300.0;
  static const minHeightCm = 100;
  static const maxHeightCm = 250;
  static const minAge = 18;
  static const maxAge = 120;

  static const weightError = 'Escribe un peso entre 30 y 300 kg.';
  static const heightError = 'Escribe una estatura entre 100 y 250 cm.';
  static const ageError = 'Escribe una edad entre $minAge y $maxAge años.';

  /// Null when the text is not a weight inside the range.
  static double? parseWeight(String text) {
    final kg = double.tryParse(text.trim().replaceAll(',', '.'));
    return kg != null && kg >= minWeightKg && kg <= maxWeightKg ? kg : null;
  }

  /// Null when the text is not a height inside the range.
  static int? parseHeight(String text) {
    final cm = int.tryParse(text.trim());
    return cm != null && cm >= minHeightCm && cm <= maxHeightCm ? cm : null;
  }

  /// Null when the text is not an age inside the range.
  static int? parseAge(String text) {
    final age = int.tryParse(text.trim());
    return age != null && age >= minAge && age <= maxAge ? age : null;
  }

  /// Error for an optional field: leaving it empty is always valid.
  static String? optionalWeightError(String text) =>
      text.trim().isEmpty || parseWeight(text) != null ? null : weightError;

  static String? optionalHeightError(String text) =>
      text.trim().isEmpty || parseHeight(text) != null ? null : heightError;
}
