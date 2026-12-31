import 'dart:typed_data';

/// Liga de hasta [maxMembers] usuarios. La capacidad la valida el trigger
/// `trg_league_capacity` en el backend (PRD RF-7).
class League {
  final String id;
  final String name;
  final String emoji;
  final String iconText;
  final String? photoUrl;
  final Uint8List? photoBytes;
  final String? socialBet;
  final String code;
  final String ownerId;
  final int maxMembers;
  final int memberCount;
  final DateTime createdAt;
  final bool isDemo;

  const League({
    required this.id,
    required this.name,
    required this.code,
    required this.ownerId,
    required this.maxMembers,
    required this.createdAt,
    this.emoji = '🏆',
    this.iconText = 'podium',
    this.photoUrl,
    this.photoBytes,
    this.socialBet,
    this.memberCount = 0,
    this.isDemo = false,
  });

  League withChallenge(String? challenge) => League(
    id: id,
    name: name,
    code: code,
    ownerId: ownerId,
    maxMembers: maxMembers,
    createdAt: createdAt,
    emoji: emoji,
    iconText: iconText,
    photoUrl: photoUrl,
    photoBytes: photoBytes,
    socialBet: challenge,
    memberCount: memberCount,
    isDemo: isDemo,
  );

  League withLocalPhoto(Uint8List bytes) => League(
    id: id,
    name: name,
    code: code,
    ownerId: ownerId,
    maxMembers: maxMembers,
    createdAt: createdAt,
    emoji: emoji,
    iconText: iconText,
    photoUrl: photoUrl,
    photoBytes: bytes,
    socialBet: socialBet,
    memberCount: memberCount,
    isDemo: isDemo,
  );
}

/// Fila del ranking de una liga (weekly_points de la semana en curso).
class LeagueMember {
  final String userId;
  final String displayName;
  final String? alias;
  final String? photoUrl;
  final int weeklyPoints;
  final int? position;
  final int? legReps;
  final int? chestArmReps;

  /// Crunch reps plus seconds of plank. Null when the server does not share it.
  final int? coreTotal;
  final LeagueSession? lastSession;
  final DailyAward? dailyAward;

  String get name =>
      alias?.trim().isNotEmpty == true ? alias!.trim() : displayName;
  final DateTime joinedAt;

  const LeagueMember({
    required this.userId,
    required this.displayName,
    required this.weeklyPoints,
    this.position,
    this.legReps,
    this.chestArmReps,
    this.coreTotal,
    this.lastSession,
    this.dailyAward,
    required this.joinedAt,
    this.alias,
    this.photoUrl,
  });
}

typedef LeagueSession = ({String exercise, int reps, DateTime endedAt});
typedef DailyAward = ({int reps, DateTime day, bool closed});

/// Older rankings return ordered scores without explicit positions.
int leaguePosition(List<LeagueMember> ranking, int index) =>
    ranking[index].position ??
    (ranking.indexWhere((m) => m.weeklyPoints == ranking[index].weeklyPoints) +
        1);
