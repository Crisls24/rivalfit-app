import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/widgets/photo_editor.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/domain/models/saved_training_session.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/training_progress.dart';

import '../../domain/models/league.dart';
import '../controllers/league_controller.dart';
import '../controllers/league_providers.dart';
import 'invite_sheet.dart';
import 'league_emblem_icon.dart';
import 'league_standings.dart';
import 'league_training_action.dart';

class JoinedLeagueView extends ConsumerWidget {
  const JoinedLeagueView({super.key, required this.state, this.onSwitch});
  final LeagueState state;

  /// Opens the user's leagues from the name. Null hides the arrow.
  final VoidCallback? onSwitch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final league = state.league!;
    final account = ref.watch(
      authControllerProvider.select(
        (state) => (
          id: state.user?.id,
          alias: state.user?.alias,
          photoUrl: state.user?.photoUrl,
          figure: state.user?.bodyFigure ?? BodyFigure.male,
        ),
      ),
    );
    final currentId = account.id;
    final controller = ref.read(leagueControllerProvider.notifier);
    final canEditPhoto = currentId == league.ownerId;
    final leagueBadge = LeagueBadge(
      size: 52,
      photoUrl: league.photoUrl,
      bytes: league.photoBytes,
      background: AppColors.carbon,
      borderColor: canEditPhoto ? AppColors.volt : null,
    );
    final roster = state.ranking;
    final memberCount = math.max(roster.length, league.memberCount);
    final full = memberCount >= league.maxMembers;
    final canInvite =
        !full &&
        currentId != null &&
        (roster.isEmpty || roster.any((member) => member.userId == currentId));
    void invite() => showInviteSheet(context, league, memberCount: memberCount);

    // On older servers only the signed-in member has confirmed history available.
    var members = roster;
    if (currentId != null && account.photoUrl != null) {
      members = [
        for (final m in members)
          if (m.userId == currentId &&
              (m.photoUrl == null || m.photoUrl!.isEmpty))
            LeagueMember(
              userId: m.userId,
              displayName: m.displayName,
              alias: m.alias ?? account.alias,
              photoUrl: account.photoUrl,
              joinedAt: m.joinedAt,
              weeklyPoints: m.weeklyPoints,
              position: m.position,
              legReps: m.legReps,
              chestArmReps: m.chestArmReps,
              coreTotal: m.coreTotal,
              lastSession: m.lastSession,
              dailyAward: m.dailyAward,
            )
          else
            m,
      ];
    }
    if (currentId != null &&
        members.any((m) => m.userId == currentId && m.legReps == null)) {
      final sessions = ref.watch(savedTrainingSessionsProvider).valueOrNull;
      if (sessions != null) {
        final mine =
            sessions
                .where(
                  (s) =>
                      s.ownerId == currentId &&
                      s.state == SavedSessionState.confirmed &&
                      s.result.eligibleForSubmission,
                )
                .toList()
              ..sort(
                (a, b) => b.result.endedAtUtc.compareTo(a.result.endedAtUtc),
              );
        final progress = TrainingProgress.fromSessions(mine);
        final last = mine.firstOrNull?.result;
        members = [
          for (final m in members)
            if (m.userId != currentId)
              m
            else
              LeagueMember(
                userId: m.userId,
                displayName: m.displayName,
                alias: m.alias,
                photoUrl: m.photoUrl,
                joinedAt: m.joinedAt,
                weeklyPoints: m.weeklyPoints,
                position: m.position,
                legReps: progress.legReps,
                chestArmReps: progress.chestArmReps,
                coreTotal: m.coreTotal,
                dailyAward: m.dailyAward,
                lastSession: last == null
                    ? null
                    : (
                        exercise: last.exerciseId,
                        reps: last.validReps,
                        endedAt: last.endedAtUtc,
                      ),
              ),
        ];
      }
    }

