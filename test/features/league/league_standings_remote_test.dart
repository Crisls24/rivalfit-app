import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/league/data/datasources/league_supabase_data_source.dart';
import 'package:rivalfit/features/league/data/repositories/league_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Run with --dart-define=LEAGUE_WEEKLY_RANKING_ENABLED=true, like the release.
void main() {
  const enabled = bool.fromEnvironment('LEAGUE_WEEKLY_RANKING_ENABLED');
  const v3 = 'league_standings_v3', v2 = 'league_standings_v2';

  /// Answers only the [installed] functions and returns what was called.
  Future<(int?, String?, List<String>)> read(Set<String> installed) async {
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
                      if (name == v3) 'core_total': 70,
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
    return (result.items.singleOrNull?.coreTotal, result.error?.message, calls);
  }

  test('reads the core total, or the older standings without it', () async {
    final (total, error, calls) = await read({v3, v2});
    expect((total, error), (70, null));
    expect(calls, [v3]);

    final (none, oldError, oldCalls) = await read({v2});
    expect((none, oldError), (null, null));
    expect(oldCalls, [v3, v2]);
  }, skip: !enabled);
}
