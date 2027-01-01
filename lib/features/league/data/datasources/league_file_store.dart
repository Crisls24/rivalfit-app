import 'dart:convert';
import 'dart:io';

import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;

import '../../domain/models/league.dart';

typedef SavedLeague = ({
  League league,
  List<LeagueMember> ranking,
  DateTime savedAt,
});

/// The last league each account saw, so it also opens offline. It is only a
/// copy of the server's: any problem with the file counts as having none.
class LeagueFileStore {
  LeagueFileStore({required this.root});

  final Future<Directory> Function() root;
  Future<void> _tail = Future.value();

  Future<File> _file(String ownerId) async {
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(ownerId)) {
      throw ArgumentError('Invalid owner');
    }
    return File('${(await root()).path}/league_v1/$ownerId.json');
  }

  /// One at a time, so a read never misses a write or a removal before it.
  Future<T?> _run<T>(Future<T?> Function() action) {
    final operation = _tail.then((_) async {
      try {
        return await action();
      } catch (_) {
        return null;
      }
    });
    _tail = operation;
    return operation;
  }

  Future<SavedLeague?> load(String ownerId) => _run(() async {
    final file = await _file(ownerId);
    if (!await file.exists()) return null;
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (json['version'] != 1 || json['owner_id'] != ownerId) return null;
    return (
      league: _league(json['league'] as Map<String, dynamic>),
      ranking: [
        for (final member in json['ranking'] as List)
          _member(member as Map<String, dynamic>),
      ],
      savedAt: DateTime.parse(json['saved_at'] as String).toLocal(),
    );
  });

  Future<void> save(String ownerId, SavedLeague saved) => _run(() async {
    final file = await _file(ownerId);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        'version': 1,
        'owner_id': ownerId,
        'saved_at': saved.savedAt.toUtc().toIso8601String(),
        'league': _leagueJson(saved.league),
        'ranking': [for (final member in saved.ranking) _memberJson(member)],
      }),
      flush: true,
    );
    await temporary.rename(file.path);
  });

  Future<void> clear(String ownerId) => _run(() async {
    final file = await _file(ownerId);
    for (final copy in [file, File('${file.path}.tmp')]) {
      if (await copy.exists()) await copy.delete();
    }
  });
}

Map<String, dynamic> _leagueJson(League league) => {
  'id': league.id,
  'name': league.name,
  'emoji': league.emoji,
  'icon_text': league.iconText,
  'photo_url': league.photoUrl,
  'social_bet': league.socialBet,
  'code': league.code,
  'owner_id': league.ownerId,
  'max_members': league.maxMembers,
  'member_count': league.memberCount,
  'created_at': league.createdAt.toIso8601String(),
};

League _league(Map<String, dynamic> json) => League(
  id: json['id'] as String,
  name: json['name'] as String,
  emoji: json['emoji'] as String,
  iconText: json['icon_text'] as String,
  photoUrl: json['photo_url'] as String?,
  socialBet: json['social_bet'] as String?,
  code: json['code'] as String,
  ownerId: json['owner_id'] as String,
  maxMembers: json['max_members'] as int,
  memberCount: json['member_count'] as int,
  createdAt: DateTime.parse(json['created_at'] as String),
);

Map<String, dynamic> _memberJson(LeagueMember member) => {
  'user_id': member.userId,
  'display_name': member.displayName,
  'alias': member.alias,
  'photo_url': member.photoUrl,
  'weekly_points': member.weeklyPoints,
  'position': member.position,
  'leg_reps': member.legReps,
  'chest_arm_reps': member.chestArmReps,
  'core_total': member.coreTotal,
  'body_figure': member.figure?.name,
  'joined_at': member.joinedAt.toIso8601String(),
  if (member.lastSession case final session?)
    'last_session': {
      'exercise': session.exercise,
      'reps': session.reps,
      'ended_at': session.endedAt.toIso8601String(),
    },
  if (member.dailyAward case final award?)
    'daily_award': {
      'reps': award.reps,
      'points': award.points,
      'day': award.day.toIso8601String(),
      'closed': award.closed,
    },
};

LeagueMember _member(Map<String, dynamic> json) {
  final session = json['last_session'] as Map<String, dynamic>?;
  final award = json['daily_award'] as Map<String, dynamic>?;
  return LeagueMember(
    userId: json['user_id'] as String,
    displayName: json['display_name'] as String,
    alias: json['alias'] as String?,
    photoUrl: json['photo_url'] as String?,
    weeklyPoints: json['weekly_points'] as int,
    position: json['position'] as int?,
    legReps: json['leg_reps'] as int?,
    chestArmReps: json['chest_arm_reps'] as int?,
    coreTotal: json['core_total'] as int?,
    figure: BodyFigure.fromStorage(json['body_figure']),
    joinedAt: DateTime.parse(json['joined_at'] as String),
    lastSession: session == null
        ? null
        : (
            exercise: session['exercise'] as String,
            reps: session['reps'] as int,
            endedAt: DateTime.parse(session['ended_at'] as String),
          ),
    dailyAward: award == null
        ? null
        : (
            reps: award['reps'] as int,
            points: award['points'] as int?,
            day: DateTime.parse(award['day'] as String),
            closed: award['closed'] as bool,
          ),
  );
}
