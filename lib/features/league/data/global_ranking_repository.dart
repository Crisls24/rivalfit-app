import 'dart:async';
import 'dart:io';

import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models/global_ranking.dart';

/// Error with a message ready to show.
class GlobalRankingException implements Exception {
  const GlobalRankingException(this.message);
  final String message;
}

abstract interface class GlobalRankingRepository {
  Future<GlobalRanking> load();

  /// Null when that person does not show their body.
  Future<GlobalProfile?> profile(String alias);
  Future<void> setVisible(bool visible, {required bool showsBody});
}

class SupabaseGlobalRankingRepository implements GlobalRankingRepository {
  SupabaseGlobalRankingRepository({SupabaseClient? client}) : _given = client;

  static const _timeout = Duration(seconds: 20);
  final SupabaseClient? _given;
  SupabaseClient get _client => _given ?? Supabase.instance.client;

  @override
  Future<GlobalRanking> load() => _guard(() async {
    final data = await _client
        .rpc('global_weekly_ranking_v2')
        .timeout(_timeout);
    return GlobalRanking.fromMap(data as Map<String, dynamic>);
  });

  @override
  Future<GlobalProfile?> profile(String alias) => _guard(() async {
    final data = await _client
        .rpc('global_profile_v2', params: {'p_alias': alias})
        .timeout(_timeout);
    return data == null
        ? null
        : GlobalProfile.fromMap(data as Map<String, dynamic>);
  }, failure: 'No pudimos cargar su perfil. Inténtalo de nuevo.');

  @override
  Future<void> setVisible(bool visible, {required bool showsBody}) => _guard(
    () => _client
        .rpc(
          'set_global_ranking_visible_v2',
          params: {'p_visible': visible, 'p_shows_body': showsBody},
        )
        .timeout(_timeout),
  );

  Future<T> _guard<T>(
    Future<T> Function() request, {
    String failure = 'No pudimos cargar el ranking. Inténtalo de nuevo.',
  }) async {
    try {
      return await request();
    } on PostgrestException catch (error) {
      throw GlobalRankingException(
        error.code == 'PGRST202'
            ? 'El ranking global todavía no está disponible.'
            : failure,
      );
    } on Exception catch (error) {
      final offline = error is TimeoutException || error is IOException;
      throw GlobalRankingException(
        offline
            ? 'No pudimos conectar con el servidor. Revisa tu conexión.'
            : failure,
      );
    }
  }
}

/// Invented people for LEAGUE_DEMO_DATA.
class DemoGlobalRankingRepository implements GlobalRankingRepository {
  bool? _visible;
  bool? _showsBody;

  static const _people = [
    ('Kaiser', 1840, 100000),
    ('Valkiria', 1615, 60000),
    ('Brute', 1490, 35000),
    ('Onix', 1385, 20000),
    ('Lobo', 1240, 5000),
    ('Tauro', 1175, 10000),
    ('Centella', 1090, 1000),
    ('Fénix', 1022, 2000),
    ('Mantis', 968, 500),
    ('Hydra', 915, 35000),
    ('Rayo', 874, 2000),
    ('Zafiro', 850, 5000),
  ];

  @override
  Future<GlobalRanking> load() async => GlobalRanking(
    visible: _visible,
    showsBody: _showsBody,
    alias: 'alexr',
    top: [
      for (final (index, (alias, points, reps)) in _people.indexed)
        GlobalRival(
          place: index + 1,
          alias: alias,
          points: points,
          rankFrom: reps,
        ),
    ],
    me: _visible == true
        ? const GlobalRival(
            place: 47,
            alias: 'alexr',
            points: 312,
            rankFrom: 500,
            isMe: true,
          )
        : null,
    above: _visible == true ? (alias: 'Nox', points: 325) : null,
  );

  @override
  Future<GlobalProfile?> profile(String alias) async {
    final index = _people.indexWhere((person) => person.$1 == alias);
    if (index < 0 && _showsBody != true) return null;
    // Someone who prefers not to show it.
    if (index == 4) return null;
    return GlobalProfile(
      figure: index.isOdd ? BodyFigure.female : BodyFigure.male,
      squats: const [41280, 10450, 1360][index % 3],
      pushUps: const [20115, 2740, 5210][index % 3],
      crunches: const [3900, 320, 150][index % 3],
      plankSeconds: const [5400, 610, 45][index % 3],
    );
  }

  @override
  Future<void> setVisible(bool visible, {required bool showsBody}) async {
    _visible = visible;
    _showsBody = showsBody;
  }
}
