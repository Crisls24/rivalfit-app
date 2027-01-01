import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/league/data/global_ranking_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

void main() {
  test('reads the server answer and explains a missing function', () async {
    Map<String, dynamic>? body = {
      'visible': true,
      'shows_body': false,
      'alias': 'cris',
      'top': [
        {
          'place': 1,
          'alias': 'ana',
          'photo_url': null,
          'rank_from': 1000,
          'points': 9,
          'me': false,
        },
      ],
      'me': null,
      'above': null,
    };
    final requests = <(String, String)>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final sent = await utf8.decoder.bind(request).join();
      requests.add((request.uri.pathSegments.last, sent));
      request.response
        ..statusCode = body == null ? 404 : 200
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body ?? {'code': 'PGRST202', 'message': 'x'}));
      await request.response.close();
    });
    final client = SupabaseClient('http://127.0.0.1:${server.port}', 'key');
    addTearDown(() async {
      await client.dispose();
      await server.close(force: true);
    });
    final repository = SupabaseGlobalRankingRepository(client: client);
    final ranking = await repository.load();
    expect((ranking.visible, ranking.alias, ranking.me), (true, 'cris', null));
    expect(
      (ranking.top.single.alias, ranking.top.single.rankFrom),
      ('ana', 1000),
    );

    expect(ranking.showsBody, isFalse);
    expect(requests.single.$1, 'global_weekly_ranking_v2');

    body = {
      'figure': null,
      'squats': 500,
      'push_ups': 50,
      'crunches': 7,
      'plank_seconds': 61,
    };
    final profile = await repository.profile('ana');
    expect(requests.last, ('global_profile_v2', '{"p_alias":"ana"}'));
    expect((profile!.figure, profile.squats), (null, 500));
    expect(
      (profile.pushUps, profile.crunches, profile.plankSeconds),
      (50, 7, 61),
    );

    await repository.setVisible(true, showsBody: false);
    expect(requests.last, (
      'set_global_ranking_visible_v2',
      '{"p_visible":true,"p_shows_body":false}',
    ));

    body = null;
    await expectLater(
      repository.load(),
      throwsA(
        isA<GlobalRankingException>().having(
          (error) => error.message,
          'message',
          contains('todavía no está disponible'),
        ),
      ),
    );
  });
}
