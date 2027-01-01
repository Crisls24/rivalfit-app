import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/error/failures.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_controller.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_emblem_icon.dart';

/// Pagina que abre el enlace de invitacion (com.rivalfit.rivalfit://join/CODE
/// o https://fit-api.iscx.site/join/CODE). También presenta la liga antes de
/// confirmar el ingreso cuando el código se captura en la app.
class LeagueJoinPage extends ConsumerStatefulWidget {
  final String code;

  const LeagueJoinPage({super.key, required this.code});

  @override
  ConsumerState<LeagueJoinPage> createState() => _LeagueJoinPageState();
}

class _LeagueJoinPageState extends ConsumerState<LeagueJoinPage> {
  League? _league;
  List<League>? _myLeagues;
  String? _error;
  String? _joinError;
  bool _invalidCode = false;
  bool _joining = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _error = null);
    final repo = ref.read(leagueRepositoryProvider);
    final mine = await repo.getMyLeagues();
    final found = await repo.findByCode(widget.code);
    if (!mounted) return;

    if (found.league == null || found.error != null || mine.error != null) {
      setState(() {
        _invalidCode =
            found.error is NotFoundFailure ||
            (found.league == null && found.error == null);
        _error =
            found.error?.message ??
            mine.error?.message ??
            'No encontramos una liga con ese código.';
      });
      return;
    }
    setState(() {
      _league = found.league;
      _myLeagues = mine.leagues;
    });
  }

  Future<void> _join() async {
    if (_joining) return;
    setState(() {
      _joining = true;
      _joinError = null;
    });
    final error = await ref
        .read(leagueControllerProvider.notifier)
        .join(widget.code);
    if (!mounted) return;
    ref.read(leagueControllerProvider.notifier).consumePendingJoinCode();
    if (error != null) {
      setState(() {
        _joining = false;
        _joinError = error;
      });
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    context.go('/home?tab=league');
    messenger.showSnackBar(
      SnackBar(content: Text('¡Te uniste a ${_league?.name ?? 'la liga'}!')),
    );
  }

  void _dismiss() {
    ref.read(leagueControllerProvider.notifier).consumePendingJoinCode();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home?tab=league');
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_error != null) {
      body = _ResultView(
        icon: Icons.error_outline_rounded,
        iconColor: AppColors.danger,
        title: _invalidCode ? 'Código no válido' : 'No pudimos cargar la liga',
        message: _error!,
        actionLabel: _invalidCode ? 'Cambiar código' : 'Reintentar',
        onAction: _invalidCode
            ? () {
                if (context.canPop()) {
                  context.pop(_error);
                } else {
                  _dismiss();
                }
              }
            : _load,
      );
    } else if (_league == null || _myLeagues == null) {
      body = const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: AppColors.carbon,
          backgroundColor: AppColors.panelSoft,
        ),
      );
    } else if (_myLeagues!.any((league) => league.id == _league!.id)) {
      final league = _league!;
      body = _ResultView(
        icon: Icons.check_circle_outline_rounded,
        iconColor: AppColors.success,
        title: 'Ya eres parte de esta liga',
        message:
            '"${league.name}" · ${league.memberCount}/${league.maxMembers} integrantes.',
        actionLabel: 'Ver la liga',
        onAction: () {
          ref.read(leagueControllerProvider.notifier).open(league.id);
          _dismiss();
        },
      );
    } else {
      body = _InviteView(
        league: _league!,
        myLeagues: _myLeagues!,
        joining: _joining,
        joinError: _joinError,
        onJoin: _join,
        onDismiss: _dismiss,
      );
    }

    return Scaffold(
      backgroundColor: AppColors.iceBackground,
      body: SafeArea(
        child: Padding(padding: const EdgeInsets.all(24), child: body),
      ),
    );
  }
}

class _InviteView extends StatelessWidget {
  final League league;
  final List<League> myLeagues;
  final bool joining;
  final String? joinError;
  final VoidCallback onJoin;
  final VoidCallback onDismiss;

  const _InviteView({
    required this.league,
    required this.myLeagues,
    required this.joining,
    required this.joinError,
    required this.onJoin,
    required this.onDismiss,
  });

  /// What joining means for the leagues the user is already in.
  String? get _note => switch (myLeagues) {
    [] => null,
    _ when _full => maxLeaguesMessage,
    [final only] =>
      'También sigues en ${only.name}. Lo que entrenes desde ahora suma en '
          'las dos.',
    _ =>
      'También sigues en ${myLeagues.map((league) => league.name).join(' y ')}. '
          'Lo que entrenes desde ahora suma en todas.',
  };

  bool get _full => myLeagues.length >= maxLeagues;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            LeagueBadge(
              photoUrl: league.photoUrl,
              bytes: league.photoBytes,
              size: 76,
              background: AppColors.volt.withValues(alpha: 0.22),
              borderColor: AppColors.volt.withValues(alpha: 0.6),
              radius: 24,
            ),
            const SizedBox(height: 22),
            const Text(
              'INVITACIÓN A LIGA',
              style: TextStyle(
                color: AppColors.carbon,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              league.name,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.carbon,
                fontSize: 24,
                fontWeight: FontWeight.w900,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${league.memberCount} de ${league.maxMembers} integrantes',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.grayMain.withValues(alpha: 0.85),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (league.socialBet case final challenge?
                when challenge.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                challenge,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.carbon),
              ),
            ],
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.subtleBorder),
              ),
              child: Text(
                'Código ${league.code}',
                style: const TextStyle(
                  color: AppColors.grayMain,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            if (_note case final note?) ...[
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.subtleBorder),
                ),
                child: Text(
                  note,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.carbon, height: 1.35),
                ),
              ),
            ],
            const SizedBox(height: 30),
            if (joinError case final message?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
              ),
            Material(
              color: _full ? AppColors.carbon : AppColors.volt,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                onTap: joining
                    ? null
                    : _full
                    ? onDismiss
                    : onJoin,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: joining
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: AppColors.carbon,
                            ),
                          )
                        : Text(
                            _full ? 'Ver mis ligas' : 'Unirme a la liga',
                            style: TextStyle(
                              color: _full ? Colors.white : AppColors.carbon,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: joining ? null : onDismiss,
              child: const Text(
                'Ahora no',
                style: TextStyle(
                  color: AppColors.grayMain,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultView extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _ResultView({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 58, color: iconColor),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.carbon,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.grayMain.withValues(alpha: 0.85),
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 26),
          Material(
            color: AppColors.carbon,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                child: Text(
                  actionLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
