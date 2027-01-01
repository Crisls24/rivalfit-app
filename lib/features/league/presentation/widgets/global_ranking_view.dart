import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/widgets/sheet_keyboard_inset.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/home/presentation/rank_tiers.dart';
import 'package:rivalfit/features/profile/presentation/profile_alias.dart';

import '../../data/global_ranking_repository.dart';
import '../../domain/models/global_ranking.dart';
import '../controllers/global_ranking_provider.dart';
import 'global_profile_page.dart';
import 'league_dialogs.dart';

String _points(int value) => value == 1 ? 'pt' : 'pts';

/// Weekly ranking of everyone who agreed to appear.
class GlobalRankingView extends ConsumerStatefulWidget {
  const GlobalRankingView({super.key});

  static const background = Color(0xFF111113);

  @override
  ConsumerState<GlobalRankingView> createState() => _GlobalRankingViewState();
}

class _GlobalRankingViewState extends ConsumerState<GlobalRankingView> {
  bool _asked = false;

  Future<void> _choose(GlobalRanking ranking) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF191A1D),
      builder: (_) => _VisibilitySheet(ranking: ranking),
    );
    if (changed == true && mounted) ref.invalidate(globalRankingProvider);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(globalRankingProvider);
    final ranking = state.valueOrNull;
    // Asked once per visit until there is an answer. Whoever agreed before
    // profiles existed is asked about them too.
    if (ranking != null &&
        !_asked &&
        (ranking.visible == null ||
            ranking.visible == true && ranking.showsBody == null)) {
      _asked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _choose(ranking);
      });
    }

    if (ranking == null) {
      final error = state.error;
      return Center(
        child: error == null || state.isLoading
            ? const CircularProgressIndicator(color: AppColors.volt)
            : _ErrorMessage(
                message: error is GlobalRankingException
                    ? error.message
                    : 'No pudimos cargar el ranking. Inténtalo de nuevo.',
                onRetry: () => ref.invalidate(globalRankingProvider),
              ),
      );
    }

    final top = ranking.top;
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              RefreshIndicator(
                color: AppColors.carbon,
                backgroundColor: AppColors.volt,
                onRefresh: () async {
                  try {
                    ref.invalidate(globalRankingProvider);
                    await ref.read(globalRankingProvider.future);
                  } on GlobalRankingException {
                    // The notice above the podium says it.
                  }
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 28),
                  children: [
                    _Header(
                      ranking: ranking,
                      outdated: state.hasError,
                      onPrivacy: () => _choose(ranking),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                      child: Column(
                        children: [
                          for (final rival in top.skip(3)) _RivalRow(rival),
                          if (top.length < 10)
                            _InviteCard(
                              onInvite: () => showShareRivalFitSheet(context),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // The list fades out behind the user's own place.
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 28,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          GlobalRankingView.background,
                          Color(0x00111113),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _MyPlace(ranking: ranking, onAppear: () => _choose(ranking)),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.ranking,
    required this.outdated,
    required this.onPrivacy,
  });

  final GlobalRanking ranking;
  final bool outdated;
  final VoidCallback onPrivacy;

  @override
  Widget build(BuildContext context) {
    final podium = ranking.top.take(3).toList();
    GlobalRival? at(int index) => podium.elementAtOrNull(index);
    return CustomPaint(
      painter: const _RaysPainter(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 6, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        podium.isEmpty
                            ? '¿Quién suma primero?'
                            : 'Top de la semana',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -.8,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            outdated
                                ? Icons.cloud_off_rounded
                                : Icons.schedule_rounded,
                            color: Colors.white70,
                            size: 14,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              outdated
                                  ? 'Sin conexión. Puede no estar al día.'
                                  : 'Empieza de cero cada lunes',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Elegir si apareces',
                  onPressed: onPrivacy,
                  icon: Icon(
                    ranking.visible == true
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: Colors.white70,
                    size: 21,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: LayoutBuilder(
              builder: (context, box) {
                // Drawn for a 390 wide phone; narrower ones shrink with it.
                final scale = math.min(1.0, box.maxWidth / 366);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      flex: 100,
                      child: _PodiumPlace(2, at(1), scale: scale),
                    ),
                    Expanded(
                      flex: 122,
                      child: _PodiumPlace(1, at(0), scale: scale),
                    ),
                    Expanded(
                      flex: 100,
                      child: _PodiumPlace(3, at(2), scale: scale),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PodiumPlace extends StatelessWidget {
  const _PodiumPlace(this.step, this.rival, {required this.scale});

  /// Which block it stands on. A tie can give the same place to two blocks.
  final int step;
  final GlobalRival? rival;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final rival = this.rival;
    final first = step == 1;
    final (height, digits, top, face) = switch (step) {
      1 => (
        104.0,
        50.0,
        const Color(0xFFFFF0C0),
        const [Color(0xFFFFD487), Color(0xFFB57A1E), Color(0xFF4A2F0A)],
      ),
      2 => (
        82.0,
        34.0,
        Colors.white,
        const [Color(0xFFD7DBDF), Color(0xFF858D96), Color(0xFF34383D)],
      ),
      _ => (
        66.0,
        27.0,
        const Color(0xFFFFDCC6),
        const [Color(0xFFE7B18E), Color(0xFFA0623C), Color(0xFF40220F)],
      ),
    };
    final emblem = (first ? 142.0 : 104.0) * scale;
    final glow = rival?.tier.midtone;
    return _OpensProfile(
      rival,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: glow == null
                  ? null
                  : RadialGradient(
                      colors: [
                        glow.withValues(alpha: .42),
                        glow.withValues(alpha: 0),
                      ],
                      radius: .62,
                    ),
            ),
            child: rival == null
                ? SizedBox(
                    height: emblem,
                    child: Icon(
                      Icons.person_add_alt_1_rounded,
                      color: Colors.white24,
                      size: emblem * .4,
                    ),
                  )
                : RankEmblem(tier: rival.tier, size: emblem),
          ),
          const SizedBox(height: 5),
          if (rival == null)
            const Text(
              'Lugar libre',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            )
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                GlobalRivalAvatar(rival, size: 20),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    rival.isMe ? 'Tú' : rival.alias,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: rival.isMe ? AppColors.volt : Colors.white,
                      fontSize: first ? 16 : 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              rival.tier.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: rival.tier.highlight,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 8),
          ClipPath(
            clipper: const _BlockTopClipper(),
            child: Container(height: 13, color: top),
          ),
          Container(
            constraints: BoxConstraints(minHeight: height),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(4, 5, 4, 6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: face,
                stops: const [0, .6, 1],
              ),
            ),
            child: Column(
              children: [
                Text(
                  '${rival?.place ?? step}',
                  style: TextStyle(
                    color: AppColors.carbon,
                    fontSize: digits,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    height: 1.05,
                  ),
                ),
                if (rival != null)
                  FittedBox(
                    child: _PointsText(rival.points, size: first ? 20 : 15.5),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RivalRow extends StatelessWidget {
  const _RivalRow(this.rival);
  final GlobalRival rival;

  @override
  Widget build(BuildContext context) {
    final tier = rival.tier;
    return _OpensProfile(
      rival,
      child: Container(
        margin: const EdgeInsets.only(bottom: 7),
        padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              tier.midtone.withValues(alpha: .36),
              tier.shadow.withValues(alpha: .22),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: rival.isMe ? AppColors.volt : AppColors.glassBorder,
          ),
        ),
        child: Row(
          children: [
            _Place(rival.place),
            RankEmblem(tier: tier, size: 50),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GlobalRivalAvatar(rival, size: 20),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          rival.isMe ? 'Tú' : rival.alias,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: rival.isMe ? AppColors.volt : Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    tier.name,
                    style: TextStyle(color: tier.highlight, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Large text shrinks here instead of pushing the name out.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _PointsText(rival.points, size: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Always visible under the list, whatever the user's place is.
class _MyPlace extends StatelessWidget {
  const _MyPlace({required this.ranking, required this.onAppear});

  final GlobalRanking ranking;
  final VoidCallback onAppear;

  @override
  Widget build(BuildContext context) {
    final me = ranking.me;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: const EdgeInsets.fromLTRB(8, 9, 14, 9),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF33450A), Color(0xFF1C2210)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.volt, width: 1.5),
      ),
      child: me != null
          ? _ranked(me)
          : ranking.visible == true
          ? const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'Haz tu primera serie de la semana para entrar al ranking.',
                style: _message,
              ),
            )
          : Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('No apareces en el ranking.', style: _message),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: onAppear,
                    style: _limeButton(context),
                    child: const Text('Aparecer'),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _ranked(GlobalRival me) {
    final above = ranking.above;
    final missing = above == null ? 0 : above.points - me.points + 1;
    final tied =
        above == null && ranking.top.where((r) => r.place == 1).length > 1;
    return _OpensProfile(
      me,
      child: Row(
        children: [
          _Place(me.place),
          RankEmblem(tier: me.tier, size: 54),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Tú',
                        style: TextStyle(
                          color: AppColors.volt,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    _PointsText(me.points, size: 16),
                  ],
                ),
                const SizedBox(height: 3),
                LinearProgressIndicator(
                  value: above == null ? 1 : me.points / above.points,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(8),
                  color: AppColors.volt,
                  backgroundColor: AppColors.glassBorder,
                ),
                const SizedBox(height: 5),
                if (above == null)
                  Text(
                    tied
                        ? 'Empatas el primer lugar. Un punto más y es tuyo.'
                        : 'Vas en primer lugar. ¡No lo sueltes!',
                    style: _message,
                  )
                else
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: missing == 1 ? 'Te falta ' : 'Te faltan ',
                        ),
                        TextSpan(
                          text: '${groupedReps(missing)} ${_points(missing)}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: ' para pasar a ${above.alias}'),
                      ],
                    ),
                    style: _message,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reads as one button and opens the profile of [rival].
class _OpensProfile extends StatelessWidget {
  const _OpensProfile(this.rival, {required this.child});
  final GlobalRival? rival;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rival = this.rival;
    if (rival == null) return MergeSemantics(child: child);
    return MergeSemantics(
      child: Semantics(
        button: true,
        onTapHint: 'Ver perfil',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => GlobalProfilePage(rival)),
          ),
          child: child,
        ),
      ),
    );
  }
}

const _message = TextStyle(color: Colors.white, fontSize: 12.5, height: 1.35);

ButtonStyle _limeButton(BuildContext context) => FilledButton.styleFrom(
  // Buttons do not take the app font from the theme on their own.
  textStyle: Theme.of(context).textTheme.labelLarge
      ?.copyWith(fontSize: 13, fontWeight: FontWeight.w800),
  backgroundColor: AppColors.volt,
  foregroundColor: AppColors.carbon,
  // The app theme makes buttons as wide as they can, which a row cannot hold.
  minimumSize: const Size(64, 44),
);

class _Place extends StatelessWidget {
  const _Place(this.place);
  final int place;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 34,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Text(
          '$place',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    ),
  );
}

class _PointsText extends StatelessWidget {
  const _PointsText(this.points, {required this.size});
  final int points;
  final double size;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: groupedReps(points),
      children: [
        TextSpan(
          text: ' ${_points(points)}',
          style: TextStyle(fontSize: size * .68, fontWeight: FontWeight.w700),
        ),
      ],
    ),
    style: TextStyle(
      color: Colors.white,
      fontSize: size,
      fontWeight: FontWeight.w900,
      shadows: const [Shadow(color: Color(0xAA000000), blurRadius: 3)],
    ),
  );
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.onInvite});
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
    decoration: BoxDecoration(
      color: const Color(0x12FFFFFF),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Todavía hay lugar en el top',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Reta a alguien a quitarte el puesto.',
                style: TextStyle(color: Colors.white70, fontSize: 11.5),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: onInvite,
          style: _limeButton(context),
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
          label: const Text('Invitar'),
        ),
      ],
    ),
  );
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_off_rounded, color: Colors.white54, size: 36),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 14),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onRetry,
          style: _limeButton(context),
          child: const Text('Reintentar'),
        ),
      ],
    ),
  );
}

