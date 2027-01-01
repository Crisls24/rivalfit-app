import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;
import 'package:rivalfit/features/exercise/domain/models/exercise.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/home/presentation/widgets/muscle_map_card.dart';

import '../../domain/models/league.dart';
import 'league_friend_profile.dart';
import 'league_member_avatar.dart';

const _heading = TextStyle(
  fontSize: 22,
  fontWeight: FontWeight.w900,
  height: 1.15,
  letterSpacing: -.6,
);

extension on LeagueMember {
  // Mi progreso has no preferred group. Use confirmed reps, with a stable
  // chest/arms-first tie break matching the order of its map legend.
  MuscleGroup? get featured {
    final chest = chestArmReps ?? 0;
    final legs = legReps ?? 0;
    final core = coreTotal ?? 0;
    if (chest == 0 && legs == 0 && core == 0) return null;
    if (core > chest && core > legs) return MuscleGroup.core;
    return chest >= legs ? MuscleGroup.chestArms : MuscleGroup.legs;
  }

  bool get hasMap => legReps != null && chestArmReps != null;
  String get groupLabel =>
      featured?.label ?? (hasMap ? 'Sin entrenar' : 'Sin datos');
  MuscleRank get rank => MuscleRank(
    math.max(coreTotal ?? 0, math.max(legReps ?? 0, chestArmReps ?? 0)),
  );
}

class LeagueStandings extends StatelessWidget {
  const LeagueStandings({
    super.key,
    required this.members,
    required this.currentUserId,
    this.ownFigure = BodyFigure.male,
  });
  final List<LeagueMember> members;
  final String? currentUserId;

