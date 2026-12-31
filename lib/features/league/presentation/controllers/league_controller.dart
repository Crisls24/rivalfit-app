import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/features/league/data/datasources/league_file_store.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/domain/repositories/league_repository.dart';

enum LeagueStatus { idle, loading, loaded, error }

class LeagueState {
  final LeagueStatus status;

  /// Liga del usuario (null = sin liga).
  final League? league;

  /// Clasificacion de la liga (weekly_points desc).
  final List<LeagueMember> ranking;

  final String? errorMessage;
  final String? rankingError;
  final bool rankingLoading;
  final String? photoError;

  /// The last refresh failed, but the league on screen is still usable.
  final String? refreshError;

  /// Codigo de invitacion recibido por deep link mientras no habia sesion.
  /// Se consume al abrir la pagina /join/:code.
  final String? pendingJoinCode;

  /// True mientras una invitacion se esta procesando.
  final bool joinInProgress;

  const LeagueState({
    this.status = LeagueStatus.idle,
    this.league,
    this.ranking = const [],
    this.errorMessage,
    this.rankingError,
    this.rankingLoading = false,
    this.photoError,
    this.refreshError,
    this.pendingJoinCode,
    this.joinInProgress = false,
  });

  LeagueState copyWith({
    LeagueStatus? status,
    Object? league = _unset,
    List<LeagueMember>? ranking,
    Object? errorMessage = _unset,
    Object? rankingError = _unset,
    bool? rankingLoading,
    Object? photoError = _unset,
    Object? refreshError = _unset,
    Object? pendingJoinCode = _unset,
    bool? joinInProgress,
  }) {
    return LeagueState(
      status: status ?? this.status,
      league: identical(league, _unset) ? this.league : league as League?,
      ranking: ranking ?? this.ranking,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      rankingError: identical(rankingError, _unset)
          ? this.rankingError
          : rankingError as String?,
      rankingLoading: rankingLoading ?? this.rankingLoading,
      photoError: identical(photoError, _unset)
          ? this.photoError
          : photoError as String?,
      refreshError: identical(refreshError, _unset)
          ? this.refreshError
          : refreshError as String?,
      pendingJoinCode: identical(pendingJoinCode, _unset)
          ? this.pendingJoinCode
          : pendingJoinCode as String?,
      joinInProgress: joinInProgress ?? this.joinInProgress,
    );
  }

  static const _unset = Object();
}

class LeagueController extends StateNotifier<LeagueState> {
  final LeagueRepository _repo;

  /// Keeps the last league on the phone, under the account in [_owner].
  final LeagueFileStore? _store;
  final String? Function()? _owner;

  /// When the server last confirmed the league and ranking in [state].
  DateTime? _updatedAt;
  ({String leagueId, Uint8List bytes, String fileName})? _pendingPhoto;
  bool _savingPhoto = false;
  Object? _rankingRequest;
  bool _rankingRefreshQueued = false;
  Future<void>? _rankingRun;

  /// Replaced on every account change: answers for an older one are dropped.
  Object _account = Object();

  /// Grows with every local change, so a refresh that started before it
  /// cannot bring the previous data back.
  int _localChanges = 0;
  Object? _refreshRequest;
  Future<void>? _refreshing;

  /// True while creating or leaving: both decide the league on their own.
  bool _changingLeague = false;

  LeagueController(this._repo, {this._store, this._owner})
    : super(const LeagueState());

  bool _isCurrent(Object account) => mounted && identical(account, _account);

  /// Forgets everything about the previous account. An invitation opened
  /// without a session is kept only when that session starts.
  void resetForAccount({required bool keepInvitation}) {
    if (!mounted) return;
    _account = Object();
    _updatedAt = null;
    _localChanges++;
    _dropRefresh();
    _rankingRequest = null;
    _rankingRun = null;
    _rankingRefreshQueued = false;
    _pendingPhoto = null;
    _savingPhoto = false;
    _changingLeague = false;
    state = LeagueState(
      pendingJoinCode: keepInvitation ? state.pendingJoinCode : null,
    );
  }