    final light = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.volt,
        surface: AppColors.base,
      ),
      textTheme: Theme.of(context).textTheme
          .apply(bodyColor: AppColors.carbon, displayColor: AppColors.carbon),
    );
    return Theme(
      data: light,
      child: Material(
        color: AppColors.base,
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: controller.load,
            child: ListView(
              // Each league opens from the top.
              key: PageStorageKey(league.id),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
              children: [
                if (league.isDemo)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.panelSoft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text('Datos de prueba'),
                    ),
                  ),
                Row(
                  children: [
                    if (canEditPhoto)
                      PhotoEditButton(
                        key: ValueKey(league.id),
                        tooltip: 'Cambiar foto de la liga',
                        avatar: leagueBadge,
                        onSelected: (bytes, fileName) => showPhotoPreview(
                          context,
                          title: 'Vista previa de la foto de la liga',
                          preview: LeagueBadge(
                            bytes: bytes,
                            size: 114,
                            radius: 22,
                            background: AppColors.carbon,
                          ),
                          onSave: () async {
                            if (!context.mounted ||
                                ref.read(authControllerProvider).user?.id !=
                                    currentId) {
                              return 'Tu sesión cambió. Vuelve a abrir Liga.';
                            }
                            return controller.changePhoto(
                              leagueId: league.id,
                              userId: currentId,
                              bytes: bytes,
                              fileName: fileName,
                            );
                          },
                          successMessage: 'Foto de la liga actualizada.',
                        ),
                      )
                    else
                      leagueBadge,
                    const SizedBox(width: 10),
                    Expanded(
                      child: _LeagueTitle(league: league, onTap: onSwitch),
                    ),
                    IconButton(
                      tooltip: 'Opciones de la liga',
                      icon: const Icon(Icons.more_vert),
                      onPressed: () => _showOptions(
                        context,
                        ref,
                        league,
                        currentId,
                        memberCount,
                      ),
                    ),
                  ],
                ),
                if (canInvite)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.volt,
                        foregroundColor: AppColors.carbon,
                      ),
                      onPressed: invite,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Invitar amigos'),
                    ),
                  ),
                if (full)
                  const Text(
                    'Liga completa',
                    style: TextStyle(color: AppColors.grayMain),
                  ),
                if (state.refreshError != null)
                  TextButton(
                    onPressed: controller.load,
                    child: Text('${state.refreshError} Reintentar'),
                  ),
                if (state.photoError != null)
                  TextButton(
                    onPressed: controller.retryPhoto,
                    child: Text('${state.photoError} Reintentar foto'),
                  ),
                if (state.rankingError != null)
                  TextButton(
                    onPressed: controller.loadRanking,
                    child: Text(
                      '${state.rankingError} Reintentar clasificación',
                    ),
                  ),
                if (state.rankingLoading && roster.isEmpty)
                  const LinearProgressIndicator(),
                if (members.isNotEmpty)
                  LeagueStandings(
                    members: members,
                    currentUserId: currentId,
                    ownFigure: account.figure,
                  )
                else if (!state.rankingLoading && state.rankingError == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text('Clasificación sin integrantes disponibles.'),
                  ),
                const SizedBox(height: 16),
                LeagueTrainingAction(
                  members: members,
                  currentUserId: currentId,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showOptions(
    BuildContext context,
    WidgetRef ref,
    League league,
    String? currentId,
    int memberCount,
  ) async {
    final owner = currentId == league.ownerId;
    final openSpots = math.max(0, league.maxMembers - memberCount);
    final action = await showModalBottomSheet<_LeagueMenuAction>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Información de la liga',
                style: const TextStyle(
                  color: AppColors.carbon,
                  fontWeight: FontWeight.w900,
                  fontSize: 23,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.carbon,
                  borderRadius: BorderRadius.circular(16),
                ),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    LeagueBadge(
                      size: 44,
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
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                          Text(
                            owner ? 'Tu rol · Creador' : 'Tu rol · Integrante',
                            style: const TextStyle(color: AppColors.volt),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.groups_rounded,
                  color: AppColors.carbon,
                ),
                title: Text('$memberCount de ${league.maxMembers} integrantes'),
                titleTextStyle: const TextStyle(
                  color: AppColors.carbon,
                  fontWeight: FontWeight.w800,
                ),
                subtitleTextStyle: const TextStyle(color: AppColors.carbon),
                subtitle: Text(switch (openSpots) {
                  0 => 'Liga completa',
                  1 => '1 lugar disponible',
                  _ => '$openSpots lugares disponibles',
                }),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.panelSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Reto de la liga',
                        style: TextStyle(
                          color: AppColors.carbon,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        league.socialBet?.trim().isNotEmpty == true
                            ? league.socialBet!.trim()
                            : 'Sin reto todavía.',
                        style: const TextStyle(
                          color: AppColors.carbon,
                          height: 1.35,
                        ),
                      ),
                      if (owner) ...[
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: () =>
                              Navigator.pop(sheet, _LeagueMenuAction.edit),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 46),
                            backgroundColor: AppColors.volt,
                            foregroundColor: AppColors.carbon,
                          ),
                          icon: const Icon(Icons.edit_outlined),
                          label: Text(
                            league.socialBet?.trim().isNotEmpty == true
                                ? 'Cambiar reto'
                                : 'Añadir reto',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Divider(),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.logout_rounded,
                  color: AppColors.danger,
                ),
                title: const Text(
                  'Salir de la liga',
                  style: TextStyle(color: AppColors.danger),
                ),
                onTap: () => Navigator.pop(sheet, _LeagueMenuAction.leave),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == _LeagueMenuAction.leave) {
      await _confirmLeave(context, ref, league);
    } else if (action == _LeagueMenuAction.edit) {
      final controller = ref.read(leagueControllerProvider.notifier);
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ChallengeDialog(
          initial: league.socialBet ?? '',
          onSave: (value) => controller.updateChallenge(league.id, value),
        ),
      );
    }
  }

  Future<void> _confirmLeave(
    BuildContext context,
    WidgetRef ref,
    League league,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '¿Salir de la liga?',
          style: TextStyle(
            color: AppColors.carbon,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        content: Text(
          'Tu lugar quedará disponible y dejarás de aparecer en la clasificación de "${league.name}".',
          style: const TextStyle(
            color: AppColors.grayMain,
            fontSize: 13,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(
              'Cancelar',
              style: TextStyle(
                color: AppColors.grayMain,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Salir',
              style: TextStyle(
                color: AppColors.danger,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final error = await ref
        .read(leagueControllerProvider.notifier)
        .leave(league.id);
    messenger.showSnackBar(
      SnackBar(content: Text(error ?? 'Saliste de la liga')),
    );
  }
}

/// The name and the challenge. With [onTap], an arrow says it can be changed.
class _LeagueTitle extends StatelessWidget {
  const _LeagueTitle({required this.league, required this.onTap});

  final League league;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    hint: onTap == null ? null : 'Cambiar de liga',
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    league.name,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                ),
                if (onTap != null)
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
              ],
            ),
            if (league.socialBet?.trim().isNotEmpty == true)
              Text(
                league.socialBet!,
                style: const TextStyle(color: AppColors.grayMain),
              ),
          ],
        ),
      ),
    ),
  );
}

