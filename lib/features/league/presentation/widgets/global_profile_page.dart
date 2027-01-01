import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/images/saved_photo.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;
import 'package:rivalfit/features/exercise/domain/models/exercise.dart';
import 'package:rivalfit/features/home/presentation/rank_tiers.dart';
import 'package:rivalfit/features/home/presentation/widgets/muscle_map_card.dart';

import '../../data/global_ranking_repository.dart';
import '../../domain/models/global_ranking.dart';
import '../controllers/global_ranking_provider.dart';

extension GlobalRivalTier on GlobalRival {
  RankTier get tier => globalRanks[rankProgress(globalRanks, rankFrom).level];
}

const _background = Color(0xFF111113);

/// What strangers can see of someone in the global ranking.
class GlobalProfilePage extends ConsumerWidget {
  const GlobalProfilePage(this.rival, {super.key});
  final GlobalRival rival;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tier = rival.tier;
    final profile = ref.watch(globalProfileProvider(rival.alias));
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(
          rival.isMe ? 'Así te ven los demás' : 'Perfil',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: tier.accent, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: tier.midtone.withValues(alpha: .45),
                      blurRadius: 36,
                    ),
                  ],
                ),
                child: GlobalRivalAvatar(rival, size: 124),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '@${rival.alias}',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w900,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RankEmblem(tier: tier, size: 34),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    tier.name,
                    style: TextStyle(
                      color: tier.highlight,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${rival.place}.º lugar · ${groupedReps(rival.points)} '
              '${rival.points == 1 ? 'punto' : 'puntos'} esta semana',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 18),
            if (profile.isLoading)
              const SizedBox(
                height: 330,
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.volt),
                ),
              )
            else if (profile.hasError)
              _Notice(
                switch (profile.error) {
                  final GlobalRankingException error => error.message,
                  _ => 'No pudimos cargar su perfil. Inténtalo de nuevo.',
                },
                onRetry: () =>
                    ref.invalidate(globalProfileProvider(rival.alias)),
              )
            else if (profile.value case final body?)
              _Body(body)
            else
              _Notice(
                rival.isMe
                    ? 'No muestras tu cuerpo. Puedes cambiarlo con el ojito '
                          'de Global.'
                    : 'Esta persona no muestra su cuerpo.',
              ),
          ],
        ),
      ),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body(this.profile);
  final GlobalProfile profile;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  MuscleGroup? _selected;

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    return Column(
      children: [
        MergeSemantics(
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  groupedReps(profile.totalReps),
                  style: const TextStyle(
                    color: AppColors.volt,
                    fontSize: 46,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.5,
                    height: 1.1,
                  ),
                ),
              ),
              const Text(
                'reps en total',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          height: 330,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(22)),
            gradient: RadialGradient(
              radius: .8,
              colors: [Color(0xFF42463B), Color(0xFF1B1C1E)],
            ),
          ),
          child: Center(
            child: MuscleBodyMap(
              figure: profile.figure ?? BodyFigure.male,
              legReps: profile.squats,
              chestArmReps: profile.pushUps,
              coreReps: profile.coreTotal,
              selected: _selected,
            ),
          ),
        ),
        const SizedBox(height: 10),
        for (final (group, total, done) in [
          (
            MuscleGroup.chestArms,
            profile.pushUps,
            [(groupedReps(profile.pushUps), 'lagartijas')],
          ),
          (
            MuscleGroup.core,
            profile.coreTotal,
            [
              (groupedReps(profile.crunches), 'abdominales'),
              (_time(profile.plankSeconds), 'de plancha'),
            ],
          ),
          (
            MuscleGroup.legs,
            profile.squats,
            [(groupedReps(profile.squats), 'sentadillas')],
          ),
        ])
          _MuscleRow(
            group: group,
            rank: MuscleRank(total),
            done: done,
            selected: _selected == group,
            onTap: () =>
                setState(() => _selected = _selected == group ? null : group),
          ),
      ],
    );
  }
}

String _time(int seconds) {
  if (seconds < 60) return '$seconds s';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return '${groupedReps(minutes ~/ 60)} h${rest == 0 ? '' : ' $rest min'}';
}

class _MuscleRow extends StatelessWidget {
  const _MuscleRow({
    required this.group,
    required this.rank,
    required this.done,
    required this.selected,
    required this.onTap,
  });

  final MuscleGroup group;
  final MuscleRank rank;

  /// An amount and its exercise, one per line.
  final List<(String, String)> done;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
          decoration: BoxDecoration(
            color: const Color(0x12FFFFFF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.volt : AppColors.glassBorder,
            ),
          ),
          child: Row(
            children: [
              rank.shield(42),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      rank.label,
                      style: TextStyle(
                        color: rank.finish.highlight,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Large text shrinks here instead of pushing the name out.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (amount, exercise) in done)
                        Text.rich(
                          TextSpan(
                            text: amount,
                            children: [
                              TextSpan(
                                text: ' $exercise',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: done.length == 1 ? 18 : 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.message, {this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: const Color(0x12FFFFFF),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 14,
            height: 1.4,
          ),
        ),
        if (onRetry != null)
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(foregroundColor: AppColors.volt),
            child: const Text('Reintentar'),
          ),
      ],
    ),
  );
}

class GlobalRivalAvatar extends StatelessWidget {
  const GlobalRivalAvatar(this.rival, {super.key, required this.size});
  final GlobalRival rival;
  final double size;

  @override
  Widget build(BuildContext context) {
    final photo = rival.photoUrl?.trim() ?? '';
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: const Color(0xFFE3E7DC),
        foregroundColor: AppColors.carbon,
        foregroundImage: photo.isEmpty ? null : SavedPhoto(photo),
        onForegroundImageError: photo.isEmpty ? null : (_, _) {},
        child: Text(
          rival.alias.characters.first.toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size * .4, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}