  void _remember() {
    final owner = _owner?.call();
    final league = state.league;
    final updatedAt = _updatedAt;
    if (owner == null || league == null || updatedAt == null) return;
    unawaited(
      _store?.save(owner, (
        league: league,
        ranking: state.ranking,
        savedAt: updatedAt,
      )),
    );
  }

  void _forget() {
    _updatedAt = null;
    final owner = _owner?.call();
    if (owner != null) unawaited(_store?.clear(owner));
  }

  /// Shows the league kept on the phone until the server answers.
  Future<void> _showSaved(Object request) async {
    final owner = _owner?.call();
    if (owner == null || state.league != null) return;
    final changes = _localChanges;
    final saved = await _store?.load(owner);
    if (saved == null ||
        !mounted ||
        !identical(_refreshRequest, request) ||
        changes != _localChanges ||
        state.status != LeagueStatus.loading) {
      return;
    }
    _updatedAt = saved.savedAt;
    state = state.copyWith(
      status: LeagueStatus.loaded,
      league: saved.league,
      ranking: saved.ranking,
    );
  }

  String get _refreshFailure {
    const failed = 'No pudimos actualizar tu liga.';
    final at = _updatedAt;
    return at == null
        ? failed
        : '$failed Estos datos son ${_when(at, DateTime.now())} y pueden no estar al día.';
  }

  void _dropRefresh() {
    _refreshRequest = null;
    _refreshing = null;
  }

  /// Recarga liga + clasificacion desde el servidor. Una liga ya visible se
  /// conserva en pantalla mientras tanto, y tambien si la recarga falla.
  Future<void> load() {
    if (!mounted || _changingLeague) return Future.value();
    return _refreshing ?? _startRefresh();
  }

  Future<void> _startRefresh() {
    final request = _refreshRequest = Object();
    return _refreshing = _refresh(request).whenComplete(() {
      if (identical(_refreshRequest, request)) _dropRefresh();
    });
  }

  Future<void> _refresh(Object request) async {
    final inBackground = state.status == LeagueStatus.loaded;
    if (!inBackground) {
      state = state.copyWith(status: LeagueStatus.loading, errorMessage: null);
    }

    var changes = _localChanges;
    final answer = _repo.getMyLeague();
    final showingSaved = inBackground ? null : _showSaved(request);
    var me = await answer;
    while (mounted &&
        identical(_refreshRequest, request) &&
        changes != _localChanges) {
      // The answer may predate a change made here: ask again.
      changes = _localChanges;
      me = await _repo.getMyLeague();
    }
    if (!mounted || !identical(_refreshRequest, request)) return;
    if (me.error != null) {
      if (showingSaved != null) {
        await showingSaved;
        if (!mounted || !identical(_refreshRequest, request)) return;
      }
      state = state.league != null
          ? state.copyWith(
              status: LeagueStatus.loaded,
              refreshError: _refreshFailure,
            )
          : state.copyWith(
              status: LeagueStatus.error,
              errorMessage: me.error!.message,
            );
      return;
    }
    final league = me.league;
    final sameLeague = league?.id == state.league?.id;
    if (!sameLeague) _pendingPhoto = null;
    if (!sameLeague) _updatedAt = null;
    state = state.copyWith(
      status: LeagueStatus.loaded,
      league: league,
      ranking: sameLeague ? state.ranking : const [],
      rankingError: null,
      rankingLoading: sameLeague && state.rankingLoading,
      photoError: sameLeague ? state.photoError : null,
      refreshError: null,
    );
    if (league == null) {
      _forget();
      return;
    }
    await loadRanking();
    // When a request was already running, loadRanking only queued this one.
    await _rankingRun;
  }

  Future<void> loadRanking() {
    if (!mounted) return Future.value();
    final leagueId = state.league?.id;
    if (leagueId == null) return Future.value();
    if (state.rankingLoading) {
      _rankingRefreshQueued = true;
      return Future.value();
    }
    return _rankingRun = _loadRanking(leagueId);
  }

