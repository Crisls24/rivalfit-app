import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/league/data/datasources/league_supabase_data_source.dart';
import 'package:rivalfit/features/league/data/repositories/league_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  /// Joins 'ABC123' with [answer] as the server's reply to the join itself.
  Future<(String?, Failure?, List<String>)> join(
    Object answer, {
    int status = HttpStatus.ok,
    bool exists = true,
  }) async {
    final calls = <String>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final name = request.uri.pathSegments.last;
      calls.add(name);
      final joining = name == 'join_league_by_code_v2';
      if (name.contains('by_code_v')) {
        expect(jsonDecode(body), {'p_code': 'ABC123'});
      }
      request.response
        ..statusCode = joining ? status : HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode(switch (name) {
            'join_league_by_code_v2' => answer,
            'find_league_by_code_v1' => [if (exists) _league],
            _ => 2,
          }),
        );
      await request.response.close();
    });
    final client = SupabaseClient(
      'http://${server.address.host}:${server.port}',
      'key',
    );
    final result = await LeagueRepositoryImpl(
      dataSource: LeagueSupabaseDataSource(client: client),
    ).join('ABC123');
    await client.dispose();
    await server.close(force: true);
    return (result.league?.name, result.error, calls);
  }

  test('joins with the code and never with the league id', () async {
    final (name, error, calls) = await join([_league]);
    expect((name, error), ('Equipo', null));
    expect(calls, [
      'find_league_by_code_v1',
      'league_member_count',
      'join_league_by_code_v2',
    ]);
  });

  test('an unknown code never tries to join', () async {
    final (_, error, calls) = await join([_league], exists: false);
    expect(error, isA<NotFoundFailure>());
    expect(calls, ['find_league_by_code_v1']);
  });

  test(
    'keeps the messages for a lost code, a full or a repeated league',
    () async {
      final (_, lost, _) = await join(<Object>[]);
      expect(lost, isA<NotFoundFailure>());

      final (_, full, _) = await join({
        'code': 'P0001',
        'message': 'La liga x esta llena (maximo 10 miembros)',
      }, status: HttpStatus.badRequest);
      expect(full?.message, 'La liga está completa (máximo 10 miembros).');

      final (_, repeated, _) = await join({
        'code': '23505',
        'message': 'duplicate key value',
      }, status: HttpStatus.conflict);
      expect(repeated?.message, 'Ya eres parte de esta liga.');

      const limit = 'Ya estás en 3 ligas, que es el máximo. Sal de una.';
      final (_, tooMany, _) = await join({
        'code': 'RF003',
        'message': limit,
      }, status: HttpStatus.badRequest);
      expect(tooMany?.message, limit);
    },
  );
}

const _league = {
  'id': 'liga',
  'name': 'Equipo',
  'code': 'ABC123',
  'owner_id': 'owner',
  'max_members': 10,
  'created_at': '2026-12-01T00:00:00+00:00',
};
