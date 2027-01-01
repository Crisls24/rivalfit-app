import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/league/data/datasources/league_supabase_data_source.dart';
import 'package:rivalfit/features/league/data/repositories/league_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _league = {
  'id': 'liga',
  'name': 'Equipo',
  'code': 'ABC123',
  'owner_id': 'owner',
  'max_members': 10,
  'created_at': '2026-12-01T00:00:00+00:00',
};

void main() {
  late HttpServer server;
  late SupabaseClient client;
  late LeagueRepositoryImpl leagues;
  late bool updated;
  late Object? body;

  setUp(() async {
    updated = true;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final text = await utf8.decoder.bind(request).join();
      body = text.isEmpty ? null : jsonDecode(text);
      final (status, answer) = switch (request.uri.pathSegments.last) {
        'my_leagues_v1' when !updated => (404, {'code': 'PGRST202'}),
        'my_leagues_v1' => (
          200,
          [
            {
              'league': _league,
              'member_count': 4,
              'weekly_points': 30,
              'position': 2,
            },
            {
              'league': {..._league, 'id': 'otra'},
              'member_count': 1,
              'weekly_points': 0,
              'position': 1,
            },
          ],
        ),
        'league_members' => (
          200,
          [
            {'league': _league},
          ],
        ),
        'create_league_v1' => (200, [_league]),
        _ => (500, null),
      };
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(answer));
      await request.response.close();
    });
    final url = 'http://${server.address.host}:${server.port}';
    client = SupabaseClient(url, 'key');
    leagues = LeagueRepositoryImpl(dataSource: _SignedIn(client: client));
  });
  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  test('reads every league with the place in each', () async {
    final result = await leagues.getMyLeagues();
    expect(result.error, isNull);
    expect(result.leagues.map((league) => league.id), ['liga', 'otra']);
    final first = result.leagues.first;
    expect((first.memberCount, first.myPoints, first.myPosition), (4, 30, 2));
  });

  test('a server without the function still lists the leagues', () async {
    updated = false;
    final result = await leagues.getMyLeagues();
    expect(result.error, isNull);
    expect(result.leagues.single.name, 'Equipo');
    expect(result.leagues.single.myPoints, isNull);
  });

  test('creates through the function that allows several', () async {
    final result = await leagues.createLeague('Equipo', socialBet: 'Tacos');
    expect(result.league?.id, 'liga');
    expect(body, {
      'p_name': 'Equipo',
      'p_emoji': '🏆',
      'p_social_bet': 'Tacos',
    });
  });
}

class _SignedIn extends LeagueSupabaseDataSource {
  _SignedIn({super.client});

  @override
  String? get userId => 'me';
}
