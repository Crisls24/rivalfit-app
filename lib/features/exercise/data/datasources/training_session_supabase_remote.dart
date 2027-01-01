import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/saved_training_session.dart';
import '../../domain/models/training_session.dart';
import '../../domain/repositories/training_session_remote.dart';

class TrainingSessionSupabaseRemote implements TrainingSessionRemote {
  final SupabaseClient client;
  @override
  final bool enabled;

  TrainingSessionSupabaseRemote(this.client, {this.enabled = false});

  @override
  Future<List<SavedTrainingSession>> fetchHistory(String ownerId) async {
    const pageSize = 200;
    final records = <SavedTrainingSession>[];
    String? cursor;
    while (true) {
      if (client.auth.currentUser?.id != ownerId) {
        throw StateError('Session owner is not authenticated');
      }
      var query = client
          .from('sessions')
          .select(
            'id,user_id,exercise_type,rules_version,platform,started_at,completed_at,active_duration_us,verified_reps',
          )
          .eq('user_id', ownerId)
          .eq('platform', TrainingSource.camera.name)
          .inFilter('rules_version', const [
            SquatSessionRules.version,
            'lagartijas-v1',
          ]);
      if (cursor != null) query = query.gt('id', cursor);
      final page = await query
          .order('id', ascending: true)
          .limit(pageSize)
          .timeout(const Duration(seconds: 12));
      for (final row in page) {
        final movement = TrainingMovement.forId(row['exercise_type'] as String);
        if (row['user_id'] != ownerId ||
            movement == null ||
            row['rules_version'] != movement.rulesVersion) {
          continue;
        }
        final result = TrainingSessionResult.fromJson({
          'session_id': row['id'],
          'exercise_id': row['exercise_type'],
          'rules_version': row['rules_version'],
          'source': row['platform'],
          'started_at': row['started_at'],
          'ended_at': row['completed_at'],
          'active_duration_us': row['active_duration_us'],
          'valid_reps': row['verified_reps'],
        });
        if (result.eligibleForSubmission) {
          records.add(
            SavedTrainingSession(
              ownerId: ownerId,
              result: result,
              state: SavedSessionState.confirmed,
            ),
          );
        }
      }
      if (page.length < pageSize) break;
      cursor = page.last['id'] as String;
    }
    return records..addAll(await _fetchPersonal(ownerId));
  }

  Future<List<SavedTrainingSession>> _fetchPersonal(String ownerId) async {
    const pageSize = 200;
    final records = <SavedTrainingSession>[];
    String? cursor;
    while (true) {
      if (client.auth.currentUser?.id != ownerId) {
        throw StateError('Session owner is not authenticated');
      }
      final page = await client
          .rpc<List<dynamic>>(
            'my_core_sessions_v1',
            params: {'p_after': cursor},
          )
          .timeout(const Duration(seconds: 12));
      for (final row in page) {
        final result = TrainingSessionResult.fromJson({
          'session_id': row['id'],
          'exercise_id': row['exercise_type'],
          'rules_version': row['rules_version'],
          'source': TrainingSource.camera.name,
          'started_at': row['started_at'],
          'ended_at': row['completed_at'],
          'active_duration_us': row['active_duration_us'],
          'valid_reps': row['reps'],
          'hold_duration_us': row['hold_duration_us'],
        });
        if (!result.eligibleForPersonalSync) continue;
        records.add(
          SavedTrainingSession(
            ownerId: ownerId,
            result: result,
            state: SavedSessionState.personal,
            synced: true,
          ),
        );
      }
      if (page.length < pageSize) return records;
      cursor = page.last['id'] as String;
    }
  }

  @override
  Future<void> submit(SavedTrainingSession session) async {
    if (!enabled || client.auth.currentUser?.id != session.ownerId) {
      throw StateError('Session owner is not authenticated');
    }
    final result = session.result;
    final personal = result.eligibleForPersonalSync;
    if (!result.eligibleForSubmission && !personal) {
      throw const TrainingSessionRejected();
    }
    final serverNow = await _serverTime();
    if (serverNow != null && result.endedAtUtc.isAfter(serverNow)) {
      throw TrainingSessionTooEarly(result.endedAtUtc.difference(serverNow));
    }
    const pushUp = TrainingMovement.pushUp;
    final isPushUp =
        result.exerciseId == pushUp.id &&
        result.rulesVersion == pushUp.rulesVersion;
    try {
      final response = await client
          .rpc(
            personal
                ? 'submit_core_session_v1'
                : isPushUp
                ? 'submit_push_up_session_v1'
                : 'submit_training_session_v1',
            params: {
              'p_id': result.sessionId,
              'p_owner': session.ownerId,
              if (!isPushUp) ...{
                'p_exercise': result.exerciseId,
                'p_rules': result.rulesVersion,
              },
              'p_source': result.source.name,
              'p_started_at': result.startedAtUtc.toIso8601String(),
              'p_ended_at': result.endedAtUtc.toIso8601String(),
              'p_active_us': result.activeDuration.inMicroseconds,
              'p_reps': result.validReps,
              if (personal) 'p_hold_us': result.holdDuration.inMicroseconds,
            },
          )
          .timeout(const Duration(seconds: 20));
      if (response is! Map ||
          response['session_id'] != result.sessionId ||
          response['status'] != 'stored') {
        throw StateError('Invalid session receipt');
      }
    } on PostgrestException catch (error) {
      // Without the server's time the reason may be the phone's clock.
      if (serverNow != null &&
          (error.code == '22023' || error.code == '23514')) {
        throw const TrainingSessionRejected();
      }
      rethrow;
    } on AuthRetryableFetchException {
      throw const TrainingSessionUnreachable();
    } on IOException {
      throw const TrainingSessionUnreachable();
    } on TimeoutException {
      throw const TrainingSessionUnreachable();
    }
  }

  /// Points the set gave in the league, 0 when it counts for none.
  Future<int> leaguePoints({
    required String ownerId,
    required String sessionId,
  }) async {
    try {
      final points = await client
          .rpc<num>('my_session_points_v1', params: {'p_id': sessionId})
          .timeout(const Duration(seconds: 12));
      return points.toInt();
    } on PostgrestException catch (error) {
      // Servers without the function give 1 point per rep.
      if (error.code != 'PGRST202') rethrow;
    }
    // A crunch or plank set is not in this table: it gave no points.
    final row = await client
        .from('sessions')
        .select('league_id, verified_reps')
        .eq('id', sessionId)
        .eq('user_id', ownerId)
        .maybeSingle()
        .timeout(const Duration(seconds: 12));
    if (row == null || row['league_id'] == null) return 0;
    return (row['verified_reps'] as num).toInt();
  }

  /// The server's clock, or null if its answer does not say. Results keep the
  /// phone's times: this only decides when they can be sent.
  Future<DateTime?> _serverTime() async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final response = await http
          .headUrl(Uri.parse(client.rest.url))
          .then((request) => request.close())
          .timeout(const Duration(seconds: 12));
      // The header has no fraction of a second.
      return response.headers.date?.toUtc().add(const Duration(seconds: 1));
    } on IOException {
      throw const TrainingSessionUnreachable();
    } on TimeoutException {
      throw const TrainingSessionUnreachable();
    } finally {
      http.close(force: true);
    }
  }
}
