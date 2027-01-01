import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/data/datasources/training_session_supabase_remote.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/domain/repositories/training_session_remote.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Checks the calls against the contract of infra/sql/core_sessions_v1.sql.
void main() {
  const owner = '00000000-0000-4000-8000-00000000000a';
  late HttpServer server;
  late SupabaseClient client;
  final calls = <String, Map<String, dynamic>>{};
  late DateTime? serverNow;
  var refuse = false;
  var hasPoints = true;

  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

  setUp(() async {
    calls.clear();
    serverNow = DateTime.utc(2026, 12, 31);
    refuse = false;
    hasPoints = true;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final name = request.uri.pathSegments.last;
      if (body.isNotEmpty) calls[name] = jsonDecode(body);
      final id = calls[name]?['p_id'];
      request.response.headers.removeAll(HttpHeaders.dateHeader);
      if (serverNow case final date?) request.response.headers.date = date;
      if (refuse && name.startsWith('submit_')) {
        request.response
          ..statusCode = HttpStatus.badRequest
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'code': '22023', 'message': 'Invalid session'}));
        await request.response.close();
        return;
      }
      if (name == 'my_session_points_v1' && !hasPoints) {
        request.response
          ..statusCode = HttpStatus.notFound
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'code': 'PGRST202', 'message': 'not found'}));
        await request.response.close();
        return;
      }
      request.response
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode(switch (name) {
            'submit_core_session_v1' => {'session_id': id, 'status': 'stored'},
            'my_session_points_v1' => 24,
            'sessions' when !hasPoints => [
              {'league_id': 'liga', 'verified_reps': 12},
            ],
            'my_core_sessions_v1' => [
              {
                'id': '10000000-0000-4000-8000-000000000001',
                'exercise_type': 'plancha',
                'rules_version': 'plancha-v1',
                'started_at': '2026-12-01T09:00:00.123456+00:00',
                'completed_at': '2026-12-01T09:01:00.123456+00:00',
                'active_duration_us': 50000000,
                'reps': 0,
                'hold_duration_us': 45000001,
              },
            ],
            _ => <Object>[],
          }),
        );
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'anon',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final expires = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    final token =
        '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
        '${part({'sub': owner, 'exp': expires})}.${part('x')}';
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': token,
        'refresh_token': 'r',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': expires,
        'user': {
          'id': owner,
          'aud': 'authenticated',
          'app_metadata': <String, dynamic>{},
          'user_metadata': <String, dynamic>{},
          'created_at': '2026-12-01T00:00:00Z',
        },
      }),
    );
  });
  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  test('a restored plank is sent back with the same data', () async {
    final remote = TrainingSessionSupabaseRemote(client, enabled: true);
    final record = (await remote.fetchHistory(owner)).single;
    expect(record.state, SavedSessionState.personal);
    expect(record.synced, isTrue);
    expect(record.result.exerciseId, TrainingMovement.plank.id);

    await remote.submit(record);
    expect(calls.keys, {'my_core_sessions_v1', 'submit_core_session_v1'});
    expect(calls['submit_core_session_v1'], {
      'p_id': '10000000-0000-4000-8000-000000000001',
      'p_owner': owner,
      'p_exercise': 'plancha',
      'p_rules': 'plancha-v1',
      'p_source': 'camera',
      'p_started_at': '2026-12-01T09:00:00.123456Z',
      'p_ended_at': '2026-12-01T09:01:00.123456Z',
      'p_active_us': 50000000,
      'p_reps': 0,
      'p_hold_us': 45000001,
    });
  });

  test('points come from the server, or one per rep on older ones', () async {
    final remote = TrainingSessionSupabaseRemote(client);
    Future<int> points() =>
        remote.leaguePoints(ownerId: owner, sessionId: 'serie');
    expect(await points(), 24);
    hasPoints = false;
    expect(await points(), 12);
  });

  SavedTrainingSession squats(DateTime end) => SavedTrainingSession(
    ownerId: owner,
    state: SavedSessionState.pending,
    result: TrainingSessionResult(
      sessionId: '10000000-0000-4000-8000-000000000002',
      exerciseId: TrainingMovement.squat.id,
      rulesVersion: TrainingMovement.squat.rulesVersion,
      source: TrainingSource.camera,
      startedAtUtc: end.subtract(const Duration(minutes: 1)),
      endedAtUtc: end,
      activeDuration: const Duration(seconds: 50),
      validReps: 5,
    ),
  );

  test('a set from the future is not sent until its time', () async {
    final remote = TrainingSessionSupabaseRemote(client, enabled: true);
    await expectLater(
      remote.submit(squats(DateTime.utc(2026, 12, 31, 2))),
      throwsA(
        isA<TrainingSessionTooEarly>().having(
          (early) => early.wait,
          'wait',
          const Duration(hours: 2) - const Duration(seconds: 1),
        ),
      ),
    );
    expect(calls, isEmpty);
  });

  test('a refusal is final only when the clock is not the reason', () async {
    refuse = true;
    final remote = TrainingSessionSupabaseRemote(client, enabled: true);
    final set = squats(DateTime.utc(2026, 12, 30));
    await expectLater(
      remote.submit(set),
      throwsA(isA<TrainingSessionRejected>()),
    );
    serverNow = null;
    await expectLater(remote.submit(set), throwsA(isA<PostgrestException>()));
  });

  test('a server out of reach is told apart from a refusal', () async {
    await server.close(force: true);
    final remote = TrainingSessionSupabaseRemote(client, enabled: true);
    await expectLater(
      remote.submit(squats(DateTime.utc(2026, 12, 30))),
      throwsA(isA<TrainingSessionUnreachable>()),
    );
  });
}
