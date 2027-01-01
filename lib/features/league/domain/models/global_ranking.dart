import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;

/// Someone in the weekly global ranking. Strangers see it, so it only has
/// what the server shares: no id and no real name.
class GlobalRival {
  const GlobalRival({
    required this.place,
    required this.alias,
    required this.points,
    this.rankFrom = 0,
    this.photoUrl,
    this.isMe = false,
  });

  factory GlobalRival.fromMap(Map<String, dynamic> map) => GlobalRival(
    place: (map['place'] as num).toInt(),
    alias: map['alias'] as String,
    points: (map['points'] as num).toInt(),
    rankFrom: (map['rank_from'] as num?)?.toInt() ?? 0,
    photoUrl: map['photo_url'] as String?,
    isMe: map['me'] == true,
  );

  final int place;
  final String alias;
  final int points;

  /// Reps where their global rank starts, not their exact total.
  final int rankFrom;
  final String? photoUrl;
  final bool isMe;
}

class GlobalRanking {
  const GlobalRanking({
    required this.top,
    this.visible,
    this.showsBody,
    this.alias,
    this.me,
    this.above,
  });

  factory GlobalRanking.fromMap(Map<String, dynamic> map) {
    final me = map['me'] as Map<String, dynamic>?;
    final above = map['above'] as Map<String, dynamic>?;
    return GlobalRanking(
      visible: map['visible'] as bool?,
      showsBody: map['shows_body'] as bool?,
      alias: map['alias'] as String?,
      top: [
        for (final row in map['top'] as List)
          GlobalRival.fromMap(row as Map<String, dynamic>),
      ],
      me: me == null ? null : GlobalRival.fromMap(me),
      above: above == null
          ? null
          : (
              alias: above['alias'] as String,
              points: (above['points'] as num).toInt(),
            ),
    );
  }

  /// Whether the user agreed to appear. Null until they answer.
  final bool? visible;

  /// Whether others can see the user's figure. Null until they answer.
  final bool? showsBody;

  /// The alias others would see, or null when the user has none.
  final String? alias;
  final List<GlobalRival> top;

  /// Null when hidden or without points this week.
  final GlobalRival? me;

  /// The closest person with more points than [me].
  final ({String alias, int points})? above;
}

/// The body of someone who agreed to show it, and all they have done.
class GlobalProfile {
  const GlobalProfile({
    this.figure,
    this.squats = 0,
    this.pushUps = 0,
    this.crunches = 0,
    this.plankSeconds = 0,
  });

  factory GlobalProfile.fromMap(Map<String, dynamic> map) => GlobalProfile(
    figure: BodyFigure.fromStorage(map['figure']),
    squats: (map['squats'] as num).toInt(),
    pushUps: (map['push_ups'] as num).toInt(),
    crunches: (map['crunches'] as num).toInt(),
    plankSeconds: (map['plank_seconds'] as num).toInt(),
  );

  /// Null when they did not choose one.
  final BodyFigure? figure;
  final int squats;
  final int pushUps;
  final int crunches;
  final int plankSeconds;

  int get totalReps => squats + pushUps + crunches;

  /// What the core rank counts, as in Mi progreso.
  int get coreTotal => crunches + plankSeconds;
}
