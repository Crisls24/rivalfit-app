import 'dart:typed_data';

import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;

/// How many leagues a person can be in. The server decides (max_leagues_v1);
/// this only avoids offering what it would refuse.
const maxLeagues = 3;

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

  /// The user's own points and place this week. Null when not known.
  final int? myPoints;
  final int? myPosition;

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
    this.myPoints,
    this.myPosition,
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
    myPoints: myPoints,
    myPosition: myPosition,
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
    myPoints: myPoints,
    myPosition: myPosition,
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

  /// Null when the member has not chosen one or the server does not share it.
  final BodyFigure? figure;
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
    this.figure,
    this.lastSession,
    this.dailyAward,
    required this.joinedAt,
    this.alias,
    this.photoUrl,
  });
}

typedef LeagueSession = ({String exercise, int reps, DateTime endedAt});

/// [points] is null when the server does not send it: each rep was 1 point.
typedef DailyAward = ({int reps, int? points, DateTime day, bool closed});

extension DailyAwardLabel on DailyAward {
  String get label => switch (points) {
    null => '$reps reps confirmadas',
    1 => '1 punto confirmado',
    final points => '$points puntos confirmados',
  };
}

/// Older rankings return ordered scores without explicit positions.
int leaguePosition(List<LeagueMember> ranking, int index) =>
    ranking[index].position ??
    (ranking.indexWhere((m) => m.weeklyPoints == ranking[index].weeklyPoints) +
        1);
