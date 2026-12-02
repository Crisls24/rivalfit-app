import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/profile/presentation/pages/edit_profile_page.dart';
import 'package:rivalfit/features/profile/presentation/profile_activity.dart';
import 'package:rivalfit/features/profile/presentation/profile_alias.dart';
import 'package:rivalfit/features/profile/presentation/weight_history.dart';

import '../training_progress.dart';
import 'settings_view.dart';

const _secondary = Color(0xFFBDBDBD);
const _card = Color(0xFF1C1C1E);
const _chartLime = Color(0xFFB8F200);

class ProfileView extends ConsumerStatefulWidget {
  const ProfileView({super.key});

  @override
  ConsumerState<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<ProfileView>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(profileStepsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    if (user == null) return const SizedBox.shrink();
    final alias =
        user.alias ??
        ref.watch(publicProfileAliasProvider(user.id)).valueOrNull;
    final name = user.displayName.trim();
    final photo = user.photoUrl;
    final rank = ref.watch(trainingProgressProvider).valueOrNull;
    final sessions = ref.watch(savedTrainingSessionsProvider);
    final weights = ref.watch(weightHistoryProvider);
    final steps = ref.watch(profileStepsProvider);
    final activity = summarizeProfileActivity(
      sessions.valueOrNull ?? const [],
      steps.valueOrNull ?? const {},
      weights.valueOrNull ?? const [],
      DateTime.now(),
    );
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Perfil',
                  style: TextStyle(
                    color: AppColors.carbon,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                color: AppColors.carbon,
                tooltip: 'Ajustes de cuenta',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: Colors.white,
                  showDragHandle: true,
                  builder: (_) => const SettingsView(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: _chartLime,
                child: CircleAvatar(
                  radius: 24,
                  backgroundColor: _card,
                  foregroundImage: photo == null || photo.isEmpty
                      ? null
                      : NetworkImage(photo),
                  onForegroundImageError: photo == null || photo.isEmpty
                      ? null
                      : (_, _) {},
                  child: Text(
                    name.isEmpty ? 'R' : name.characters.first.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alias == null || alias.isEmpty
                          ? (name.isEmpty ? 'Mi cuenta' : name)
                          : '@$alias',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.carbon,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (rank != null)
                      Text(
                        '${rank.rank} · Nv. ${rank.level}',
                        style: const TextStyle(color: AppColors.grayMain),
                      ),
                  ],
                ),
              ),
              IconButton.outlined(
                tooltip: 'Editar perfil',
                color: AppColors.carbon,
                icon: const Icon(Icons.edit_outlined, size: 21),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) =>
                        EditProfilePage(user: user, currentAlias: alias),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _Panel(
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Esta semana', style: _titleLight),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(
                      child: _Metric(
                        value: sessions.valueOrNull == null
                            ? '—'
                            : '${activity.reps}',
                        label: 'Reps validadas',
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 41,
                      color: AppColors.subtleBorder,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _Metric(
                        value: sessions.valueOrNull == null
                            ? '—'
                            : activity.duration.inMinutes == 0 &&
                                  activity.duration.inSeconds > 0
                            ? '${activity.duration.inSeconds} s'
                            : '${activity.duration.inMinutes} min',
                        label: 'Tiempo entrenado',
                      ),
                    ),
                  ],
                ),
                if (sessions.hasError)
                  TextButton(
                    onPressed: () =>
                        ref.invalidate(savedTrainingSessionsProvider),
                    child: const Text(
                      'Reintentar actividad',
                      style: TextStyle(color: AppColors.carbon),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _ActivityCard(
            activity: activity,
            loading: steps.isLoading || weights.isLoading || sessions.isLoading,
            hasWeight: weights.valueOrNull?.isNotEmpty == true,
          ),
          const SizedBox(height: 12),
          _WeightCard(entries: weights, userId: user.id),
        ],
      ),
    );
  }
}