/// Asks whether to appear, and lets the user change the answer later. Pops
/// true once the answer is saved.
class _VisibilitySheet extends ConsumerStatefulWidget {
  const _VisibilitySheet({required this.ranking});
  final GlobalRanking ranking;

  @override
  ConsumerState<_VisibilitySheet> createState() => _VisibilitySheetState();
}

class _VisibilitySheetState extends ConsumerState<_VisibilitySheet> {
  late final _alias = TextEditingController(text: widget.ranking.alias ?? '');
  bool _saving = false;
  String? _aliasError;
  String? _error;

  @override
  void dispose() {
    _alias.dispose();
    super.dispose();
  }

  Future<void> _appear() => _save(() async {
    final alias = normalizeProfileAlias(_alias.text);
    final invalid = validateProfileAlias(alias);
    if (invalid != null) {
      setState(() => _aliasError = invalid);
      return false;
    }
    if (alias != widget.ranking.alias && !await _changeAlias(alias)) {
      return false;
    }
    final rankings = ref.read(globalRankingRepositoryProvider);
    // Nobody appears under an alias other than the one they just read.
    if ((await rankings.load()).alias != alias) {
      setState(() => _error = 'Tu alias no se guardó. Inténtalo de nuevo.');
      return false;
    }
    await rankings.setVisible(true, showsBody: true);
    return true;
  });

