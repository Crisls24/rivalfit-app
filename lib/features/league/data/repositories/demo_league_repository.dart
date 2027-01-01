import 'dart:typed_data';

import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/domain/repositories/league_repository.dart';

class DemoLeagueRepository implements LeagueRepository {
  DemoLeagueRepository(
    this._currentUserId, {
    this._asMember = const bool.fromEnvironment('LEAGUE_DEMO_MEMBER'),
  });

  final String? Function() _currentUserId;
  final bool _asMember;
  bool _joined = true;
  Uint8List? _photoBytes;
  String? _challenge = 'El equipo intenta sumar 350 repeticiones esta semana';
  final DateTime _createdAt = DateTime.now().subtract(const Duration(days: 6));

  String get _userId {
    final id = _currentUserId();
    return id == null || id.isEmpty ? 'demo-me' : id;
  }

  League get _league => League(
    id: 'demo-league',
    name: 'Escuadra Rival',
    code: 'DEMO42',
    ownerId: _asMember ? 'demo-kevin' : _userId,
    maxMembers: 10,
    memberCount: 5,
    createdAt: _createdAt,
    emoji: '🔥',
    socialBet: _challenge,
    photoBytes: _photoBytes,
    isDemo: true,
  );

  List<LeagueMember> get _ranking {
    final now = DateTime.now();
    return [
      LeagueMember(
        userId: 'demo-kevin',
        displayName: 'Kevin Ruiz',
        alias: 'kevinr',
        weeklyPoints: 101,
        position: 1,
        legReps: 48,
        chestArmReps: 53,
        lastSession: (exercise: 'lagartijas', reps: 24, endedAt: now),
        dailyAward: (
          reps: 42,
          points: null,
          day: DateTime(now.year, now.month, now.day),
          closed: false,
        ),
        joinedAt: _asMember
            ? _createdAt
            : _createdAt.add(const Duration(days: 1)),
      ),
      LeagueMember(
        userId: _userId,
        displayName: 'Alex Reyes',
        alias: 'alexr',
        weeklyPoints: 100,
        position: 2,
        legReps: 64,
        chestArmReps: 36,
        lastSession: (
          exercise: 'sentadillas',
          reps: 30,
          endedAt: now.subtract(const Duration(minutes: 40)),
        ),
        joinedAt: _asMember
            ? _createdAt.add(const Duration(days: 1))
            : _createdAt,
      ),
      LeagueMember(
        userId: 'demo-mari',
        displayName: 'Mari Torres',
        alias: 'maritorres_entrena',
        figure: BodyFigure.female,
        weeklyPoints: 100,
        position: 2,
        legReps: 35,
        chestArmReps: 65,
        lastSession: (
          exercise: 'lagartijas',
          reps: 28,
          endedAt: now.subtract(const Duration(hours: 5)),
        ),
        joinedAt: _createdAt.add(const Duration(days: 2)),
      ),
      LeagueMember(
        userId: 'demo-diego',
        displayName: 'Diego Pérez',
        alias: 'diegop',
        weeklyPoints: 26,
        position: 4,
        legReps: 20,
        chestArmReps: 6,
        lastSession: (
          exercise: 'sentadillas',
          reps: 20,
          endedAt: now.subtract(const Duration(days: 1)),
        ),
        joinedAt: _createdAt.add(const Duration(days: 3)),
      ),
      LeagueMember(
        userId: 'demo-ana',
        displayName: 'Ana Soto',
        alias: 'anas',
        figure: BodyFigure.female,
        weeklyPoints: 0,
        position: 5,
        joinedAt: _createdAt.add(const Duration(days: 4)),
      ),
    ];
  }

  @override
  Future<Failure?> updateChallenge(String leagueId, String? challenge) async {
    if (leagueId != _league.id || !_joined || _asMember) {
      return const AuthFailure(
        message: 'Solo el creador puede editar el reto.',
      );
    }
    _challenge = challenge;
    return null;
  }

  @override
  Future<({List<League> leagues, Failure? error})> getMyLeagues() async =>
      (leagues: [if (_joined) _league], error: null);

  @override
  Future<({League? league, Failure? error})> findByCode(String code) async => (
    league: code.trim().toUpperCase() == _league.code ? _league : null,
    error: null,
  );

  @override
  Future<({List<LeagueMember> items, Failure? error})> getRanking(
    String leagueId,
  ) async => (
    items: _joined && leagueId == _league.id ? _ranking : <LeagueMember>[],
    error: null,
  );

  @override
  Future<({League? league, Failure? error})> createLeague(
    String name, {
    String emoji = '🏆',
    String? socialBet,
  }) async {
    _joined = true;
    return (league: _league, error: null);
  }

  @override
  Future<Failure?> uploadLeaguePhoto({
    required String leagueId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (leagueId != _league.id || !_joined || _asMember) {
      return const AuthFailure(
        message: 'Solo el creador puede cambiar la imagen.',
      );
    }
    _photoBytes = bytes;
    return null;
  }

  @override
  Future<({League? league, Failure? error})> join(String code) async {
    final found = await findByCode(code);
    if (found.league == null) {
      return (
        league: null,
        error: const NotFoundFailure(
          message: 'El código no es válido o la liga ya no existe.',
        ),
      );
    }
    _joined = true;
    return found;
  }

  @override
  Future<Failure?> leave(String leagueId) async {
    _joined = false;
    return null;
  }
}
