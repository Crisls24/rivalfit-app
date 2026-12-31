import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/exercise/domain/models/exercise.dart';
import 'package:rivalfit/features/home/presentation/rank_tiers.dart';
import 'package:rivalfit/features/home/presentation/widgets/ranks_sheet.dart';

const _artSize = Size(1024, 1536);
const _bodyAsset = 'assets/progress/muscle-body.png';

/// Core work saved on this phone. It is not confirmed by the server.
typedef CoreActivity = ({int reps, int plankSeconds});

/// Mapa interactivo de los grupos musculares.
class MuscleMapCard extends StatefulWidget {
  final int legReps;
  final int chestArmReps;

  /// Without this data the map leaves the core group out instead of showing 0.
  final CoreActivity? core;

  /// Reps plus seconds, for a member whose split is not shared.
  final int? coreTotal;
  final MuscleGroup initialGroup;

  /// Opens the rank list. Left out when the map shows another member.
  final void Function(MuscleGroup group, int reps)? onRankTap;
  const MuscleMapCard({
    super.key,
    this.legReps = 0,
    this.chestArmReps = 0,
    this.core,
    this.coreTotal,
    this.initialGroup = MuscleGroup.legs,
    this.onRankTap,
  });

  @override
  State<MuscleMapCard> createState() => _MuscleMapCardState();
}

class _MuscleMapCardState extends State<MuscleMapCard> {
  late MuscleGroup _selected = widget.initialGroup;
  int? get _coreTotal => switch (widget.core) {
    final core? => core.reps + core.plankSeconds,
    null => widget.coreTotal,
  };
  List<MuscleGroup> get _groups => [
    MuscleGroup.chestArms,
    if (_coreTotal != null) MuscleGroup.core,
    MuscleGroup.legs,
  ];

  void _select(MuscleGroup group) {
    if (group == _selected) return;
    setState(() => _selected = group);
  }

  @override
  Widget build(BuildContext context) {
    final core = widget.core;
    final coreTotal = _coreTotal;
    final onRankTap = widget.onRankTap;
    final selectedReps = switch (_selected) {
      MuscleGroup.core => coreTotal ?? 0,
      MuscleGroup.legs => widget.legReps,
      _ => widget.chestArmReps,
    };
    final openRanks = onRankTap == null
        ? null
        : () => onRankTap(_selected, selectedReps);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF252629), Color(0xFF191A1D)],
        ),
        borderRadius: BorderRadius.all(Radius.circular(22)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Mapa muscular',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            Wrap(
              alignment: WrapAlignment.start,
              spacing: 6,
              children: [
                for (final group in _groups)
                  ChoiceChip(
                    label: Text(group.label),
                    selected: group == _selected,
                    onSelected: (_) => _select(group),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    selectedColor: AppColors.volt.withValues(alpha: 0.09),
                    backgroundColor: AppColors.glowNeutral,
                    side: BorderSide(
                      color: group == _selected
                          ? AppColors.volt
                          : AppColors.glassBorder,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 11,
                      color: group == _selected ? AppColors.volt : Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: AspectRatio(
                  aspectRatio: _artSize.aspectRatio,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final size = constraints.biggest;
                      return GestureDetector(
                        excludeFromSemantics: true,
                        onTapUp: (details) {
                          final position =
                              details.localPosition /
                              size.width *
                              _artSize.width;
                          for (final group in _groups) {
                            if (_bodyRegions[group]!.contains(position)) {
                              _select(group);
                              break;
                            }
                          }
                        },
                        child: MuscleBodyMap(
                          legReps: widget.legReps,
                          chestArmReps: widget.chestArmReps,
                          coreReps: coreTotal ?? 0,
                          selected: _selected,
                          animated: true,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (_selected == MuscleGroup.core)
              _MuscleDetail(
                group: _selected,
                reps: selectedReps,
                onTap: openRanks,
                amount: core == null
                    ? '$selectedReps reps y segundos'
                    : '${core.reps} reps · ${core.plankSeconds} s de plancha',
                firstStep: '1 rep o 1 s para Bronce',
              )
            else
              _MuscleDetail(
                group: _selected,
                reps: selectedReps,
                onTap: openRanks,
              ),
          ],
        ),
      ),
    );
  }
}

/// Shared artwork, with each group made of the material of its rank. The
/// optional outline and the moving light are used by the interactive map.
class MuscleBodyMap extends StatelessWidget {
  const MuscleBodyMap({
    super.key,
    required this.legReps,
    required this.chestArmReps,
    this.coreReps = 0,
    this.selected,
    this.animated = false,
  });
  final int legReps;
  final int chestArmReps;
  final int coreReps;
  final MuscleGroup? selected;
  final bool animated;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: _artSize.aspectRatio,
    child: Stack(
      fit: StackFit.expand,
      children: [
        _MuscleBody(
          levels: (
            legs: MuscleRank(legReps).level,
            core: MuscleRank(coreReps).level,
            chestArms: MuscleRank(chestArmReps).level,
          ),
          selected: selected,
          animated: animated,
        ),
        if (selected != null) CustomPaint(painter: _MuscleOutline(selected!)),
      ],
    ),
  );
}

