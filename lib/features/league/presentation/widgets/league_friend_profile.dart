import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;
import 'package:rivalfit/features/exercise/domain/models/exercise.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/home/presentation/widgets/exercise_pose_icon.dart';
import 'package:rivalfit/features/home/presentation/widgets/muscle_map_card.dart';

import '../../domain/models/league.dart';
import 'league_member_avatar.dart';
import 'league_training_action.dart';

const _title = TextStyle(
  color: AppColors.carbon,
  fontSize: 20,
  fontWeight: FontWeight.w900,
  letterSpacing: -.4,
);
const _detail = TextStyle(color: AppColors.grayMain, fontSize: 13);
const _score = TextStyle(
  fontSize: 31,
  fontWeight: FontWeight.w900,
  height: 1.12,
  letterSpacing: -.8,
);

String _shortDate(DateTime date) => '${date.day}/${date.month}/${date.year}';

class LeagueFriendProfile extends StatelessWidget {
  const LeagueFriendProfile({
    super.key,
    required this.members,
    required this.index,
    required this.currentUserId,
    required this.featured,
  });

  final List<LeagueMember> members;
  final int index;
  final String? currentUserId;
  final MuscleGroup? featured;

  @override
  Widget build(BuildContext context) {
    final friend = members[index];
    final ownIndex = members.indexWhere(
      (member) => member.userId == currentUserId,
    );
    final own = ownIndex < 0 ? null : members[ownIndex];
    final last = friend.lastSession;
    final award = friend.dailyAward;
    final textTheme = Theme.of(context).textTheme
        .apply(bodyColor: AppColors.carbon, displayColor: AppColors.carbon);
    return Theme(
      data: ThemeData.light(useMaterial3: true).copyWith(textTheme: textTheme),
      child: Scaffold(
        backgroundColor: AppColors.base,
        appBar: AppBar(
          backgroundColor: AppColors.base,
          foregroundColor: AppColors.carbon,
          title: const Text('Perfil de Liga', style: _title),
        ),
        bottomNavigationBar:
            own != null && own.weeklyPoints <= friend.weeklyPoints
            ? SafeArea(
                top: false,
                maintainBottomViewPadding: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: LeagueTrainingAction(
                    members: members,
                    currentUserId: currentUserId,
                  ),
                ),
              )
            : null,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              _WeeklyMatchup(
                friend: friend,
                position: leaguePosition(members, index),
                own: own,
                ownPosition: own == null
                    ? null
                    : leaguePosition(members, ownIndex),
              ),
              const SizedBox(height: 12),
              _FriendMuscleMap(friend: friend, own: own, featured: featured),
              const SizedBox(height: 12),
              _LatestTraining(session: last),
              if (award != null) ...[
                const SizedBox(height: 10),
                _DailyResult(award: award),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WeeklyMatchup extends StatelessWidget {
  const _WeeklyMatchup({
    required this.friend,
    required this.position,
    required this.own,
    required this.ownPosition,
  });

  final LeagueMember friend;
  final int position;
  final LeagueMember? own;
  final int? ownPosition;

  @override
  Widget build(BuildContext context) {
    final mine = own;
    final name = friend.displayName.trim();
    final alias = friend.alias?.trim();
    final difference = friend.weeklyPoints - (mine?.weeklyPoints ?? 0);
    final maxScore = math.max(friend.weeklyPoints, mine?.weeklyPoints ?? 0);
    final message = switch (difference) {
      0 when maxScore == 0 => '¿Quién suma el primer punto?',
      0 => 'Están empatados en puntos.',
      1 => 'Te falta 1 punto para empatar.',
      -1 => 'Vas 1 punto arriba.',
      > 1 => 'Te faltan $difference puntos para empatar.',
      _ => 'Vas ${-difference} puntos arriba.',
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(22)),
        gradient: RadialGradient(
          center: Alignment.topRight,
          radius: 1.15,
          colors: [Color(0xff303625), Color(0xff181919), AppColors.carbon],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LeagueMemberAvatar(member: friend, size: 54),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? friend.name : name,
                      style: _title.copyWith(color: Colors.white, fontSize: 23),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (alias != null && alias.isNotEmpty && name.isNotEmpty)
                      Text(
                        '@$alias',
                        style: const TextStyle(color: Colors.white70),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.glassBorder),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                mine == null ? 'Clasificación' : 'Cara a cara',
                style: _title.copyWith(color: Colors.white, fontSize: 18),
              ),
              const Text(
                'Esta semana',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (mine != null) ...[
                Expanded(
                  child: _MatchScore(
                    name: 'Tú',
                    points: mine.weeklyPoints,
                    position: ownPosition!,
                    scale: maxScore,
                    accent: AppColors.volt,
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: _MatchScore(
                  name: friend.name,
                  points: friend.weeklyPoints,
                  position: position,
                  scale: maxScore,
                  accent: Colors.white,
                ),
              ),
            ],
          ),
          if (mine != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.volt.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                message,
                style: const TextStyle(
                  color: Color(0xffe4f4c9),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MatchScore extends StatelessWidget {
  const _MatchScore({
    required this.name,
    required this.points,
    required this.position,
    required this.scale,
    required this.accent,
  });

  final String name;
  final int points;
  final int position;
  final int scale;
  final Color accent;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(
            text: '$points',
            style: _score.copyWith(color: accent),
            children: const [
              TextSpan(
                text: ' pts',
                style: TextStyle(fontSize: 13, letterSpacing: 0),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 6),
      ExcludeSemantics(
        child: LinearProgressIndicator(
          value: scale == 0 ? 0 : points / scale,
          borderRadius: BorderRadius.circular(4),
          backgroundColor: AppColors.glassBorder,
          color: accent,
          minHeight: 4,
        ),
      ),
      const SizedBox(height: 5),
      Text('$position.º lugar', style: const TextStyle(color: Colors.white70)),
    ],
  );
}

class _FriendMuscleMap extends StatefulWidget {
  const _FriendMuscleMap({
    required this.friend,
    required this.own,
    required this.featured,
  });

  final LeagueMember friend;
  final LeagueMember? own;
  final MuscleGroup? featured;

  @override
  State<_FriendMuscleMap> createState() => _FriendMuscleMapState();
}

class _FriendMuscleMapState extends State<_FriendMuscleMap> {
  static const _groups = [
    MuscleGroup.legs,
    MuscleGroup.chestArms,
    MuscleGroup.core,
  ];
  late MuscleGroup _selected =
      widget.featured ??
      (widget.friend.legReps == null
          ? MuscleGroup.chestArms
          : MuscleGroup.legs);

  int? _reps(LeagueMember? member, MuscleGroup group) => switch (group) {
    MuscleGroup.legs => member?.legReps,
    MuscleGroup.core => member?.coreTotal,
    _ => member?.chestArmReps,
  };

  @override
  Widget build(BuildContext context) {
    final friend = widget.friend;
    final groups = _groups.where((group) => _reps(friend, group) != null);
    final reps = _reps(friend, _selected);
    final ownReps = _reps(widget.own, _selected);
    final rank = MuscleRank(reps ?? 0);
    final isCore = _selected == MuscleGroup.core;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Mapa muscular', style: _title),
          if (groups.isNotEmpty) ...[
            Text(
              // Servers that share the core total count the whole history.
              friend.coreTotal == null
                  ? 'Historial de Liga'
                  : 'Historial personal',
              style: _detail,
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 8,
              children: [
                for (final group in groups)
                  ChoiceChip(
                    label: Text(group.label),
                    selected: group == _selected,
                    showCheckmark: false,
                    labelStyle: const TextStyle(
                      color: AppColors.carbon,
                      fontWeight: FontWeight.w700,
                    ),
                    selectedColor: const Color(0xffe8f9c2),
                    backgroundColor: AppColors.base,
                    side: BorderSide(
                      color: group == _selected
                          ? const Color(0xff8ba648)
                          : AppColors.subtleBorder,
                    ),
                    onSelected: (_) => setState(() => _selected = group),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Flexible(
                flex: 4,
                child: Container(
                  height: 156,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(15)),
                    gradient: RadialGradient(
                      radius: .9,
                      colors: [Color(0xff42463b), AppColors.glowNeutral],
                    ),
                  ),
                  child: Center(
                    child: MuscleBodyMap(
                      figure: friend.figure ?? BodyFigure.male,
                      legReps: friend.legReps ?? 0,
                      chestArmReps: friend.chestArmReps ?? 0,
                      coreReps: friend.coreTotal ?? 0,
                      selected: reps == null ? null : _selected,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 5,
                child: reps == null
                    ? const Text(
                        'Sin mapa muscular disponible.',
                        style: _detail,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            container: true,
                            label: isCore
                                ? '$reps reps y segundos'
                                : '$reps reps confirmadas',
                            excludeSemantics: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$reps', style: _score),
                                Text(
                                  isCore
                                      ? 'Reps y segundos'
                                      : 'Reps confirmadas',
                                  style: _detail,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 9),
                          Row(
                            children: [
                              rank.shield(24),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  rank.label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (ownReps != null) ...[
                            const SizedBox(height: 9),
                            Text(
                              isCore ? 'Tú · $ownReps' : 'Tú · $ownReps reps',
                              style: _detail,
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LatestTraining extends StatelessWidget {
  const _LatestTraining({required this.session});

  final LeagueSession? session;

  @override
  Widget build(BuildContext context) {
    final last = session;
    final movement = last == null
        ? null
        : TrainingMovement.forId(last.exercise);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Última sesión confirmada', style: _title),
          const SizedBox(height: 10),
          if (last == null)
            const Text('Sin sesiones confirmadas para mostrar.', style: _detail)
          else
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.panelSoft,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: movement == null
                      ? const Icon(
                          Icons.fitness_center,
                          color: AppColors.carbon,
                        )
                      : ExercisePoseIcon(movement.id, width: 36, height: 34),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        movement?.label ?? last.exercise,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(_shortDate(last.endedAt.toLocal()), style: _detail),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${last.reps} reps',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DailyResult extends StatelessWidget {
  const _DailyResult({required this.award});

  final DailyAward award;

  @override
  Widget build(BuildContext context) => _Panel(
    color: const Color(0xffeefbc6),
    child: Row(
      children: [
        const Icon(Icons.emoji_events_outlined, color: AppColors.carbon),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                award.closed ? 'Ganador del día' : 'Líder del día',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Text('${award.label} · ${_shortDate(award.day)}', style: _detail),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.color = Colors.white});

  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: AppColors.subtleBorder),
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );
}
