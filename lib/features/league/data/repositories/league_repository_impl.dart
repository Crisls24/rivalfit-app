import 'dart:typed_data';

import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;
import 'package:rivalfit/features/league/data/datasources/league_supabase_data_source.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/domain/repositories/league_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class LeagueRepositoryImpl implements LeagueRepository {
  final LeagueSupabaseDataSource dataSource;

  LeagueRepositoryImpl({required this.dataSource});

  @override
  Future<({List<League> leagues, Failure? error})> getMyLeagues() async {
    try {
      final rows = await dataSource.getMyLeagues();
      return (
        leagues: [
          for (final row in rows)
            _leagueFromMap(
              row['league'] as Map<String, dynamic>,
              memberCount: (row['member_count'] as num?)?.toInt(),
              myPoints: (row['weekly_points'] as num?)?.toInt(),
              myPosition: (row['position'] as num?)?.toInt(),
            ),
        ],
        error: null,
      );
    } catch (e) {
      return (leagues: const <League>[], error: _friendly(e));
    }
  }

  @override
  Future<({League? league, Failure? error})> findByCode(String code) async {
    try {
      final raw = await dataSource.findByCode(code);
      if (raw == null) {
        return (
          league: null,
          error: const NotFoundFailure(
            message: 'El código no es válido o la liga ya no existe.',
          ),
        );
      }
      final count = await dataSource.memberCount(raw['id'] as String);
      return (league: _leagueFromMap(raw, memberCount: count), error: null);
    } catch (e) {
      return (league: null, error: _friendly(e));
    }
  }

  @override
  Future<({List<LeagueMember> items, Failure? error})> getRanking(
    String leagueId,
  ) async {
    try {
      final rows = await dataSource.getRanking(leagueId);
      return (items: rows.map(_memberFromMap).toList(), error: null);
    } catch (e) {
      return (items: const <LeagueMember>[], error: _friendly(e));
    }
  }

  @override
  Future<({League? league, Failure? error})> createLeague(
    String name, {
    String emoji = '🏆',
    String? socialBet,
  }) async {
    try {
      final raw = await dataSource.createLeague(
        name,
        emoji: emoji,
        socialBet: socialBet,
      );
      return (league: _leagueFromMap(raw, memberCount: 1), error: null);
    } catch (e) {
      return (league: null, error: _friendly(e));
    }
  }

  @override
  Future<Failure?> uploadLeaguePhoto({
    required String leagueId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    try {
      await dataSource.uploadLeaguePhoto(
        leagueId: leagueId,
        bytes: bytes,
        fileName: fileName,
      );
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  @override
  Future<Failure?> updateChallenge(String leagueId, String? challenge) async {
    try {
      await dataSource.updateChallenge(leagueId, challenge);
      return null;
    } catch (error) {
      return _friendly(error);
    }
  }

  @override
  Future<({League? league, Failure? error})> join(String code) async {
    try {
      final found = await findByCode(code);
      if (found.error != null) {
        return (league: null, error: found.error);
      }
      if (found.league == null || !await dataSource.join(code)) {
        return (
          league: null,
          error: const NotFoundFailure(
            message: 'El código no es válido o la liga ya no existe.',
          ),
        );
      }
      return (league: found.league, error: null);
    } on supabase.PostgrestException catch (e) {
      if (e.code == '23505') {
        return (
          league: null,
          error: const AuthFailure(message: 'Ya eres parte de esta liga.'),
        );
      }
      return (league: null, error: _friendly(e));
    } catch (e) {
      return (league: null, error: _friendly(e));
    }
  }

  @override
  Future<Failure?> leave(String leagueId) async {
    try {
      await dataSource.leave(leagueId);
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  /// Traduce errores de red/RLS del SDK a mensajes legibles. Los errores de la
  /// capacidad de la liga llegan como P0001 (raise del trigger).
  Failure _friendly(Object error) {
    if (error is supabase.PostgrestException) {
      final msg = error.message.toLowerCase();
      if (error.code == 'P0001' && msg.contains('llena')) {
        return const AuthFailure(
          message: 'La liga está completa (máximo 10 miembros).',
        );
      }
      return ServerFailure(message: _friendlyServerMessage(error.message));
    }
    if (error is supabase.AuthException) {
      return AuthFailure(message: _friendlyServerMessage(error.message));
    }
    return ServerFailure(message: _friendlyServerMessage(error.toString()));
  }

  String _friendlyServerMessage(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('failed to decode') ||
        lower.contains('socketexception') ||
        lower.contains('connection refused') ||
        lower.contains('connection reset') ||
        lower.contains('timeout') ||
        lower.contains('timed out') ||
        lower.contains('handshake') ||
        lower.contains('network')) {
      return 'No pudimos conectar con el servidor. Revisa tu conexión e inténtalo de nuevo.';
    }
    if (lower.contains('row-level security') ||
        lower.contains('rls') ||
        lower.contains('policy')) {
      return 'No tienes permiso para hacer eso en esta liga.';
    }
    if (lower.contains('unauthorized') ||
        lower.contains('jwt expired') ||
        lower.contains('invalid jwt') ||
        lower.contains('could not read jwt')) {
      return 'Tu sesión expiró. Inicia sesión de nuevo.';
    }
    return raw;
  }
}

League _leagueFromMap(
  Map<String, dynamic> row, {
  int? memberCount,
  int? myPoints,
  int? myPosition,
}) {
  return League(
    id: row['id'] as String,
    name: row['name'] as String,
    emoji: (row['emoji'] as String?) ?? '🏆',
    iconText: (row['icon_text'] as String?) ?? 'podium',
    photoUrl: row['photo_url'] as String?,
    socialBet: row['social_bet'] as String?,
    code: row['code'] as String,
    ownerId: row['owner_id'] as String,
    maxMembers: (row['max_members'] as num).toInt(),
    createdAt: DateTime.parse(row['created_at'] as String),
    memberCount: memberCount ?? 0,
    myPoints: myPoints,
    myPosition: myPosition,
  );
}

LeagueMember _memberFromMap(Map<String, dynamic> row) {
  final user = (row['users'] as Map?) ?? const <String, dynamic>{};
  final session = row['last_session'] as Map?;
  final award = row['daily_award'] as Map?;
  return LeagueMember(
    position: (row['position'] as num?)?.toInt(),
    legReps: (row['leg_reps'] as num?)?.toInt(),
    chestArmReps: (row['chest_arm_reps'] as num?)?.toInt(),
    coreTotal: (row['core_total'] as num?)?.toInt(),
    figure: BodyFigure.fromStorage(row['body_figure']),
    lastSession: session == null
        ? null
        : (
            exercise: session['exercise'] as String,
            reps: (session['reps'] as num).toInt(),
            endedAt: DateTime.parse(session['ended_at'] as String),
          ),
    dailyAward:
        award == null || ((award['points'] ?? award['reps']) as num) <= 0
        ? null
        : (
            reps: (award['reps'] as num).toInt(),
            points: (award['points'] as num?)?.toInt(),
            day: DateTime.parse(award['day'] as String),
            closed: award['closed'] as bool,
          ),
    userId: row['user_id'] as String,
    displayName: (user['display_name'] as String?) ?? 'Rival',
    alias: user['alias'] as String?,
    photoUrl: user['photo_url'] as String?,
    weeklyPoints: (row['weekly_points'] as num?)?.toInt() ?? 0,
    joinedAt: DateTime.parse(row['joined_at'] as String),
  );
}
