import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/league/presentation/controllers/global_ranking_provider.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_controller.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/league/presentation/widgets/global_ranking_view.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_card.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_dialogs.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_state_views.dart';
import 'package:rivalfit/features/league/presentation/widgets/league_tabs.dart';
import 'package:rivalfit/features/league/presentation/widgets/my_leagues_sheet.dart';

/// Acceso a las ligas del usuario o a los flujos de creación e invitación.
class LeagueView extends ConsumerStatefulWidget {
  const LeagueView({super.key, this.myLeagueRequests = 0});

  /// Each increase shows "Mis ligas", even if "Global" was open before.
  final int myLeagueRequests;

  @override
  ConsumerState<LeagueView> createState() => _LeagueViewState();
}

class _LeagueViewState extends ConsumerState<LeagueView> {
  bool? _visible;
  bool _global = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  @override
  void didUpdateWidget(covariant LeagueView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.myLeagueRequests != oldWidget.myLeagueRequests) _global = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    final reopened = visible && _visible == false;
    _visible = visible;
    if (reopened) _loadAfterFrame();
  }

  /// Providers cannot be changed while the tree is being built.
  void _loadAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(leagueControllerProvider.notifier).load();
      if (_global) ref.invalidate(globalRankingProvider);
    });
  }

  void _init() {
    if (!mounted) return;
    // Invitacion recibida por deep link sin sesion: tras autenticarse la app
    // consume el codigo pendiente y abre la pagina de invitacion.
    final pending = ref
        .read(leagueControllerProvider.notifier)
        .consumePendingJoinCode();
    if (pending != null) {
      context.go('/join/$pending');
      return;
    }
    ref.read(leagueControllerProvider.notifier).load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider.select((state) => state.user?.id), (
      _,
      account,
    ) {
      if (account != null) _loadAfterFrame();
    });

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _global ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: _global ? GlobalRankingView.background : AppColors.base,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LeagueTabs(
                global: _global,
                onChanged: (global) => setState(() => _global = global),
              ),
              Expanded(
                child: _global ? const GlobalRankingView() : _buildMyLeague(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMyLeague() {
    final state = ref.watch(leagueControllerProvider);
    if (state.status == LeagueStatus.loaded && state.league != null) {
      return JoinedLeagueView(state: state, onSwitch: _openMyLeagues);
    }

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Liga',
              style: TextStyle(
                color: AppColors.carbon,
                fontSize: 26,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              state.league == null
                  ? 'Compite con tus amigos cada semana.'
                  : '${state.league!.name} · competencia semanal',
              style: const TextStyle(
                color: AppColors.grayMain,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            switch (state.status) {
              LeagueStatus.loading => const LeagueLoadingCard(),
              LeagueStatus.error => LeagueErrorCard(
                message: state.errorMessage ?? 'No pudimos cargar tu liga.',
                onRetry: () =>
                    ref.read(leagueControllerProvider.notifier).retry(),
              ),
              _ => LeagueEmptyState(
                onCreate: _openCreateDialog,
                onJoin: _openJoinDialog,
                onInviteFriends: () => showShareRivalFitSheet(context),
              ),
            },
          ],
        ),
      ),
    );
  }

  void _openMyLeagues() {
    // The other leagues may have moved since they were loaded.
    ref.read(leagueControllerProvider.notifier).load();
    showMyLeaguesSheet(
      context,
      onCreate: _openCreateDialog,
      onJoin: _openJoinDialog,
    );
  }

  Future<void> _openCreateDialog() async {
    final created = await showCreateLeagueSheet(
      context,
      onCreate: (name, emoji, socialBet, photoBytes, photoFileName) => ref
          .read(leagueControllerProvider.notifier)
          .createLeague(
            name,
            emoji: emoji,
            socialBet: socialBet,
            photoBytes: photoBytes,
            photoFileName: photoFileName,
          ),
    );
    if (!mounted || created != true) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Liga creada')));
  }

  Future<void> _openJoinDialog() async {
    var initialCode = '';
    String? initialError;
    while (true) {
      if (!mounted) return;
      final code = await showLeagueCodeSheet(
        context,
        initialCode: initialCode,
        initialError: initialError,
      );
      if (!mounted || code == null) return;
      initialError = await context.pushNamed<String>(
        'join',
        pathParameters: {'code': code},
      );
      if (initialError == null) return;
      initialCode = code;
    }
  }
}