const _titleDark = TextStyle(
  color: Colors.white,
  fontSize: 18,
  fontWeight: FontWeight.w800,
);
const _titleLight = TextStyle(
  color: AppColors.carbon,
  fontSize: 18,
  fontWeight: FontWeight.w800,
);
const _number = TextStyle(
  fontSize: 30,
  height: 1.07,
  fontWeight: FontWeight.w900,
  letterSpacing: -.6,
);
const _muted = TextStyle(color: _secondary, fontSize: 13);

class _Panel extends StatelessWidget {
  const _Panel({this.color = _card, required this.child});
  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
      border: color == Colors.white
          ? Border.all(color: AppColors.subtleBorder)
          : null,
    ),
    child: child,
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});
  final String value, label;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: _number.copyWith(color: AppColors.carbon)),
      Text(
        label,
        style: const TextStyle(color: AppColors.grayMain, fontSize: 13),
      ),
    ],
  );
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.activity,
    required this.loading,
    required this.hasWeight,
  });
  final ProfileActivity activity;
  final bool loading, hasWeight;

  @override
  Widget build(BuildContext context) {
    final average = activity.average;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Actividad diaria', style: _titleDark),
          const SizedBox(height: 5),
          if (average == null)
            Text(
              loading
                  ? 'Cargando actividad…'
                  : hasWeight
                  ? 'El promedio se mostrará con tus entrenamientos o pasos registrados.'
                  : 'Registra tu peso para estimar las calorías de tu actividad.',
              style: _muted,
            )
          else ...[
            Text(
              '$average kcal/día',
              style: _number.copyWith(color: _chartLime),
            ),
            const Text('Promedio diario estimado', style: _muted),
            const SizedBox(height: 10),
            const Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _Legend('Entrenamiento', _chartLime),
                _Legend('Caminata', Color(0xFF58585A)),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Semantics(
            label: 'Calorías estimadas por día de lunes a domingo',
            child: _ActivityBars(days: activity.days),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CircleAvatar(radius: 4, backgroundColor: color),
      const SizedBox(width: 5),
      Text(label, style: _muted),
    ],
  );
}

class _ActivityBars extends StatelessWidget {
  const _ActivityBars({required this.days});
  final List<ActivityDay?> days;

  @override
  Widget build(BuildContext context) {
    final maxValue = days.whereType<ActivityDay>().fold(
      1.0,
      (peak, day) => math.max(peak, day.training + day.walking),
    );
    const labels = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
    const names = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];
    return Row(
      children: [
        for (var index = 0; index < 7; index++)
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: 62,
                  width: double.infinity,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Semantics(
                      label: days[index] == null
                          ? '${names[index]}, sin datos'
                          : '${names[index]}, ${(days[index]!.training + days[index]!.walking).round()} kilocalorías estimadas',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: 28,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (days[index] case final day?) ...[
                                Container(
                                  height: day.training / maxValue * 62,
                                  color: _chartLime,
                                ),
                                Container(
                                  height: day.walking / maxValue * 62,
                                  color: const Color(0xFF58585A),
                                ),
                              ] else
                                const ColoredBox(
                                  color: Color(0xFF515153),
                                  child: SizedBox(height: 3, width: 12),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                ExcludeSemantics(child: Text(labels[index], style: _muted)),
              ],
            ),
          ),
      ],
    );
  }
}