  Future<void> _loadRanking(String leagueId) async {
    final request = _rankingRequest = Object();
    state = state.copyWith(rankingLoading: true, rankingError: null);
    do {
      _rankingRefreshQueued = false;
      final ranking = await _repo.getRanking(leagueId);
      if (!mounted ||
          state.league?.id != leagueId ||
          !identical(_rankingRequest, request)) {
        return;
      }
      if (_rankingRefreshQueued) continue;
      state = state.copyWith(
        rankingLoading: false,
        rankingError: ranking.error?.message,
        ranking: ranking.error == null ? ranking.items : state.ranking,
        refreshError: ranking.error == null ? null : state.refreshError,
      );
      if (ranking.error == null) {
        _updatedAt = DateTime.now();
        _remember();
      }
      return;
    } while (true);
  }

  Future<void> retryPhoto() async {
    if (!mounted) return;
    final photo = _pendingPhoto;
    if (_savingPhoto || photo == null || state.league?.id != photo.leagueId) {
      return;
    }
    _pendingPhoto = null;
    state = state.copyWith(photoError: null);
    final account = _account;
    final error = await _savePhoto(
      leagueId: photo.leagueId,
      bytes: photo.bytes,
      fileName: photo.fileName,
    );
    if (!_isCurrent(account) || state.league?.id != photo.leagueId) return;
    if (error != null) {
      _pendingPhoto = photo;
      state = state.copyWith(
        photoError: 'No pudimos guardar la foto de la liga.',
      );
    }
  }

  Future<String?> changePhoto({
    required String leagueId,
    required String? userId,
    required Uint8List bytes,
    required String fileName,
  }) {
    if (!mounted) return Future.value('La liga ya no está disponible.');
    final league = state.league;
    if (league?.id != leagueId || league?.ownerId != userId) {
      return Future.value('Solo el creador puede cambiar la imagen.');
    }
    return _savePhoto(leagueId: leagueId, bytes: bytes, fileName: fileName);
  }

