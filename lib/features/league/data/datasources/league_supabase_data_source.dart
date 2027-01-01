import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a las tablas de ligas y al bucket 'avatars' de Supabase (PRD RF-7).
/// Todo funciona bajo la RLS del backend: los miembros solo ven sus propias
/// ligas, y las demas solo se encuentran con su codigo de invitacion. Las fotos de
/// liga se suben al mismo bucket de avatares (ya configurado) bajo
/// `public/<uid>/league_*`, reutilizando su policy de insert autenticado.
class LeagueSupabaseDataSource {
  /// Si el servidor no responde en ese plazo, la llamada aborta con un error
  /// amigable en lugar de dejar el spinner girando para siempre.
  static const _requestTimeout = Duration(seconds: 20);

  final SupabaseClient _client;

  LeagueSupabaseDataSource({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  @visibleForTesting
  String? get userId => _client.auth.currentUser?.id;

  /// Ligas del usuario autenticado, de la mas antigua a la mas nueva. Cada fila
  /// trae `league` y, si el servidor ya los da, `member_count`,
  /// `weekly_points` y `position`.
  Future<List<Map<String, dynamic>>> getMyLeagues() async {
    final uid = userId;
    if (uid == null) {
      throw const AuthException('No autenticado');
    }
    try {
      final rows = await _client
          .rpc<List<dynamic>>('my_leagues_v1')
          .timeout(_requestTimeout);
      return List<Map<String, dynamic>>.from(rows);
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202') rethrow;
    }
    return _client
        .from('league_members')
        .select('league:leagues(*)')
        .eq('user_id', uid)
        .order('joined_at', ascending: true)
        .timeout(_requestTimeout);
  }

  /// Busca una liga por su codigo de invitacion (6 caracteres, case-insensitive).
  /// Devuelve null si el codigo no existe.
  Future<Map<String, dynamic>?> findByCode(String code) async {
    final rows = await _client
        .rpc<List<dynamic>>('find_league_by_code_v1', params: {'p_code': code})
        .timeout(_requestTimeout);
    return rows.firstOrNull as Map<String, dynamic>?;
  }

  /// Numero de miembros de una liga (funcion security definer para que el
  /// enlace de invitacion pueda mostrarlo sin romper la RLS de league_members).
  Future<int> memberCount(String leagueId) async {
    final result = await _client
        .rpc('league_member_count', params: {'lid': leagueId})
        .timeout(_requestTimeout);
    return (result as num).toInt();
  }

  /// Ranking de la liga ordenado por puntos semanales desc (empatados: antes
  /// quien se unio primero).
  Future<List<Map<String, dynamic>>> getRanking(String leagueId) async {
    if (const bool.fromEnvironment('LEAGUE_WEEKLY_RANKING_ENABLED')) {
      // Older deployments lack the newest functions: v4 adds the figure, v3 the
      // core total, and v1 still provides the roster and weekly points.
      for (final standings in [
        'league_standings_v4',
        'league_standings_v3',
        'league_standings_v2',
      ]) {
        try {
          final rows = await _client
              .rpc(standings, params: {'p_league': leagueId})
              .timeout(_requestTimeout);
          return List<Map<String, dynamic>>.from(rows as List);
        } on PostgrestException catch (error) {
          if (error.code != 'PGRST202') rethrow;
        }
      }
      final rows = await _client
          .rpc('league_weekly_ranking_v1', params: {'p_league': leagueId})
          .timeout(_requestTimeout);
      return List<Map<String, dynamic>>.from(rows as List);
    }
    final rows = await _client
        .from('league_members')
        .select(
          'league_id, user_id, weekly_points, joined_at, '
          'users(display_name, alias, photo_url)',
        )
        .eq('league_id', leagueId)
        .order('weekly_points', ascending: false)
        .order('joined_at', ascending: true)
        .timeout(_requestTimeout);
    return rows;
  }

  /// Crea una liga. El codigo de invitacion y el owner los resuelve el backend
  /// (triggers set_league_code / add_owner_as_member), igual que el maximo de
  /// ligas por persona. La foto de grupo se
  /// sube despues via [uploadLeaguePhoto] (necesita el id de la liga).
  Future<Map<String, dynamic>> createLeague(
    String name, {
    String emoji = '🏆',
    String? socialBet,
  }) async {
    final rows = await _client
        .rpc<List<dynamic>>(
          'create_league_v1',
          params: {'p_name': name, 'p_emoji': emoji, 'p_social_bet': socialBet},
        )
        .timeout(_requestTimeout);
    return rows.single as Map<String, dynamic>;
  }

  /// Sube la foto de grupo al bucket 'avatars' (ruta propia: `public/<uid>/`
  /// `league_<liga>_<ts>.<ext>`) y guarda la URL publica en la fila de la liga.
  /// Mismo patron que uploadAvatar del perfil.
  Future<void> uploadLeaguePhoto({
    required String leagueId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final uid = userId;
    if (uid == null) {
      throw const AuthException('No autenticado');
    }
    final ext = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : 'jpg';
    final path =
        'public/$uid/league_${leagueId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _client.storage
        .from('avatars')
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: false),
        );
    final url = _client.storage.from('avatars').getPublicUrl(path);
    final updated = await _client
        .from('leagues')
        .update({'photo_url': url})
        .eq('id', leagueId)
        .eq('owner_id', uid)
        .select('id')
        .maybeSingle()
        .timeout(_requestTimeout);
    if (updated == null) {
      throw const AuthException('Solo el creador puede cambiar la imagen.');
    }
  }

  Future<void> updateChallenge(String leagueId, String? challenge) async {
    final uid = userId;
    if (uid == null) throw const AuthException('No autenticado');
    final updated = await _client
        .from('leagues')
        .update({'social_bet': challenge})
        .eq('id', leagueId)
        .eq('owner_id', uid)
        .select('id')
        .maybeSingle()
        .timeout(_requestTimeout);
    if (updated == null) {
      throw const AuthException('Solo el creador puede editar el reto.');
    }
  }

  /// Une al usuario autenticado a la liga por su codigo. Devuelve false si el
  /// codigo ya no existe. La capacidad la valida `trg_league_capacity` (igual
  /// si ya es miembro: unique league_id+user_id) y el maximo de ligas por
  /// persona `trg_members_user_limit`. La v1 es de las versiones anteriores de
  /// la app y solo admite una liga.
  Future<bool> join(String code) async {
    final rows = await _client
        .rpc<List<dynamic>>('join_league_by_code_v2', params: {'p_code': code})
        .timeout(_requestTimeout);
    return rows.isNotEmpty;
  }

  /// Saca al usuario autenticado de la liga (tambien envia la confirmacion para
  /// que PostgREST aplique la policy de delete de la fila propia).
  Future<void> leave(String leagueId) async {
    final uid = userId;
    if (uid == null) {
      throw const AuthException('No autenticado');
    }
    await _client
        .from('league_members')
        .delete()
        .eq('league_id', leagueId)
        .eq('user_id', uid)
        .timeout(_requestTimeout);
  }
}