class _WeightCard extends ConsumerWidget {
  const _WeightCard({required this.entries, required this.userId});
  final AsyncValue<List<WeightEntry>> entries;
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = entries.valueOrNull ?? const <WeightEntry>[];
    final latest = history.firstOrNull;
    final points = history.take(7).toList().reversed.toList();
    final difference = history.length < 2
        ? null
        : history[0].kg - history[1].kg;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Evolución de peso', style: _titleDark),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _chartLime,
                  foregroundColor: _card,
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(0, 40),
                ),
                onPressed: entries.hasValue
                    ? () async {
                        final saved = await showDialog<bool>(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => _RecordWeightDialog(userId: userId),
                        );
                        if (saved == true && context.mounted) {
                          ref.invalidate(weightHistoryProvider);
                        }
                      }
                    : null,
                child: const Text('+ Registrar'),
              ),
            ],
          ),
          if (latest != null) ...[
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${_kg(latest.kg)} kg',
                  style: _number.copyWith(color: Colors.white),
                ),
                if (difference != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFF3C3C3E),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        '${difference > 0 ? '+' : ''}${_kg(difference)} kg',
                        style: _muted,
                      ),
                    ),
                  ),
              ],
            ),
            Text('Último registro · ${_date(latest.day)}', style: _muted),
            if (points.length > 1) ...[
              const SizedBox(height: 14),
              Semantics(
                label: points
                    .map((entry) => '${_date(entry.day)}: ${_kg(entry.kg)} kg')
                    .join(', '),
                child: SizedBox(
                  width: double.infinity,
                  height: 72,
                  child: CustomPaint(painter: _WeightLine(points)),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_date(points.first.day), style: _muted),
                  if (points.length > 3)
                    Text(_date(points[points.length ~/ 2].day), style: _muted),
                  Text(_date(points.last.day), style: _muted),
                ],
              ),
            ],
          ] else if (entries.hasError)
            TextButton(
              onPressed: () => ref.invalidate(weightHistoryProvider),
              child: const Text(
                'Reintentar historial',
                style: TextStyle(color: _chartLime),
              ),
            )
          else
            Text(
              entries.isLoading
                  ? 'Cargando historial…'
                  : 'Registra tu primer peso.',
              style: _muted,
            ),
        ],
      ),
    );
  }
}

String _kg(double value) => value.toStringAsFixed(1).replaceAll('.', ',');
String _date(DateTime date) {
  const months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];
  return '${date.day} ${months[date.month - 1]}';
}

class _WeightLine extends CustomPainter {
  _WeightLine(this.entries);
  final List<WeightEntry> entries;

  @override
  void paint(Canvas canvas, Size size) {
    final values = entries.map((entry) => entry.kg);
    final lower = values.reduce(math.min);
    final upper = values.reduce(math.max);
    final band = math.max(upper - lower, 0.5);
    final middle = (upper + lower) / 2;
    int serial(DateTime day) =>
        DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch;
    final first = serial(entries.first.day);
    final span = serial(entries.last.day) - first;
    final points = entries
        .map(
          (entry) => Offset(
            4 + (serial(entry.day) - first) / span * (size.width - 8),
            size.height / 2 - (entry.kg - middle) / band * (size.height - 16),
          ),
        )
        .toList();
    final grid = Paint()..color = const Color(0xFF515153);
    for (var i = 0; i < 4; i++) {
      final y = i * (size.height - 1) / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final line = Path()..addPolygon(points, false);
    final fill = Path.from(line)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x55B8F200), Color(0x00B8F200)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = _chartLime
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    for (final point in points) {
      canvas.drawCircle(point, 3.5, Paint()..color = _chartLime);
    }
  }

  @override
  bool shouldRepaint(_WeightLine oldDelegate) => oldDelegate.entries != entries;
}

class _RecordWeightDialog extends StatefulWidget {
  const _RecordWeightDialog({required this.userId});
  final String userId;

  @override
  State<_RecordWeightDialog> createState() => _RecordWeightDialogState();
}

class _RecordWeightDialogState extends State<_RecordWeightDialog> {
  var _value = '';
  String? _error;
  var _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    final weight = parseWeightEntry(_value);
    if (weight == null) {
      setState(() => _error = 'Escribe un peso válido.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await saveWeightEntry(widget.userId, weight);
      if (mounted) Navigator.pop(context, true);
    } on Exception {
      if (mounted) {
        setState(() {
          _error = 'No se pudo guardar. Inténtalo de nuevo.';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('Registrar peso'),
      content: TextField(
        autofocus: true,
        enabled: !_saving,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Peso de hoy',
          suffixText: 'kg',
          errorText: _error,
        ),
        onChanged: (value) => _value = value,
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: _chartLime,
            foregroundColor: _card,
          ),
          child: Text(_saving ? 'Guardando…' : 'Guardar'),
        ),
      ],
    ),
  );
}