class MuscleRank {
  const MuscleRank(this.reps);
  final int reps;
  int get level => rankProgress(muscleRanks, reps).level;
  RankTier get finish => muscleRanks[level];
  String get label => finish.name;
  Widget shield(double size) => RankEmblem(tier: finish, size: size);
}

typedef _Levels = ({int legs, int core, int chestArms});

extension on _Levels {
  Iterable<(MuscleGroup, int)> get trained => [
    (MuscleGroup.legs, legs),
    (MuscleGroup.core, core),
    (MuscleGroup.chestArms, chestArms),
  ].where((entry) => entry.$2 > 0);
}

/// Paints the gray body and, over each trained group, the same body in the
/// material of its rank. When animated, a light crosses the muscles now and
/// then; between passes nothing is redrawn.
class _MuscleBody extends StatefulWidget {
  const _MuscleBody({
    required this.levels,
    required this.selected,
    required this.animated,
  });
  final _Levels levels;
  final MuscleGroup? selected;
  final bool animated;

  @override
  State<_MuscleBody> createState() => _MuscleBodyState();
}

class _MuscleBodyState extends State<_MuscleBody>
    with SingleTickerProviderStateMixin {
  static const _rest = Duration(seconds: 3);

  final _art = <String, _LoadedArt>{};
  int? _pixelWidth;

  late final _shine =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1700),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _scheduleShine();
      });
  Timer? _nextShine;
  bool _canShine = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateShine();
  }

  @override
  void didUpdateWidget(_MuscleBody old) {
    super.didUpdateWidget(old);
    if (old.levels != widget.levels) _pixelWidth = null;
    _updateShine();
    if (_canShine && old.selected != widget.selected) _startShine();
  }

  /// Other tabs, a covering page or sheet, and reduced motion all stop it.
  void _updateShine() {
    final canShine =
        widget.animated &&
        widget.levels.trained.isNotEmpty &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (canShine == _canShine) return;
    _canShine = canShine;
    if (canShine) {
      _scheduleShine();
    } else {
      _nextShine?.cancel();
      _shine.reset();
    }
  }

  void _scheduleShine() {
    _nextShine?.cancel();
    _nextShine = Timer(
      _rest,
      () => _onScreen ? _startShine() : _scheduleShine(),
    );
  }

  void _startShine() {
    _nextShine?.cancel();
    _shine.forward(from: 0);
  }

  bool get _onScreen {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final area = box.localToGlobal(Offset.zero) & box.size;
    return area.overlaps(Offset.zero & MediaQuery.sizeOf(context));
  }

  void _resolve(int pixelWidth) {
    if (pixelWidth == _pixelWidth) return;
    _pixelWidth = pixelWidth;
    final configuration = createLocalImageConfiguration(context);
    // Listen after this build: a cached image reports back synchronously.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || pixelWidth != _pixelWidth) return;
      final old = Map.of(_art);
      _art.clear();
      for (final asset in {
        _bodyAsset,
        for (final (_, level) in widget.levels.trained)
          muscleRanks[level].bodyAsset,
      }) {
        _art[asset] = _LoadedArt(
          ResizeImage(
            AssetImage(asset),
            width: pixelWidth,
          ).resolve(configuration),
          onLoad: () {
            if (mounted) setState(() {});
          },
        );
      }
      // Painters must let go of the old images before their next frame.
      setState(() {});
      for (final art in old.values) {
        art.dispose();
      }
    });
  }

  @override
  void dispose() {
    _nextShine?.cancel();
    _shine.dispose();
    for (final art in _art.values) {
      art.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _resolve(
          math.min(
            _artSize.width.toInt(),
            math.max(1, (constraints.maxWidth * pixelRatio).ceil()),
          ),
        );
        final images = {
          for (final MapEntry(:key, :value) in _art.entries) key: ?value.image,
        };
        return Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(painter: _BodyPainter(images, widget.levels)),
            ),
            if (widget.animated)
              RepaintBoundary(
                child: CustomPaint(
                  painter: _ShinePainter(images, widget.levels, _shine),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Keeps one decoded image alive for as long as a painter may use it.
class _LoadedArt {
  _LoadedArt(this._stream, {required VoidCallback onLoad}) {
    _listener = ImageStreamListener((info, _) {
      _info?.dispose();
      _info = info;
      onLoad();
    });
    _stream.addListener(_listener);
  }
  final ImageStream _stream;
  late final ImageStreamListener _listener;
  ImageInfo? _info;

  ui.Image? get image => _info?.image;

  void dispose() {
    _stream.removeListener(_listener);
    _info?.dispose();
  }
}

/// From Diamante on, the group also glows.
bool _glows(int level) => level >= 5;

void _paintGlow(Canvas canvas, Path region, Size size, Color color, double k) {
  final unit = size.width / 200;
  for (final (width, alpha) in [(11.0, 0.10), (7.0, 0.16), (3.0, 0.4)]) {
    canvas.drawPath(
      region,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width * unit
        ..color = color.withValues(alpha: alpha * k),
    );
  }
}

void _paintArt(Canvas canvas, ui.Image image, Size size, Paint paint) =>
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      paint..filterQuality = FilterQuality.medium,
    );

class _BodyPainter extends CustomPainter {
  const _BodyPainter(this.images, this.levels);
  final Map<String, ui.Image> images;
  final _Levels levels;

  @override
  void paint(Canvas canvas, Size size) {
    final body = images[_bodyAsset];
    if (body == null) return;
    _paintArt(canvas, body, size, Paint());
    for (final (group, level) in levels.trained) {
      final tier = muscleRanks[level];
      final image = images[tier.bodyAsset];
      if (image == null) continue;
      final region = _scaledRegion(group, size);
      if (_glows(level)) _paintGlow(canvas, region, size, tier.accent, 1);
      canvas.save();
      canvas.clipPath(region);
      _paintArt(canvas, image, size, Paint());
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BodyPainter old) =>
      levels != old.levels || !mapEquals(images, old.images);
}

/// The light crossing the body. Glowing ranks also flare up with it.
class _ShinePainter extends CustomPainter {
  _ShinePainter(this.images, this.levels, this.progress)
    : super(repaint: progress);
  final Map<String, ui.Image> images;
  final _Levels levels;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t == 0 || t == 1) return;
    final flare = math.sin(t * math.pi);
    final band = size.height * 0.16;
    final center =
        -band + (size.height + band * 2) * Curves.easeInOut.transform(t);
    for (final (group, level) in levels.trained) {
      final tier = muscleRanks[level];
      final region = _scaledRegion(group, size);
      final image = images[tier.bodyAsset];
      if (_glows(level)) {
        _paintGlow(canvas, region, size, tier.accent, flare * 0.8);
      }
      canvas.save();
      canvas.clipPath(region);
      if (image != null && _glows(level)) {
        _paintArt(
          canvas,
          image,
          size,
          Paint()
            ..blendMode = BlendMode.plus
            ..color = Color.fromRGBO(0, 0, 0, flare * 0.26),
        );
      }
      canvas.drawRect(
        region.getBounds(),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(
            Offset(size.width * 0.35, center - band),
            Offset(size.width * 0.65, center + band),
            [
              tier.highlight.withValues(alpha: 0),
              tier.highlight.withValues(alpha: 0.42),
              tier.highlight.withValues(alpha: 0),
            ],
            const [0, 0.5, 1],
          ),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ShinePainter old) =>
      levels != old.levels || !mapEquals(images, old.images);
}

class _MuscleDetail extends StatelessWidget {
  final MuscleGroup group;

  final int reps;
  final String? amount;
  final String firstStep;
  final VoidCallback? onTap;
  const _MuscleDetail({
    required this.group,
    required this.reps,
    this.amount,
    this.firstStep = '1 rep para Bronce',
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final rank = MuscleRank(reps);
    final progress = rankProgress(muscleRanks, reps);
    final missing = progress.missing;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: AppColors.glassBackground,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.glassBorder),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    rank.shield(56),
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
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            rank.label,
                            style: TextStyle(
                              color: rank.finish.highlight,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            amount ?? '$reps reps confirmadas',
                            style: TextStyle(color: Colors.white, fontSize: 12),
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: progress.fraction,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(8),
                            color: AppColors.volt,
                            backgroundColor: AppColors.glassBorder,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            reps == 0
                                ? firstStep
                                : missing == null
                                ? 'Rango máximo'
                                : '${groupedReps(missing)} más para '
                                      '${muscleRanks[progress.level + 1].name}',
                            style: TextStyle(
                              color: AppColors.textGray,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (onTap != null) ...[
                  const SizedBox(height: 10),
                  const SeeRanksLabel(color: AppColors.volt),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MuscleOutline extends CustomPainter {
  const _MuscleOutline(this.group);
  final MuscleGroup group;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    _scaledRegion(group, size),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.5
      ..color = AppColors.volt,
  );

  @override
  bool shouldRepaint(_MuscleOutline old) => group != old.group;
}

Path _scaledRegion(MuscleGroup group, Size size) {
  final scale = size.width / _artSize.width;
  return _bodyRegions[group]!.transform(
    (Matrix4.diagonal3Values(scale, scale, 1)).storage,
  );
}

// Coordinates follow the source image. The same paths drive clipping, the
// selection outline and hit testing.
final _bodyRegions = {
  MuscleGroup.legs: _bilateral(
    Path()
      ..moveTo(357, 771)
      ..cubicTo(397, 779, 459, 827, 499, 861)
      ..cubicTo(485, 925, 460, 972, 449, 1016)
      ..cubicTo(440, 1050, 432, 1076, 422, 1097)
      ..cubicTo(432, 1145, 448, 1197, 408, 1242)
      ..cubicTo(393, 1281, 382, 1327, 380, 1359)
      ..quadraticBezierTo(354, 1351, 330, 1358)
      ..cubicTo(335, 1294, 318, 1232, 313, 1184)
      ..cubicTo(306, 1127, 332, 1096, 344, 1068)
      ..cubicTo(341, 1031, 351, 1015, 342, 988)
      ..cubicTo(313, 925, 328, 851, 357, 771)
      ..close(),
  ),
  MuscleGroup.core: Path()
    ..moveTo(383, 429)
    ..cubicTo(429, 451, 472, 446, 512, 430)
    ..cubicTo(552, 446, 595, 451, 641, 429)
    ..cubicTo(654, 490, 617, 532, 625, 582)
    ..quadraticBezierTo(633, 615, 622, 638)
    ..cubicTo(565, 672, 460, 675, 402, 638)
    ..quadraticBezierTo(391, 615, 399, 582)
    ..cubicTo(407, 532, 370, 490, 383, 429)
    ..close(),
  MuscleGroup.chestArms: _bilateral(
    Path()
      ..moveTo(512, 316)
      ..cubicTo(486, 285, 449, 297, 416, 299)
      ..cubicTo(339, 265, 262, 315, 278, 413)
      ..cubicTo(253, 448, 263, 490, 249, 526)
      ..cubicTo(197, 566, 208, 659, 173, 731)
      ..quadraticBezierTo(192, 733, 219, 751)
      ..cubicTo(244, 689, 299, 650, 314, 590)
      ..cubicTo(323, 532, 356, 500, 362, 426)
      ..quadraticBezierTo(365, 409, 380, 429)
      ..cubicTo(421, 452, 474, 443, 512, 426)
      ..close(),
  ),
};

Path _bilateral(Path left) => Path()
  ..addPath(left, Offset.zero)
  ..addPath(
    left.transform(
      (Matrix4.translationValues(
        _artSize.width,
        0,
        0,
      )..scaleByDouble(-1, 1, 1, 1)).storage,
    ),
    Offset.zero,
  );
