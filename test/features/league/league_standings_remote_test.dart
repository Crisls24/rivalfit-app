import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;
import 'package:rivalfit/features/league/data/datasources/league_supabase_data_source.dart';
import 'package:rivalfit/features/league/data/repositories/league_repository_impl.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Run with --dart-define=LEAGUE_WEEKLY_RANKING_ENABLED=true, like the release.
void main() {
  const enabled = bool.fromEnvironment('LEAGUE_WEEKLY_RANKING_ENABLED');
  const v4 = 'league_standings_v4';
  const v3 = 'league_standings_v3', v2 = 'league_standings_v2';

  /// Answers only the [installed] functions and returns what was called.
  Future<(LeagueMember?, String?, List<String>)> read(
    Set<String> installed,
  ) async {
    final calls = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await request.drain<void>();
      final name = request.uri.pathSegments.last;
      calls.add(name);
      final found = installed.contains(name);
      request.response
        ..statusCode = found ? HttpStatus.ok : HttpStatus.notFound
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode(
            found
                ? [
                    {
                      'user_id': 'b',
                      'weekly_points': 4,
                      'joined_at': '2026-12-01T00:00:00+00:00',
                      'users': {'display_name': 'Beto'},
                      'position': 1,
                      'leg_reps': 4,
                      'chest_arm_reps': 0,
                      if (name != v2) 'core_total': 70,
                      if (name == v4) 'body_figure': 'female',
                    },
                  ]
                : {'code': 'PGRST202', 'message': 'not found'},
          ),
        );
      await request.response.close();
    });
    final client = SupabaseClient(
      'http://${server.address.host}:${server.port}',
      'key',
    );
    final result = await LeagueRepositoryImpl(
      dataSource: LeagueSupabaseDataSource(client: client),
    ).getRanking('liga');
    await client.dispose();
    await server.close(force: true);
    return (result.items.singleOrNull, result.error?.message, calls);
  }

  test('reads the figure and core total, or older standings', () async {
    final (member, error, calls) = await read({v4, v3, v2});
    expect((member?.coreTotal, member?.figure), (70, BodyFigure.female));
    expect(error, null);
    expect(calls, [v4]);

    final (previous, previousError, previousCalls) = await read({v3, v2});
    expect((previous?.coreTotal, previous?.figure), (70, null));
    expect(previousError, null);
    expect(previousCalls, [v4, v3]);

    final (old, oldError, oldCalls) = await read({v2});
    expect((old?.userId, old?.coreTotal), ('b', null));
    expect(oldError, null);
    expect(oldCalls, [v4, v3, v2]);
  }, skip: !enabled);
}
