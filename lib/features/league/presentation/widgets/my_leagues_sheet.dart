import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';

import '../../domain/models/league.dart';
import '../controllers/league_controller.dart';
import '../controllers/league_providers.dart';
import 'league_emblem_icon.dart';

/// Lists the user's leagues to open one, and creates or joins another.
Future<void> showMyLeaguesSheet(
  BuildContext context, {
  required VoidCallback onCreate,
  required VoidCallback onJoin,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: Colors.white,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => _MyLeaguesSheet(onCreate: onCreate, onJoin: onJoin),
);

class _MyLeaguesSheet extends ConsumerWidget {
  const _MyLeaguesSheet({required this.onCreate, required this.onJoin});

  final VoidCallback onCreate;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(leagueControllerProvider);
    final userId = ref.watch(
      authControllerProvider.select((state) => state.user?.id),
    );
    void close(VoidCallback then) {
      Navigator.of(context).pop();
      then();
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Mis ligas',
              style: TextStyle(
                color: AppColors.carbon,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            for (final league in state.leagues)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: _LeagueTile(
                  league: league,
                  standing: _standing(state, league, userId),
                  open: league.id == state.league?.id,
                  onTap: () => close(
                    () => ref
                        .read(leagueControllerProvider.notifier)
                        .select(league.id),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            if (state.leagues.length >= maxLeagues)
              const Text(
                maxLeaguesMessage,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.grayMain),
              )
            else ...[
              FilledButton(
                onPressed: () => close(onCreate),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.volt,
                  foregroundColor: AppColors.carbon,
                  minimumSize: const Size.fromHeight(50),
                  shape: _shape,
                ),
                child: const Text('Crear otra liga', style: _action),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => close(onJoin),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.carbon,
                  side: const BorderSide(color: AppColors.carbon, width: 1.5),
                  minimumSize: const Size.fromHeight(50),
                  shape: _shape,
                ),
                child: const Text('Unirme con un código', style: _action),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final _shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
const _action = TextStyle(fontSize: 15, fontWeight: FontWeight.w800);

/// The league on screen has a newer ranking than the list of leagues.
String? _standing(LeagueState state, League league, String? userId) {
  var position = league.myPosition;
  var points = league.myPoints;
  var members = league.memberCount;
  if (league.id == state.league?.id) {
    final own = state.ranking.indexWhere((member) => member.userId == userId);
    if (own >= 0) {
      position = leaguePosition(state.ranking, own);
      points = state.ranking[own].weeklyPoints;
      members = state.ranking.length;
    }
  }
  if (position == null || points == null || members == 0) return null;
  return points == 0
      ? '$members ${members == 1 ? 'integrante' : 'integrantes'} · 0 pts'
      : '$position.º de $members · $points pts';
}

class _LeagueTile extends StatelessWidget {
  const _LeagueTile({
    required this.league,
    required this.standing,
    required this.open,
    required this.onTap,
  });

  final League league;
  final String? standing;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: open,
    button: true,
    child: Material(
      color: open ? const Color(0xffeefbc6) : Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: open ? AppColors.volt : AppColors.subtleBorder),
      ),
      child: InkWell(
        key: ValueKey('league-${league.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              LeagueBadge(
                size: 46,
                photoUrl: league.photoUrl,
                bytes: league.photoBytes,
                background: AppColors.carbon,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      league.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.carbon,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (standing case final standing?)
                      Text(
                        standing,
                        style: const TextStyle(
                          color: AppColors.grayMain,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              if (open)
                const Icon(Icons.check_circle_rounded, color: AppColors.carbon),
            ],
          ),
        ),
      ),
    ),
  );
}
