enum AuthProviderType { google, facebook, apple, email }

enum FitnessLevel {
  beginner,
  intermediate,
  advanced;

  String get storageValue => switch (this) {
    FitnessLevel.beginner => 'beginner',
    FitnessLevel.intermediate => 'intermediate',
    FitnessLevel.advanced => 'advanced',
  };

  String get label => switch (this) {
    FitnessLevel.beginner => 'Novato',
    FitnessLevel.intermediate => 'Intermedio',
    FitnessLevel.advanced => 'Avanzado',
  };

  String get description => switch (this) {
    FitnessLevel.beginner => 'Estoy empezando',
    FitnessLevel.intermediate => 'Entreno con constancia',
    FitnessLevel.advanced => 'Voy por mi mejor versión',
  };

  static FitnessLevel? fromStorage(String? value) => switch (value) {
    'beginner' => FitnessLevel.beginner,
    'intermediate' => FitnessLevel.intermediate,
    'advanced' => FitnessLevel.advanced,
    _ => null,
  };

  String get suggestedRepsHint => switch (this) {
    FitnessLevel.beginner =>
      'Empezamos suave: metas sugeridas de ~10–12 reps por serie.',
    FitnessLevel.intermediate =>
      'Ritmo constante: metas sugeridas de ~15–20 reps por serie.',
    FitnessLevel.advanced =>
      'Modo competitivo: metas sugeridas de 25+ reps por serie.',
  };

  int get suggestedSquatReps => switch (this) {
    FitnessLevel.beginner => 10,
    FitnessLevel.intermediate => 16,
    FitnessLevel.advanced => 25,
  };

  int get suggestedPushUpReps => switch (this) {
    FitnessLevel.beginner => 10,
    FitnessLevel.intermediate => 15,
    FitnessLevel.advanced => 25,
  };

  int get suggestedCrunchReps => switch (this) {
    FitnessLevel.beginner => 10,
    FitnessLevel.intermediate => 15,
    FitnessLevel.advanced => 25,
  };

  int get suggestedPlankSeconds => switch (this) {
    FitnessLevel.beginner => 20,
    FitnessLevel.intermediate => 30,
    FitnessLevel.advanced => 45,
  };
}

/// The body drawn in the muscle map.
enum BodyFigure {
  male('Hombre'),
  female('Mujer');

  const BodyFigure(this.label);
  final String label;

  static BodyFigure? fromStorage(Object? value) =>
      values.where((figure) => figure.name == value).firstOrNull;
}

/// What the person answered when asked which figure is theirs. It only picks
/// the drawing: no health calculation uses it.
enum FigureChoice {
  male('Hombre', BodyFigure.male),
  female('Mujer', BodyFigure.female),
  undisclosed('Prefiero no decir', null);

  const FigureChoice(this.label, this.figure);
  final String label;

  /// Null keeps the standard figure and shares nothing with others.
  final BodyFigure? figure;

  static FigureChoice? fromStorage(Object? value) =>
      values.where((choice) => choice.name == value).firstOrNull;
}

class User {
  final String id;
  final String displayName;
  final String? alias;
  final String email;
  final String? photoUrl;
  final AuthProviderType authProvider;
  final int level;
  final DateTime createdAt;
  final bool isProfileComplete;
  final FitnessLevel? fitnessLevel;
  final double? weightKg;
  final int? heightCm;
  final int? ageYears;

  /// Null until the person answers, as in accounts older than the question.
  final FigureChoice? figureChoice;

  /// Version of the Terms and the Privacy Notice this person accepted last.
  final String? legalVersion;

  /// Version with which the person let the app keep their weight and height.
  /// Null if never.
  final String? healthVersion;

  BodyFigure? get bodyFigure => figureChoice?.figure;

  const User({
    required this.id,
    required this.displayName,
    this.alias,
    required this.email,
    this.photoUrl,
    required this.authProvider,
    this.level = 0,
    required this.createdAt,
    this.isProfileComplete = false,
    this.fitnessLevel,
    this.weightKg,
    this.heightCm,
    this.ageYears,
    this.figureChoice,
    this.legalVersion,
    this.healthVersion,
  });
}