  Future<String?> _savePhoto({
    required String leagueId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (_savingPhoto) return 'Hay otra imagen guardándose.';
    _savingPhoto = true;
    final account = _account;
    try {
      final error = await _repo.uploadLeaguePhoto(
        leagueId: leagueId,
        bytes: bytes,
        fileName: fileName,
      );
      if (error != null) return error.message;
      if (!_isCurrent(account) || state.league?.id != leagueId) return null;
      _pendingPhoto = null;
      final changes = ++_localChanges;
      state = state.copyWith(
        league: state.league!.withLocalPhoto(bytes),
        photoError: null,
      );
      final refreshed = await _repo.getMyLeague();
      if (_isCurrent(account) &&
          changes == _localChanges &&
          state.league?.id == leagueId &&
          refreshed.league?.id == leagueId) {
        final league = refreshed.league!;
        if (league.photoUrl != null || league.photoBytes != null) {
          state = state.copyWith(league: league);
          _remember();
        }
      }
      return null;
    } finally {
      if (identical(account, _account)) _savingPhoto = false;
    }
  }

  void retry() => load();

  /// Publica la liga confirmada antes de cargar la foto y la clasificación.
  Future<String?> createLeague(
    String name, {
    String emoji = '🏆',
    String? socialBet,
    Uint8List? photoBytes,
    String? photoFileName,
  }) async {
    if (!mounted) return 'No pudimos confirmar la creación.';
    if (name.trim().isEmpty) {
      return 'Escribe un nombre para tu liga';
    }
    if (state.status == LeagueStatus.loading) {
      return 'Hay una operación en curso.';
    }
    if (state.league != null) return 'Ya perteneces a una liga.';
    final account = _account;
    _changingLeague = true;
    _dropRefresh();
    state = state.copyWith(status: LeagueStatus.loading, errorMessage: null);
    final result = await _repo.createLeague(
      name.trim(),
      emoji: emoji,
      socialBet: socialBet,
    );
    if (!_isCurrent(account)) return 'No pudimos confirmar la creación.';
    _changingLeague = false;
    _localChanges++;
    final league = result.league;
    if (result.error != null || league == null) {
      state = state.copyWith(status: LeagueStatus.loaded);
      return result.error?.message ?? 'No pudimos confirmar la creación.';
    }
    state = state.copyWith(
      status: LeagueStatus.loaded,
      league: league,
      ranking: const [],
      rankingError: null,
      rankingLoading: false,
      photoError: null,
      refreshError: null,
    );
    if (photoBytes != null && photoFileName != null) {
      _pendingPhoto = (
        leagueId: league.id,
        bytes: photoBytes,
        fileName: photoFileName,
      );
      unawaited(retryPhoto());
    }
    unawaited(loadRanking());
    return null;
  }

  /// Une al usuario por codigo de invitacion y recarga el estado.
  /// Devuelve un mensaje de error o null.
  Future<String?> join(String code) async {
    if (!mounted || state.joinInProgress) return null;
    final account = _account;
    state = state.copyWith(joinInProgress: true, errorMessage: null);
    final result = await _repo.join(code);
    if (!_isCurrent(account)) {
      return 'Tu sesión cambió. Vuelve a abrir la invitación.';
    }
    if (result.error != null) {
      state = state.copyWith(
        joinInProgress: false,
        errorMessage: result.error!.message,
      );
      return result.error!.message;
    }
    _localChanges++;
    _forget();
    state = state.copyWith(
      status: LeagueStatus.loading,
      joinInProgress: false,
      errorMessage: null,
    );
    await _startRefresh();
    return null;
  }

  /// Cambia el reto de la liga. Devuelve un mensaje de error o null.
  Future<String?> updateChallenge(String leagueId, String value) async {
    if (!mounted) return 'La liga ya no está disponible.';
    final account = _account;
    if (state.league?.id != leagueId) return 'La liga ya no está disponible.';
    final trimmed = value.trim();
    final challenge = trimmed.isEmpty ? null : trimmed;
    final error = await _repo.updateChallenge(leagueId, challenge);
    if (!_isCurrent(account)) return null;
    if (error != null) return error.message;
    _localChanges++;
    final league = state.league;
    if (league?.id == leagueId) {
      state = state.copyWith(league: league!.withChallenge(challenge));
      _remember();
    }
    return null;
  }

  /// Sale de la liga actual y recarga. Devuelve un mensaje de error o null.
  Future<String?> leave() async {
    if (!mounted || _changingLeague) return 'Hay una operación en curso.';
    final league = state.league;
    if (league == null) return 'No estás en ninguna liga';
    final account = _account;
    _changingLeague = true;
    _dropRefresh();
    state = state.copyWith(status: LeagueStatus.loading, errorMessage: null);
    final error = await _repo.leave(league.id);
    if (!_isCurrent(account)) return null;
    _changingLeague = false;
    if (error != null) {
      state = state.copyWith(
        status: LeagueStatus.error,
        errorMessage: error.message,
      );
      return error.message;
    }
    _localChanges++;
    _pendingPhoto = null;
    _forget();
    // The league is gone even if the reload below fails.
    state = state.copyWith(
      league: null,
      ranking: const [],
      rankingError: null,
      rankingLoading: false,
      photoError: null,
      refreshError: null,
    );
    await _startRefresh();
    return null;
  }

  /// Guarda el codigo de una invitacion recibida sin sesion activa.
  void setPendingJoinCode(String? code) {
    if (!mounted || code == null || code.isEmpty) return;
    state = state.copyWith(pendingJoinCode: code);
  }

  /// Extrae y descarta el codigo pendiente (lo llama la pagina /join/:code).
  String? consumePendingJoinCode() {
    if (!mounted) return null;
    final code = state.pendingJoinCode;
    if (code != null) {
      state = state.copyWith(pendingJoinCode: null);
    }
    return code;
  }
}

String _when(DateTime at, DateTime now) {
  const months = [
    'ene', 'feb', 'mar', 'abr', 'may', 'jun', //
    'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
  ];
  final time = '${at.hour}:${at.minute.toString().padLeft(2, '0')}';
  return at.year == now.year && at.month == now.month && at.day == now.day
      ? 'de hoy a las $time'
      : 'del ${at.day} ${months[at.month - 1]} a las $time';
}
