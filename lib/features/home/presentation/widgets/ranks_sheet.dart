import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/exercise/domain/models/exercise.dart';
import 'package:rivalfit/features/home/presentation/rank_tiers.dart';
import 'package:rivalfit/features/home/presentation/training_progress.dart';

/// Shows every global rank. Without [progress] no rank is marked as current.
Future<void> showGlobalRanksSheet(
  BuildContext context, {
  required TrainingProgress? progress,
}) => _showRanks(
  context,
  title: 'Rango global',
  subtitle: 'Sube con todas tus repeticiones confirmadas.',
  tiers: globalRanks,
  reps: progress?.confirmedReps,
);

/// Shows every rank of a muscle [group]. Without [reps] none is current.
Future<void> showMuscleRanksSheet(
  BuildContext context, {
  required MuscleGroup group,
  required int? reps,
}) => _showRanks(
  context,
  title: 'Rangos de ${group.label.toLowerCase()}',
  subtitle: group == MuscleGroup.core
      ? 'Cada repetición y cada segundo de plancha cuentan.'
      : 'Cada grupo muscular tiene su propio rango.',
  tiers: muscleRanks,
  reps: reps,
  one: group == MuscleGroup.core ? 'rep o segundo' : 'rep',
  many: group == MuscleGroup.core ? 'reps o segundos' : 'reps',
);

Future<void> _showRanks(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<RankTier> tiers,
  required int? reps,
  String one = 'rep',
  String many = 'reps',
}) {
  final progress = reps == null ? null : rankProgress(tiers, reps);
  final missing = progress?.missing;
  String amount(int value) =>
      '${groupedReps(value)} ${value == 1 ? one : many}';
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF191A1D),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              subtitle,
              style: const TextStyle(color: AppColors.textGray, fontSize: 13),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, tier) in tiers.indexed)
                    _RankTile(
                      tier: tier,
                      requirement: tier.minReps == 0
                          ? 'Punto de partida'
                          : 'Desde ${amount(tier.minReps)}',
                      isCurrent: index == progress?.level,
                      isReached: progress != null && index < progress.level,
                      fraction: index == progress?.level
                          ? progress?.fraction
                          : null,
                      nextStep: index != progress?.level
                          ? null
                          : missing == null
                          ? 'Llegaste al rango más alto.'
                          : '${missing == 1 ? 'Te falta' : 'Te faltan'} '
                                '${amount(missing)} para '
                                '${tiers[index + 1].name}',
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _RankTile extends StatefulWidget {
  const _RankTile({
    required this.tier,
    required this.requirement,
    required this.isCurrent,
    required this.isReached,
    this.nextStep,
    this.fraction,
  });

  final RankTier tier;
  final String requirement;
  final bool isCurrent;
  final bool isReached;
  final String? nextStep;
  final double? fraction;

  @override
  State<_RankTile> createState() => _RankTileState();
}

class _RankTileState extends State<_RankTile> {
  @override
  void initState() {
    super.initState();
    if (!widget.isCurrent) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            widget.tier.midtone.withValues(alpha: 0.32),
            widget.tier.shadow.withValues(alpha: 0.18),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.isCurrent ? AppColors.volt : AppColors.glassBorder,
        ),
      ),
      child: Row(
        children: [
          RankEmblem(tier: widget.tier, size: 76),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.tier.name,
                  style: TextStyle(
                    color: widget.tier.highlight,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  widget.requirement,
                  style: const TextStyle(
                    color: AppColors.textGray,
                    fontSize: 12,
                  ),
                ),
                if (widget.fraction != null) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: widget.fraction,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(8),
                    color: AppColors.volt,
                    backgroundColor: AppColors.glassBorder,
                  ),
                ],
                if (widget.nextStep != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    widget.nextStep!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (widget.isCurrent)
            const Text(
              'Tu rango',
              style: TextStyle(
                color: AppColors.volt,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            )
          else if (widget.isReached)
            const Icon(
              Icons.check_circle_rounded,
              color: AppColors.volt,
              size: 20,
              semanticLabel: 'Alcanzado',
            ),
        ],
      ),
    ),
  );
}

/// Hint shown inside the cards that open the rank list.
class SeeRanksLabel extends StatelessWidget {
  const SeeRanksLabel({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          'Ver todos los rangos',
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      Icon(Icons.chevron_right_rounded, color: color, size: 18),
    ],
  );
}