  Future<bool> _changeAlias(String alias) async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return false;
    // Listening keeps the check alive until it answers.
    final check = ref.listenManual(
      aliasAvailabilityProvider((alias: alias, userId: user.id)).future,
      (_, _) {},
    );
    final AliasAvailability availability;
    try {
      availability = await check.read();
    } finally {
      check.close();
    }
    if (!mounted) return false;
    if (availability == AliasAvailability.taken) {
      setState(() => _aliasError = 'Ese alias ya está ocupado.');
      return false;
    }
    final saved =
        availability == AliasAvailability.available &&
        await ref
            .read(authControllerProvider.notifier)
            .saveProfileSettings(displayName: user.displayName, alias: alias);
    if (!mounted) return false;
    if (!saved) {
      setState(
        () => _error = 'No pudimos guardar tu alias. Inténtalo de nuevo.',
      );
    }
    return saved;
  }

  Future<void> _answer({required bool visible, bool showsBody = false}) =>
      _save(() async {
        await ref
            .read(globalRankingRepositoryProvider)
            .setVisible(visible, showsBody: showsBody);
        return true;
      });

  /// Closes the sheet when [change] was saved.
  Future<void> _save(Future<bool> Function() change) async {
    setState(() {
      _saving = true;
      _aliasError = null;
      _error = null;
    });
    try {
      if (await change() && mounted) Navigator.of(context).pop(true);
    } on GlobalRankingException {
      if (mounted) {
        setState(
          () => _error = 'No pudimos guardar tu respuesta. Inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.ranking.visible == true;
    final showsBody = widget.ranking.showsBody;
    // Agreed to the ranking, but not to showing the body.
    final onlyRanking = visible && showsBody != true;
    return SheetKeyboardInset(
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                onlyRanking
                    ? '¿Mostrar también tu cuerpo?'
                    : visible
                    ? 'Apareces en el ranking'
                    : '¿Quieres aparecer en el ranking?',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                onlyRanking
                    ? 'Al tocar a alguien en Global se abre su perfil. Si '
                          'aceptas, personas que no conoces verán ahí tu '
                          'figura, el rango de cada músculo y todas las reps '
                          'y el tiempo de plancha que llevas. Hoy solo ven tu '
                          'alias (${widget.ranking.alias}), tu foto, tu rango '
                          'y tus puntos de la semana.'
                    : 'Personas que no conoces '
                          '${visible ? 'ven tu alias (${widget.ranking.alias})' : 'verán tu alias'}, '
                          'tu foto, tu rango y tus puntos de la semana. En tu '
                          'perfil también ${visible ? 'ven' : 'verán'} tu '
                          'figura, el rango de cada músculo y todas las reps '
                          'y el tiempo de plancha que llevas. Nada más.',
                style: const TextStyle(
                  color: AppColors.textGray,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              if (!visible) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _alias,
                  enabled: !_saving,
                  autocorrect: false,
                  maxLength: 30,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Así te verán',
                    prefixText: '@',
                    prefixStyle: const TextStyle(
                      color: Colors.white54,
                      fontSize: 16,
                    ),
                    counterText: '',
                    helperText: 'Si lo cambias, también cambia en tu liga.',
                    helperStyle: const TextStyle(color: AppColors.textGray),
                    errorText: _aliasError,
                    errorStyle: const TextStyle(color: _softRed),
                    errorMaxLines: 2,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: _softRed, fontSize: 13),
                ),
              ],
              const SizedBox(height: 18),
              if (visible) ...[
                if (onlyRanking) ...[
                  FilledButton(
                    onPressed: _saving
                        ? null
                        : () => _answer(visible: true, showsBody: true),
                    style: _limeButton(context),
                    child: const Text('Sí, mostrarlo'),
                  ),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : showsBody == null
                        ? () => _answer(visible: true)
                        : () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    child: const Text('Solo el ranking'),
                  ),
                ] else
                  FilledButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    style: _limeButton(context),
                    child: const Text('Seguir apareciendo'),
                  ),
                TextButton(
                  onPressed: _saving ? null : () => _answer(visible: false),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('Dejar de aparecer'),
                ),
              ] else ...[
                FilledButton(
                  onPressed: _saving ? null : _appear,
                  style: _limeButton(context),
                  child: const Text('Sí, quiero aparecer'),
                ),
                TextButton(
                  onPressed: _saving
                      ? null
                      : widget.ranking.visible == null
                      ? () => _answer(visible: false)
                      : () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('Ahora no'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

const _softRed = Color(0xFFFF8A80);

class _BlockTopClipper extends CustomClipper<Path> {
  const _BlockTopClipper();

  @override
  Path getClip(Size size) => Path()
    ..moveTo(size.width * .09, 0)
    ..lineTo(size.width * .91, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_BlockTopClipper oldClipper) => false;
}

/// Golden light behind the podium, with soft rays.
class _RaysPainter extends CustomPainter {
  const _RaysPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .42);
    final area = Rect.fromCenter(
      center: center,
      width: size.width * 1.24,
      height: size.height * 1.16,
    );
    Shader light(double strength) => RadialGradient(
      colors: [
        Color.fromRGBO(190, 146, 40, strength),
        Color.fromRGBO(190, 146, 40, strength * .42),
        const Color.fromRGBO(190, 146, 40, 0),
      ],
      stops: const [0, .5, 1],
    ).createShader(area);

    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..shader = light(.24));
    final rays = Path();
    const count = 24;
    const step = 2 * math.pi / count;
    for (var i = 0; i < count; i++) {
      rays
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: size.longestSide),
          i * step - step / 4,
          step / 2,
          false,
        )
        ..close();
    }
    canvas
      ..drawPath(rays, Paint()..shader = light(.2))
      ..restore();
  }

  @override
  bool shouldRepaint(_RaysPainter oldDelegate) => false;
}
