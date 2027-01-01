import 'package:flutter/material.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show BodyFigure;

/// One step of a rank ladder: where it starts, its emblem and its colors.
class RankTier {
  const RankTier(
    this.name,
    this.minReps,
    this._art,
    this.highlight,
    this.midtone,
    this.shadow,
    this.accent,
  );

  final String name;
  final int minReps;
  final String _art;
  final Color highlight;
  final Color midtone;
  final Color shadow;
  final Color accent;

  String get asset => 'assets/ranks/$_art.webp';

  /// The whole body in this rank's material. Only muscle ranks above the
  /// first one have it.
  String bodyAsset(BodyFigure figure) {
    final prefix = switch (figure) {
      BodyFigure.male => 'cuerpo_',
      BodyFigure.female => 'cuerpo_mujer_',
    };
    return 'assets/ranks/${_art.replaceFirst('musculo_', prefix)}.webp';
  }
}

/// Global ladder: warriors and beasts, earned with every confirmed rep.
const globalRanks = [
  RankTier(
    'Novato',
    0,
    'global_novato',
    Color(0xFFE3E8EE),
    Color(0xFF8893A3),
    Color(0xFF3A424E),
    Color(0xFFAEBBCB),
  ),
  RankTier(
    'Principiante',
    50,
    'global_principiante',
    Color(0xFFEEFFC2),
    Color(0xFF97D02B),
    Color(0xFF35580C),
    Color(0xFFB8FF00),
  ),
  RankTier(
    'Retador',
    200,
    'global_retador',
    Color(0xFFD2FFF6),
    Color(0xFF1FBFA4),
    Color(0xFF0A5750),
    Color(0xFF3DFFDC),
  ),
  RankTier(
    'Intermedio',
    500,
    'global_intermedio',
    Color(0xFFFFE2BC),
    Color(0xFFFF7A00),
    Color(0xFF7A3200),
    Color(0xFFFFA040),
  ),
  RankTier(
    'Aguerrido',
    1000,
    'global_aguerrido',
    Color(0xFFFFE9A0),
    Color(0xFFE0A100),
    Color(0xFF7A1E00),
    Color(0xFFFFC933),
  ),
  RankTier(
    'Avanzado',
    2000,
    'global_avanzado',
    Color(0xFFFFD0CC),
    Color(0xFFFF3D3D),
    Color(0xFF7C0C14),
    Color(0xFFFF6B5E),
  ),
  RankTier(
    'Élite',
    5000,
    'global_elite',
    Color(0xFFF0FAFF),
    Color(0xFF5AA9F0),
    Color(0xFF1B3F86),
    Color(0xFF7CD0FF),
  ),
  RankTier(
    'Maestro',
    10000,
    'global_maestro',
    Color(0xFFE6FF9C),
    Color(0xFF4E5A34),
    Color(0xFF12160B),
    Color(0xFFB8FF00),
  ),
  RankTier(
    'Gran maestro',
    20000,
    'global_gran_maestro',
    Color(0xFFFFF0C0),
    Color(0xFFA25BFF),
    Color(0xFF3C0F86),
    Color(0xFFFFCB3D),
  ),
  RankTier(
    'Titán',
    35000,
    'global_titan',
    Color(0xFFFFE0A0),
    Color(0xFF8C4A34),
    Color(0xFF2A100B),
    Color(0xFFFF5A1A),
  ),
  RankTier(
    'Inmortal',
    60000,
    'global_inmortal',
    Color(0xFFFFD9E6),
    Color(0xFFE01550),
    Color(0xFF50061F),
    Color(0xFFFF2E6A),
  ),
  RankTier(
    'Leyenda',
    100000,
    'global_leyenda',
    Color(0xFFFFFFFF),
    Color(0xFFFFC928),
    Color(0xFF8F4E00),
    Color(0xFFB8FF00),
  ),
];

/// Muscle ladder: metals, gems and cosmic matter, earned by each group.
const muscleRanks = [
  RankTier(
    'Sin entrenar',
    0,
    'musculo_sin_entrenar',
    Color(0xFFC9D0D8),
    Color(0xFF6F7885),
    Color(0xFF343B45),
    Color(0xFF9AA4B2),
  ),
  RankTier(
    'Bronce',
    1,
    'musculo_bronce',
    Color(0xFFFFD9A8),
    Color(0xFFD07C3E),
    Color(0xFF6B3015),
    Color(0xFFFFA45C),
  ),
  RankTier(
    'Plata',
    50,
    'musculo_plata',
    Color(0xFFFFFFFF),
    Color(0xFFAEBBC9),
    Color(0xFF4F5C6B),
    Color(0xFFDCEBFA),
  ),
  RankTier(
    'Oro',
    200,
    'musculo_oro',
    Color(0xFFFFF6B8),
    Color(0xFFF5B716),
    Color(0xFF8A5200),
    Color(0xFFFFD84A),
  ),
  RankTier(
    'Platino',
    500,
    'musculo_platino',
    Color(0xFFF2FFFB),
    Color(0xFF7FD6C8),
    Color(0xFF256B68),
    Color(0xFF9FFFEA),
  ),
  RankTier(
    'Diamante',
    1200,
    'musculo_diamante',
    Color(0xFFFFFFFF),
    Color(0xFF5CC8FF),
    Color(0xFF1459B8),
    Color(0xFF8FE3FF),
  ),
  RankTier(
    'Obsidiana',
    2500,
    'musculo_obsidiana',
    Color(0xFFC9A6FF),
    Color(0xFF4B2A7A),
    Color(0xFF150A26),
    Color(0xFFB45CFF),
  ),
  RankTier(
    'Plasma',
    5000,
    'musculo_plasma',
    Color(0xFFFFD6FA),
    Color(0xFFFF3DBB),
    Color(0xFF6A0A7A),
    Color(0xFFFF7AE5),
  ),
  RankTier(
    'Supernova',
    10000,
    'musculo_supernova',
    Color(0xFFFFFBE0),
    Color(0xFFFF8A1F),
    Color(0xFFC31414),
    Color(0xFFFFD04A),
  ),
  RankTier(
    'Cósmico',
    20000,
    'musculo_cosmico',
    Color(0xFFD6FFF9),
    Color(0xFF4C6BFF),
    Color(0xFF2B128F),
    Color(0xFF37F5E1),
  ),
  RankTier(
    'Divino',
    40000,
    'musculo_divino',
    Color(0xFFFFFFFF),
    Color(0xFFFFE489),
    Color(0xFFC98A1C),
    Color(0xFFFFF3B0),
  ),
];

/// Position of [reps] in a ladder. [missing] is null at the highest rank.
({int level, double fraction, int? missing}) rankProgress(
  List<RankTier> tiers,
  int reps,
) {
  final level = tiers.lastIndexWhere((tier) => reps >= tier.minReps);
  if (level == tiers.length - 1) {
    return (level: level, fraction: 1, missing: null);
  }
  final start = tiers[level].minReps;
  final end = tiers[level + 1].minReps;
  return (
    level: level,
    fraction: (reps - start) / (end - start),
    missing: end - reps,
  );
}

/// 12500 -> 12,500
String groupedReps(int value) => value.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (match) => '${match[1]},',
);

class RankEmblem extends StatelessWidget {
  const RankEmblem({super.key, required this.tier, required this.size});

  final RankTier tier;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    tier.asset,
    width: size,
    height: size,
    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}