enum _LeagueMenuAction { edit, leave }

class _ChallengeDialog extends StatefulWidget {
  const _ChallengeDialog({required this.initial, required this.onSave});

  final String initial;
  final Future<String?> Function(String) onSave;

  @override
  State<_ChallengeDialog> createState() => _ChallengeDialogState();
}

class _ChallengeDialogState extends State<_ChallengeDialog> {
  late final _text = TextEditingController(text: widget.initial);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSave(_text.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      backgroundColor: Colors.white,
      title: const Text(
        'Reto de la liga',
        style: TextStyle(color: AppColors.carbon),
      ),
      content: TextField(
        controller: _text,
        enabled: !_saving,
        maxLength: 80,
        minLines: 1,
        maxLines: 3,
        style: const TextStyle(color: AppColors.carbon),
        decoration: InputDecoration(
          labelText: 'Reto actual',
          labelStyle: const TextStyle(color: AppColors.carbon),
          helperText: 'Déjalo vacío para quitar el reto.',
          helperStyle: const TextStyle(color: AppColors.carbon),
          counterStyle: const TextStyle(color: AppColors.carbon),
          fillColor: AppColors.panelSoft,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: AppColors.carbon),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            backgroundColor: AppColors.volt,
            foregroundColor: AppColors.carbon,
          ),
          child: Text(_saving ? 'Guardando…' : 'Guardar reto'),
        ),
      ],
    ),
  );
}