  /// The account's own choice, which is newer than the one in the ranking.
  final BodyFigure ownFigure;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) return const SizedBox.shrink();
    final emptyWeek = members.every((m) => m.weeklyPoints == 0);
    final winner = members.where((m) => m.dailyAward != null).firstOrNull;
    final podium = [if (members.length > 1) 1, 0, if (members.length > 2) 2];
    void openMember(LeagueMember member) {
      final index = members.indexOf(member);
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => member.userId == currentUserId
              ? _LeagueMemberPage(
                  figure: ownFigure,
                  member: member,
                  position: leaguePosition(members, index),
                )
              : LeagueFriendProfile(
                  members: members,
                  index: index,
                  currentUserId: currentUserId,
                  featured: member.featured,
                ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Text(
          emptyWeek ? '¿Quién suma primero?' : 'Podio semanal',
          style: _heading,
        ),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            gradient: const RadialGradient(
              center: Alignment(0, -.65),
              radius: 1.15,
              colors: [Color(0xff474540), Color(0xff262628), Color(0xff18181a)],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            child: LayoutBuilder(
              builder: (context, box) {
                final height = math.min(
                  180.0,
                  (box.maxWidth / podium.length - 6) * 1.5,
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final index in podium)
                      Expanded(
                        child: _PodiumEntry(
                          member: members[index],
                          position: leaguePosition(members, index),
                          self: members[index].userId == currentUserId,
                          figure: members[index].userId == currentUserId
                              ? ownFigure
                              : members[index].figure ?? BodyFigure.male,
                          height: height,
                          leading:
                              !emptyWeek && leaguePosition(members, index) == 1,
                          emptyWeek: emptyWeek,
                          onTap: () => openMember(members[index]),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        if (winner != null && members.length > 1)
          _AwardCard(
            member: winner,
            self: winner.userId == currentUserId,
            onTap: () => openMember(winner),
          ),
        if (members.length > 3) ...[
          const SizedBox(height: 20),
          const Text('Clasificación', style: _heading),
          const SizedBox(height: 6),
          for (var index = 3; index < members.length; index++)
            _StandingRow(
              member: members[index],
              position: leaguePosition(members, index),
              self: members[index].userId == currentUserId,
              onTap: () => openMember(members[index]),
            ),
        ],
      ],
    );
  }
}

class _PodiumEntry extends StatelessWidget {
  const _PodiumEntry({
    required this.member,
    required this.position,
    required this.height,
    required this.leading,
    required this.self,
    required this.emptyWeek,
    required this.figure,
    required this.onTap,
  });
  final LeagueMember member;
  final int position;
  final double height;
  final bool leading, self, emptyWeek;
  final BodyFigure figure;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final medal = emptyWeek
        ? Colors.white70
        : switch (position) {
            1 => const Color(0xffffd487),
            2 => const Color(0xffd7dbdf),
            3 => const Color(0xffe7b18e),
            _ => Colors.white70,
          };
    final textScale = MediaQuery.textScalerOf(context);
    return Semantics(
      button: true,
      label: 'Consultar a ${member.name}',
      child: InkWell(
        key: ValueKey('member-${member.userId}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(
            children: [
              Text(
                '$position.º',
                style: TextStyle(
                  color: medal,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                ),
              ),
              SizedBox(
                height: height,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    height: leading ? height : height / 1.15,
                    child: MuscleBodyMap(
                      figure: figure,
                      legReps: member.legReps ?? 0,
                      chestArmReps: member.chestArmReps ?? 0,
                      coreReps: member.coreTotal ?? 0,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: math.max(28, textScale.scale(13) * 1.4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    LeagueMemberAvatar(member: member, size: 22),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        member.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: self ? AppColors.volt : Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${member.weeklyPoints} pts',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 7),
              SizedBox(
                height: textScale.scale(11) * 2.6,
                child: Text(
                  member.groupLabel,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.2,
                  ),
                  maxLines: 2,
                ),
              ),
              if (member.featured != null)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    member.rank.shield(17),
                    const SizedBox(width: 2),
                    Flexible(
                      child: Text(
                        member.rank.label,
                        style: TextStyle(
                          color: member.rank.finish.highlight,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StandingRow extends StatelessWidget {
  const _StandingRow({
    required this.member,
    required this.position,
    required this.self,
    required this.onTap,
  });
  final LeagueMember member;
  final int position;
  final bool self;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: self ? const Color(0xffeefbc6) : Colors.transparent,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      key: ValueKey('member-${member.userId}'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 27,
              child: Text(
                '$position',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
            ),
            LeagueMemberAvatar(member: member, size: 36),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${member.name}${self ? ' · Tú' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    [
                      member.groupLabel,
                      if (member.featured != null) member.rank.label,
                    ].join(' · '),
                    style: const TextStyle(
                      color: AppColors.grayMain,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${member.weeklyPoints} pts',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    ),
  );
}

class _AwardCard extends StatelessWidget {
  const _AwardCard({
    required this.member,
    required this.self,
    required this.onTap,
  });
  final LeagueMember member;
  final bool self;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final award = member.dailyAward!;
    final date = '${award.day.day}/${award.day.month}';
    final running =
        !award.closed && leagueDayTimeLeft(award.day, DateTime.now()) != null;
    final points = award.points;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(19),
            gradient: const RadialGradient(
              center: Alignment(.75, -.1),
              radius: 1.2,
              colors: [Color(0xff4b5230), Color(0xff262628), Color(0xff18181a)],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(19),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.volt,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            child: Text(
                              award.closed
                                  ? 'GANADOR DEL DÍA · $date'
                                  : running
                                  ? 'LÍDER DE HOY'
                                  : 'LÍDER DEL DÍA · $date',
                              style: const TextStyle(
                                color: AppColors.carbon,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: .4,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Long names shrink before they are cut.
                        LayoutBuilder(
                          builder: (context, box) => FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: box.maxWidth * 1.6,
                              ),
                              child: Text(
                                self ? '¡Eres tú!' : member.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900,
                                  height: 1.2,
                                  letterSpacing: -.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              points == null
                                  ? '${award.reps} ${award.reps == 1 ? 'rep' : 'reps'}'
                                  : '$points ${points == 1 ? 'punto' : 'puntos'}',
                              style: const TextStyle(
                                color: AppColors.volt,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (running) _DayTimeLeft(day: award.day),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ExcludeSemantics(
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: AppColors.volt,
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2.5),
                        child: LeagueMemberAvatar(member: member, size: 68),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Time until the league day ends, or null once it has ended. The server closes
/// each day at midnight in Mexico City, which is UTC-6 all year.
@visibleForTesting
String? leagueDayTimeLeft(DateTime day, DateTime now) {
  final left = DateTime.utc(
    day.year,
    day.month,
    day.day + 1,
    6,
  ).difference(now);
  if (left <= Duration.zero) return null;
  final minutes = left.inMinutes % 60;
  if (left.inHours == 0) {
    return minutes == 0
        ? 'Termina en menos de 1 min'
        : 'Termina en $minutes min';
  }
  return 'Termina en ${left.inHours} h${minutes == 0 ? '' : ' $minutes min'}';
}

class _DayTimeLeft extends StatefulWidget {
  const _DayTimeLeft({required this.day});
  final DateTime day;

  @override
  State<_DayTimeLeft> createState() => _DayTimeLeftState();
}

class _DayTimeLeftState extends State<_DayTimeLeft> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.schedule_rounded, size: 14, color: Colors.white70),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          leagueDayTimeLeft(widget.day, DateTime.now()) ?? 'Día terminado',
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );
}

class _LeagueMemberPage extends StatelessWidget {
  const _LeagueMemberPage({
    required this.member,
    required this.position,
    required this.figure,
  });

  final LeagueMember member;
  final int position;
  final BodyFigure figure;

  @override
  Widget build(BuildContext context) {
    final last = member.lastSession;
    final ended = last?.endedAt.toLocal();
    final alias = member.alias?.trim();
    final exercise = last == null
        ? null
        : TrainingMovement.forId(last.exercise)?.label ?? last.exercise;

    final textTheme = Theme.of(context).textTheme
        .apply(bodyColor: AppColors.carbon, displayColor: AppColors.carbon);
    return Theme(
      data: ThemeData.light(useMaterial3: true).copyWith(textTheme: textTheme),
      child: Scaffold(
        backgroundColor: AppColors.base,
        appBar: AppBar(
          backgroundColor: AppColors.base,
          title: const Text('Tu perfil en Liga'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.carbon,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        LeagueMemberAvatar(member: member, size: 58),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                member.displayName.trim().isEmpty
                                    ? member.name
                                    : member.displayName,
                                style: _heading.copyWith(color: Colors.white),
                              ),
                              if (alias != null && alias.isNotEmpty)
                                Text(
                                  '@$alias',
                                  style: const TextStyle(color: Colors.white70),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '$position.º lugar · ${member.weeklyPoints} pts esta semana',
                      style: const TextStyle(
                        color: AppColors.volt,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _MemberPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Última sesión confirmada',
                      style: TextStyle(
                        color: AppColors.carbon,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (last != null) ...[
                      Text(
                        '$exercise · ${last.reps} ${last.reps == 1 ? 'repetición' : 'repeticiones'}',
                      ),
                      Text(
                        '${ended!.day}/${ended.month}/${ended.year}',
                        style: const TextStyle(color: AppColors.grayMain),
                      ),
                    ] else
                      const Text(
                        'Sin sesiones confirmadas para mostrar.',
                        style: TextStyle(color: AppColors.grayMain),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (member.hasMap)
                MuscleMapCard(
                  figure: figure,
                  legReps: member.legReps!,
                  chestArmReps: member.chestArmReps!,
                  coreTotal: member.coreTotal,
                  initialGroup: member.featured ?? MuscleGroup.legs,
                )
              else
                _MemberPanel(
                  child: Column(
                    children: [
                      const Text('Mapa muscular', style: _heading),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 130,
                        child: MuscleBodyMap(
                          figure: figure,
                          legReps: 0,
                          chestArmReps: 0,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Sin mapa muscular disponible.',
                        style: TextStyle(color: AppColors.grayMain),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberPanel extends StatelessWidget {
  const _MemberPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.subtleBorder),
    ),
    padding: const EdgeInsets.all(14),
    child: child,
  );
}
