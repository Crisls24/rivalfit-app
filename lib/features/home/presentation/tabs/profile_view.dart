import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/steps/daily_steps.dart';
import 'package:rivalfit/core/widgets/sheet_keyboard_inset.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/legal/legal_details.dart';
import 'package:rivalfit/features/legal/legal_permission.dart';
import 'package:rivalfit/features/legal/presentation/legal_consent.dart';
import 'package:rivalfit/features/profile/domain/body_limits.dart';
import 'package:rivalfit/features/profile/presentation/profile_activity.dart';
import 'package:rivalfit/features/profile/presentation/profile_alias.dart';
import 'package:rivalfit/features/profile/presentation/weight_history.dart';
import 'package:rivalfit/features/profile/presentation/widgets/health_cards.dart';
import 'package:rivalfit/features/profile/presentation/widgets/profile_photo_button.dart';

import '../training_progress.dart';
import 'settings_view.dart';

const _chartLime = Color(0xFF8ABE00);
const _chartInk = Color(0xFF4E6F00);
const _walkingInk = Color(0xFF334232);

class ProfileView extends ConsumerStatefulWidget {
  const ProfileView({super.key});

  @override
  ConsumerState<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<ProfileView>
    with WidgetsBindingObserver {
  bool _byMonth = false;
  int _offset = 0;
  bool? _visible;
  final _savedWeights = <DateTime, WeightEntry>{};

  ProfilePeriod _period(DateTime now) {
    if (_byMonth) {
      final start = DateTime(now.year, now.month - _offset);
      return (start: start, days: DateTime(start.year, start.month + 1, 0).day);
    }
    return (
      start: DateTime(
        now.year,
        now.month,
        now.day - now.weekday + 1 - _offset * 7,
      ),
      days: 7,
    );
  }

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
    // A hidden tab reads the steps again when it is opened.
    if (state == AppLifecycleState.resumed && _visible == true) _refreshSteps();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    final reopened = visible && _visible == false;
    _visible = visible;
    if (reopened) {
      // Providers cannot be changed while the tree is being built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshSteps();
      });
    }
  }

  void _refreshSteps() {
    // Rebuild too: the day may have changed while the app was away.
    setState(() {});
    ref.invalidate(profileStepsProvider(_period(DateTime.now())));
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(
      authControllerProvider.select((state) => state.user),
    );
    if (user == null) {
      return const Center(child: Text('Cargando perfil…'));
    }
    final alias =
        user.alias ??
        ref.watch(publicProfileAliasProvider(user.id)).valueOrNull;
    final name = user.displayName.trim();
    final rank = ref.watch(trainingProgressProvider).valueOrNull;
    final sessions = ref.watch(savedTrainingSessionsProvider);
    final weights = ref.watch(weightHistoryProvider);
    final fetchedWeights = weights.valueOrNull ?? const <WeightEntry>[];
    final history = _savedWeights.isEmpty
        ? fetchedWeights
        : ([
            ..._savedWeights.values,
            ...fetchedWeights.where(
              (entry) => !_savedWeights.containsKey(entry.day),
            ),
          ]..sort((a, b) => b.day.compareTo(a.day)));
    final now = DateTime.now();
    final period = _period(now);
    final steps = ref.watch(profileStepsProvider(period));
    ref.listen(profileStepsProvider(period), (_, next) {
      if (!next.isLoading && next.valueOrNull?.status == 'permission') {
        ref.read(todayStepsProvider.notifier).state = null;
      }
    });
    // Live steps should not rebuild this tab while it is hidden.
    final todaySteps = _visible == true
        ? ref.watch(todayStepsProvider)
        : ref.read(todayStepsProvider);
    final currentWeek = DateTime(
      now.year,
      now.month,
      now.day - now.weekday + 1,
    );
    final stepStatus = steps.valueOrNull?.status;
    final recentSteps = stepStatus == 'ready' || stepStatus == 'partial'
        ? ref
              .watch(
                profileStepsProvider((
                  start: DateUtils.addDaysToDate(currentWeek, -30),
                  days: 30,
                )),
              )
              .valueOrNull
        : null;
    final firstRecord = firstProfileRecord(
      sessions.valueOrNull ?? const [],
      history,
      [...?steps.valueOrNull?.days.keys, ...?recentSteps?.days.keys],
    );
    final currentMonth = DateTime(now.year, now.month);
    final hasHistory =
        firstRecord?.isBefore(currentWeek) == true ||
        firstRecord?.isBefore(currentMonth) == true;
    final activity = summarizeProfileActivity(
      sessions.valueOrNull ?? const [],
      withTodaySteps(
        steps.valueOrNull?.days ?? const {},
        steps.valueOrNull?.status == 'permission' ? null : todaySteps,
        now,
      ),
      history,
      now,
      period: period,
    );
    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final reserved = constraints.maxWidth < 360 ? 694 : 624;
          final room = constraints.maxHeight / math.max(1.0, textScale);
          final plotHeight = (48 + math.max(0.0, (room - reserved) / 2))
              .clamp(48.0, 148.0)
              .toDouble();
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
            children: [
              Row(
                children: [
                  ProfilePhotoButton(user: user),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'Mi cuenta' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.carbon,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          alias == null || alias.isEmpty ? ' ' : '@$alias',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _muted,
                        ),
                        _OneLine(
                          rank == null
                              ? ' '
                              : '${rank.rank} · Nv. ${rank.level}',
                          _muted,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    color: AppColors.carbon,
                    tooltip: 'Ajustes de cuenta',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => const SettingsView()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _PeriodPicker(
                period: period,
                byMonth: _byMonth,
                hasHistory: hasHistory || _offset > 0,
                onModeChanged: (byMonth) => setState(() {
                  _byMonth = byMonth;
                  _offset = 0;
                }),
                onPrevious: firstRecord?.isBefore(period.start) == true
                    ? () => setState(() => _offset++)
                    : null,
                onNext: _offset == 0 ? null : () => setState(() => _offset--),
              ),
              const SizedBox(height: 5),
              _ActivityCard(
                activity: activity,
                now: now,
                plotHeight: plotHeight,
                period: period,
                byMonth: _byMonth,
                sessionsAvailable: sessions.hasValue,
                onRetrySessions: sessions.hasError
                    ? () => ref.invalidate(savedTrainingSessionsProvider)
                    : null,
                loading:
                    (steps.isLoading && !steps.hasValue) ||
                    (weights.isLoading &&
                        !weights.hasValue &&
                        history.isEmpty) ||
                    (sessions.isLoading && !sessions.hasValue),
                hasWeight: history.isNotEmpty,
                historyFailed: weights.hasError && history.isEmpty,
                stepsStatus: steps.hasError
                    ? 'error'
                    : steps.valueOrNull?.status,
              ),
              const SizedBox(height: 7),
              _WeightCard(
                history: history,
                loading: weights.isLoading,
                failed: weights.hasError,
                plotHeight: plotHeight,
                userId: user.id,
                period: period,
                onRecordSaved: (entry) => setState(() {
                  _savedWeights[entry.day] = entry;
                  _offset = 0;
                }),
              ),
              const SizedBox(height: 7),
              _Panel(
                child: HealthyWeightCard(
                  user: user,
                  latest: history.firstOrNull,
                  loading: weights.isLoading,
                  failed: weights.hasError,
                  now: now,
                  formatDate: _date,
                ),
              ),
              const SizedBox(height: 7),
              _Panel(
                child: HealthCareCard(
                  trainedDays: switch (sessions.valueOrNull) {
                    final saved? => trainedDaysLately(saved, now),
                    null => null,
                  },
                  ageYears: user.ageYears,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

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
const _muted = TextStyle(color: AppColors.grayMain, fontSize: 13);

class _PeriodPicker extends StatelessWidget {
  const _PeriodPicker({
    required this.period,
    required this.byMonth,
    required this.hasHistory,
    required this.onModeChanged,
    required this.onPrevious,
    required this.onNext,
  });

  final ProfilePeriod period;
  final bool byMonth;
  final bool hasHistory;
  final ValueChanged<bool> onModeChanged;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final end = DateUtils.addDaysToDate(period.start, period.days - 1);
    final dates = byMonth
        ? '${_month(period.start)} ${period.start.year}'
        : '${_date(period.start)} - ${_date(end)}';
    if (!hasHistory) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Text(
          '${byMonth ? 'Este mes' : 'Esta semana'} · $dates',
          style: _muted,
        ),
      );
    }
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Row(
        children: [
          PopupMenuButton<bool>(
            tooltip: 'Cambiar periodo',
            color: Colors.white,
            initialValue: byMonth,
            onSelected: onModeChanged,
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: false,
                child: Text('Semana', style: _titleLight),
              ),
              PopupMenuItem(
                value: true,
                child: Text('Mes', style: _titleLight),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    byMonth ? 'Mes' : 'Semana',
                    style: _titleLight.copyWith(fontSize: 14),
                  ),
                  const Icon(Icons.arrow_drop_down, color: AppColors.carbon),
                ],
              ),
            ),
          ),
          const Spacer(),
          if (onPrevious != null)
            IconButton(
              tooltip: byMonth ? 'Mes anterior' : 'Semana anterior',
              color: AppColors.carbon,
              onPressed: onPrevious,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
          Flexible(
            flex: 6,
            child: _OneLine(
              dates,
              const TextStyle(
                color: AppColors.carbon,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (onNext != null)
            IconButton(
              tooltip: byMonth ? 'Mes siguiente' : 'Semana siguiente',
              color: AppColors.carbon,
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.subtleBorder),
    ),
    child: child,
  );
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.activity,
    required this.now,
    required this.plotHeight,
    required this.period,
    required this.byMonth,
    required this.sessionsAvailable,
    required this.onRetrySessions,
    required this.loading,
    required this.hasWeight,
    required this.historyFailed,
    required this.stepsStatus,
  });
  final ProfileActivity activity;
  final DateTime now;
  final double plotHeight;
  final ProfilePeriod period;
  final bool byMonth;
  final bool sessionsAvailable;
  final VoidCallback? onRetrySessions;
  final bool loading, hasWeight, historyFailed;
  final String? stepsStatus;

  @override
  Widget build(BuildContext context) {
    final format = MaterialLocalizations.of(context).formatDecimal;
    String kcal(int? value) => '${value == null ? '–' : format(value)} kcal';
    final average = activity.average;
    final duration = activity.duration;
    final done = '${format(activity.reps)} reps · ${_exerciseTime(duration)}';
    final detail = switch (stepsStatus) {
      'partial' => 'Health Connect devolvió pasos parciales.',
      _ when average != null =>
        sessionsAvailable
            ? '${kcal(average)}/día · $done'
            : '${kcal(average)}/día',
      _ when loading => 'Cargando actividad…',
      _ when historyFailed => 'No se pudo consultar tu historial de peso.',
      _ when !hasWeight => 'Registra tu peso para estimar calorías.',
      'permission' => 'Conecta tus pasos en Entrenar o registra actividad.',
      'error' => 'Por ahora no se pudieron consultar tus pasos.',
      _ => 'Sin actividad registrada en este periodo.',
    };
    final showsDone =
        sessionsAvailable &&
        duration > Duration.zero &&
        (average == null || stepsStatus == 'partial');

    // The rings show today. A past period has no today, so they show its
    // average day instead.
    final today = DateUtils.dateOnly(now);
    final isCurrent =
        !today.isBefore(period.start) &&
        today.isBefore(DateUtils.addDaysToDate(period.start, period.days));
    final index = isCurrent
        ? DateTime.utc(today.year, today.month, today.day)
              .difference(
                DateTime.utc(
                  period.start.year,
                  period.start.month,
                  period.start.day,
                ),
              )
              .inDays
        : null;
    final steps = index == null
        ? _average(activity.steps)?.round()
        : activity.steps[index];
    final exerciseSeconds = [
      for (final time in activity.exercise) time?.inSeconds,
    ];
    final seconds = !sessionsAvailable
        ? null
        : index == null
        ? _average(exerciseSeconds)?.round()
        : exerciseSeconds[index];
    final exercise = seconds == null ? null : Duration(seconds: seconds);

    final hasSteps = activity.steps.any((count) => count != null);
    final inPeriod = byMonth ? 'en el mes' : 'en la semana';
    final when = isCurrent ? 'hoy' : 'promedio por día';
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The total moves below the title when both do not fit in a line.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                const _OneLine('Calorías estimadas', _titleLight),
                _OneLine(
                  kcal(activity.calories),
                  _number.copyWith(color: AppColors.carbon, fontSize: 23),
                ),
              ],
            ),
          ),
          Text(detail, style: _muted),
          if (showsDone)
            Text(done, style: _muted)
          else if (!sessionsAvailable && onRetrySessions != null)
            TextButton(
              onPressed: onRetrySessions,
              child: const Text('Reintentar actividad'),
            ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _GoalColumn(
                  title: isCurrent ? 'Pasos de hoy' : 'Pasos por día',
                  icon: Icons.directions_walk_rounded,
                  color: _walkingInk,
                  value: steps?.toDouble(),
                  goal: dailyStepsGoal.toDouble(),
                  valueText: steps == null ? '–' : format(steps),
                  goalText: 'de ${format(dailyStepsGoal)}',
                  semantics: steps == null
                      ? 'Pasos, $when: sin datos'
                      : 'Pasos, $when: ${format(steps)} de ${format(dailyStepsGoal)}',
                  days: activity.steps,
                  describe: (value) => '${format(value.round())} pasos',
                  footer: !hasSteps
                      ? stepsStatus == 'permission'
                            ? 'Conéctalos en Entrenar'
                            : 'Sin datos'
                      : activity.walkingCalories == null
                      ? '– kcal'
                      : '${kcal(activity.walkingCalories)} $inPeriod',
                  period: period,
                  byMonth: byMonth,
                  now: now,
                  plotHeight: plotHeight,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _GoalColumn(
                  title: isCurrent ? 'Ejercicio de hoy' : 'Ejercicio por día',
                  icon: Icons.fitness_center_rounded,
                  color: _chartLime,
                  value: exercise?.inSeconds.toDouble(),
                  goal: dailyExerciseGoal.inSeconds.toDouble(),
                  valueText: exercise == null
                      ? '–'
                      : _exerciseTime(exercise, compact: true),
                  goalText: 'de ${dailyExerciseGoal.inMinutes} min',
                  semantics: exercise == null
                      ? 'Ejercicio, $when: sin datos'
                      : 'Ejercicio, $when: ${_exerciseTime(exercise)} de ${dailyExerciseGoal.inMinutes} min',
                  days: sessionsAvailable
                      ? exerciseSeconds
                      : List.filled(period.days, null),
                  describe: (value) =>
                      '${_exerciseTime(Duration(seconds: value.round()))} de ejercicio',
                  footer:
                      !sessionsAvailable || activity.exerciseCalories == null
                      ? '– kcal'
                      : '${kcal(activity.exerciseCalories)} $inPeriod',
                  period: period,
                  byMonth: byMonth,
                  now: now,
                  plotHeight: plotHeight,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// [compact] is for the ring, where three hours and a half read '3h 30m'.
String _exerciseTime(Duration time, {bool compact = false}) {
  final minutes = time.inMinutes;
  if (minutes == 0 && time.inSeconds > 0) return '${time.inSeconds} s';
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (rest == 0) return '$hours h';
  return compact ? '${hours}h ${rest}m' : '$hours h $rest min';
}

/// Text that gets smaller before it breaks a word or leaves its space.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text, this.style);

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(text, maxLines: 1, style: style),
  );
}

/// Mean of the known days, or null when none is known.
double? _average(Iterable<int?> days) {
  final known = days.whereType<int>().toList();
  if (known.isEmpty) return null;
  return known.fold(0, (sum, value) => sum + value) / known.length;
}

/// One activity with its own goal and scale, so that a long walk never hides
/// the exercise.
class _GoalColumn extends StatelessWidget {
  const _GoalColumn({
    required this.title,
    required this.icon,
    required this.color,
    required this.value,
    required this.goal,
    required this.valueText,
    required this.goalText,
    required this.semantics,
    required this.days,
    required this.describe,
    required this.footer,
    required this.period,
    required this.byMonth,
    required this.now,
    required this.plotHeight,
  });

  final String title, valueText, goalText, semantics, footer;
  final IconData icon;
  final Color color;
  final double? value;
  final double goal;
  final List<int?> days;
  final String Function(double value) describe;
  final ProfilePeriod period;
  final bool byMonth;
  final DateTime now;
  final double plotHeight;

  @override
  Widget build(BuildContext context) {
    // Larger phone text also gets a larger ring.
    final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
    final ring = (52 + plotHeight * .5)
        .clamp(84 * textScale.clamp(1.0, 1.2), 104.0)
        .toDouble();
    return Column(
      children: [
        Semantics(
          container: true,
          label: semantics,
          child: ExcludeSemantics(
            child: Column(
              children: [
                SizedBox.square(
                  dimension: ring,
                  child: CustomPaint(
                    painter: _GoalRing((value ?? 0) / goal, color),
                    child: Padding(
                      // Keeps the corners of the text inside the circle.
                      padding: EdgeInsets.all(ring * .215),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 18, color: AppColors.carbon),
                            Text(
                              valueText,
                              style: _number.copyWith(
                                color: AppColors.carbon,
                                fontSize: 18,
                                letterSpacing: -.3,
                              ),
                            ),
                            Text(
                              goalText,
                              style: _muted.copyWith(fontSize: 11, height: 1.2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.carbon,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 5),
        _GoalBars(
          days: days,
          goal: goal,
          color: color,
          describe: describe,
          period: period,
          byMonth: byMonth,
          now: now,
          height: (plotHeight * .45).clamp(28.0, 60.0).toDouble(),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(footer, style: _muted.copyWith(fontSize: 12)),
        ),
      ],
    );
  }
}

class _GoalRing extends CustomPainter {
  const _GoalRing(this.progress, this.color);

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 8.0;
    final circle = (Offset.zero & size).deflate(stroke / 2);
    final brush = Paint()
      ..color = AppColors.subtleBorder
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(circle, brush);
    if (progress <= 0) return;
    canvas.drawArc(
      circle,
      -math.pi / 2,
      math.min(progress, 1) * 2 * math.pi,
      false,
      brush..color = color,
    );
  }

  @override
  bool shouldRepaint(_GoalRing oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// The days of the week, or the average day of each week of the month, against
/// the daily goal.
class _GoalBars extends StatelessWidget {
  const _GoalBars({
    required this.days,
    required this.goal,
    required this.color,
    required this.describe,
    required this.period,
    required this.byMonth,
    required this.now,
    required this.height,
  });

  final List<int?> days;
  final double goal;
  final Color color;
  final String Function(double value) describe;
  final ProfilePeriod period;
  final bool byMonth;
  final DateTime now;
  final double height;

  @override
  Widget build(BuildContext context) {
    final bucketSize = byMonth ? 7 : 1;
    final bars = [
      for (var i = 0; i < days.length; i += bucketSize)
        _average(days.skip(i).take(bucketSize)),
    ];
    // The goal line stays just inside the plot when no day goes past it.
    final top = bars.whereType<double>().fold(goal * 1.05, math.max);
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
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: height,
          child: CustomPaint(painter: _GoalLine(goal / top)),
        ),
        Row(
          children: [
            for (final (index, value) in bars.indexed)
              Expanded(
                child: _GoalBar(
                  value: value,
                  label: byMonth ? '${index * bucketSize + 1}' : labels[index],
                  name: byMonth
                      ? 'Días ${index * bucketSize + 1} a ${math.min((index + 1) * bucketSize, period.days)}'
                      : names[index],
                  description: value == null
                      ? null
                      : byMonth
                      ? '${describe(value)} por día'
                      : describe(value),
                  isToday:
                      !byMonth &&
                      DateUtils.isSameDay(
                        DateUtils.addDaysToDate(period.start, index),
                        now,
                      ),
                  isFuture: DateUtils.addDaysToDate(
                    period.start,
                    index * bucketSize,
                  ).isAfter(now),
                  color: color,
                  scale: height / top,
                  height: height,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _GoalBar extends StatelessWidget {
  const _GoalBar({
    required this.value,
    required this.label,
    required this.name,
    required this.description,
    required this.isToday,
    required this.isFuture,
    required this.color,
    required this.scale,
    required this.height,
  });

  final double? value;
  final String label, name;
  final String? description;
  final bool isToday, isFuture;
  final Color color;
  final double scale, height;

  @override
  Widget build(BuildContext context) {
    final amount = value ?? 0;
    return Semantics(
      container: true,
      label: isFuture
          ? '$name, día pendiente'
          : '$name, ${description ?? 'sin datos'}',
      child: ExcludeSemantics(
        child: Column(
          children: [
            SizedBox(
              height: height,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  widthFactor: .62,
                  child: SizedBox(
                    height: isFuture
                        ? 0
                        : amount > 0
                        ? math.max(3, amount * scale)
                        : 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: amount > 0
                            ? color
                            : value == null
                            ? AppColors.subtleBorder
                            : AppColors.grayMain,
                        borderRadius: amount > 0
                            ? const BorderRadius.vertical(
                                top: Radius.circular(4),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 3),
            DecoratedBox(
              decoration: BoxDecoration(
                color: isToday ? const Color(0xFFEAF6CE) : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.2,
                  child: _OneLine(label, _muted.copyWith(fontSize: 11)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Baseline plus a dashed line at the daily goal.
class _GoalLine extends CustomPainter {
  const _GoalLine(this.goalFraction);

  final double goalFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()..color = AppColors.subtleBorder;
    final base = size.height - .5;
    canvas.drawLine(Offset(0, base), Offset(size.width, base), brush);
    final y = size.height * (1 - goalFraction);
    brush.color = AppColors.textPlaceholder;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 3, size.width), y),
        brush,
      );
    }
  }

  @override
  bool shouldRepaint(_GoalLine oldDelegate) =>
      oldDelegate.goalFraction != goalFraction;
}

class _ChartScale extends StatelessWidget {
  const _ChartScale({required this.height, required this.labels});

  final double height;
  final List<String> labels;

  static final _style = _muted.copyWith(fontSize: 10, height: 1.4);

  /// Room for three labels at the phone's text size, one pixel apart.
  static double minHeight(BuildContext context) =>
      3 * (MediaQuery.textScalerOf(context).scale(10) * 1.4 + 1);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [for (final label in labels) Text(label, style: _style)],
      ),
    ),
  );
}

class _ChartGrid extends CustomPainter {
  const _ChartGrid();

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()..color = AppColors.subtleBorder;
    for (var index = 0; index < 3; index++) {
      final y = (size.height - 1) * index / 2 + .5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), brush);
    }
  }

  @override
  bool shouldRepaint(_ChartGrid oldDelegate) => false;
}

class _WeightCard extends ConsumerWidget {
  const _WeightCard({
    required this.history,
    required this.loading,
    required this.failed,
    required this.plotHeight,
    required this.userId,
    required this.period,
    required this.onRecordSaved,
  });
  final List<WeightEntry> history;
  final bool loading;
  final bool failed;
  final double plotHeight;
  final String userId;
  final ProfilePeriod period;
  final ValueChanged<WeightEntry> onRecordSaved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = history.firstOrNull;
    final end = DateUtils.addDaysToDate(period.start, period.days);
    final selected = history
        .where(
          (entry) =>
              !entry.day.isBefore(period.start) && entry.day.isBefore(end),
        )
        .toList();
    final latest = selected.firstOrNull;
    final weight = latest?.kg;
    final points = selected.reversed.toList();
    final difference = selected.length < 2
        ? null
        : selected[0].kg - selected[1].kg;
    final detail = switch (latest) {
      null when loading => 'Cargando historial…',
      null when failed => 'No se pudo cargar el historial.',
      null => 'Sin registros en este periodo.',
      _ =>
        '${_date(latest.day)}${difference == null ? '' : ' · ${difference > 0 ? '+' : ''}${_kg(difference)} kg'}',
    };
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _OneLine(
                      'Evolución de peso',
                      _titleLight.copyWith(fontSize: 16),
                    ),
                    _OneLine(
                      weight == null ? '– kg' : '${_kg(weight)} kg',
                      _number.copyWith(color: AppColors.carbon, fontSize: 23),
                    ),
                    Text(detail, style: _muted),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 4,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    backgroundColor: AppColors.volt,
                    foregroundColor: AppColors.carbon,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onPressed: () => _record(context, ref, current),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: const Text(
                      'Añadir registro',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _WeightChart(points: points, height: plotHeight),
          if (failed)
            TextButton(
              onPressed: () => ref.invalidate(weightHistoryProvider),
              child: const Text(
                'Volver a cargar el historial',
                style: TextStyle(color: _chartInk),
              ),
            )
          else if (points.length == 1)
            const Text(
              'Registra tu peso otro día para ver el cambio.',
              style: _muted,
            ),
        ],
      ),
    );
  }

  Future<void> _record(
    BuildContext context,
    WidgetRef ref,
    WeightEntry? current,
  ) async {
    final saveWeight = ref.read(saveWeightEntryProvider);
    final version = ref.read(legalVersionProvider);
    final auth = ref.read(authControllerProvider.notifier);
    final allowed = ref.read(authControllerProvider).user?.healthVersion;
    final saved = await showModalBottomSheet<WeightEntry>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.white,
      builder: (_) => _RecordWeightDialog(
        current: current,
        onSave: (weight) => saveWeight(userId, weight),
        onAllow: version == null || allowed != null
            ? null
            : () => auth.acceptLegal(
                version,
                permissions: const {LegalPermission.health},
              ),
      ),
    );
    if (saved != null &&
        context.mounted &&
        ref.read(authControllerProvider).user?.id == userId) {
      onRecordSaved(saved);
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text('Peso guardado.')));
    }
  }
}

class _WeightChart extends StatelessWidget {
  const _WeightChart({required this.points, required this.height});

  final List<WeightEntry> points;
  final double height;

  @override
  Widget build(BuildContext context) {
    final height = math.max(this.height, _ChartScale.minHeight(context));
    final weights = points.map((entry) => entry.kg);
    final lowest = weights.fold<double?>(
      null,
      (low, value) => low == null ? value : math.min(low, value),
    );
    final highest = weights.fold<double?>(
      null,
      (high, value) => high == null ? value : math.max(high, value),
    );
    final middle = lowest == null ? 0.0 : (lowest + highest!) / 2;
    final band = lowest == null ? 1.0 : math.max(highest! - lowest, 1.0) + .4;
    return Semantics(
      container: true,
      label: points.isEmpty
          ? 'Sin registros de peso por fecha'
          : 'Peso por fecha. ${points.map((entry) => '${_date(entry.day)}: ${_kg(entry.kg)} kg').join(', ')}',
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ChartScale(
              height: height,
              labels: points.isEmpty
                  ? const ['—', '—', '—']
                  : [
                      _kg(middle + band / 2),
                      _kg(middle),
                      _kg(middle - band / 2),
                    ],
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: height,
                    child: CustomPaint(
                      painter: const _ChartGrid(),
                      foregroundPainter: _WeightLine(points, middle, band),
                    ),
                  ),
                  const SizedBox(height: 5),
                  if (points.length < 2)
                    Text(
                      points.isEmpty ? '—' : _date(points.first.day),
                      style: _muted,
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: _OneLine(_date(points.first.day), _muted),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: _OneLine(_date(points.last.day), _muted),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _kg(double value) => value.toStringAsFixed(1).replaceAll('.', ',');
String _month(DateTime date) {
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
  return months[date.month - 1];
}

String _date(DateTime date) => '${date.day} ${_month(date)}';

class _WeightLine extends CustomPainter {
  _WeightLine(this.entries, this.middle, this.band);

  final List<WeightEntry> entries;
  final double middle, band;

  @override
  void paint(Canvas canvas, Size size) {
    if (entries.isEmpty) return;
    int serial(DateTime day) =>
        DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch;
    final first = serial(entries.first.day);
    final span = serial(entries.last.day) - first;
    final points = [
      for (final entry in entries)
        Offset(
          span == 0
              ? size.width / 2
              : 5 + (serial(entry.day) - first) / span * (size.width - 10),
          size.height / 2 - (entry.kg - middle) / band * size.height,
        ),
    ];
    if (span > 0) {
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
            colors: [Color(0x418ABE00), Color(0x008ABE00)],
          ).createShader(Offset.zero & size),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = _chartInk
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
    }
    final dot = Paint()..color = _chartInk;
    // Daily records of a whole month need smaller dots to stay apart.
    final radius = (size.width / points.length * .3).clamp(2.0, 4.5);
    for (final point in points) {
      canvas.drawCircle(point, radius, dot);
    }
  }

  @override
  bool shouldRepaint(_WeightLine oldDelegate) =>
      !listEquals(oldDelegate.entries, entries) ||
      oldDelegate.middle != middle ||
      oldDelegate.band != band;
}

class _RecordWeightDialog extends StatefulWidget {
  const _RecordWeightDialog({
    required this.current,
    required this.onSave,
    this.onAllow,
  });
  final WeightEntry? current;

  /// Saves the permission to keep the weight. Null if it is not needed.
  final Future<bool> Function()? onAllow;
  final Future<WeightEntry> Function(double weight) onSave;

  @override
  State<_RecordWeightDialog> createState() => _RecordWeightDialogState();
}

class _RecordWeightDialogState extends State<_RecordWeightDialog> {
  final _input = TextEditingController();
  String? _error;
  var _allowed = false;
  var _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    final weight = parseWeightEntry(_input.text);
    if (weight == null) {
      setState(() => _error = BodyLimits.weightError);
      return;
    }
    final onAllow = widget.onAllow;
    if (onAllow != null && !_allowed) {
      setState(() => _error = 'Marca la casilla para guardar tu peso.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      if (onAllow != null && !await onAllow()) {
        if (mounted) {
          setState(() {
            _error = 'No pudimos guardar tu permiso. Revisa tu conexión.';
            _saving = false;
          });
        }
        return;
      }
      final saved = await widget.onSave(weight);
      if (mounted) Navigator.pop(context, saved);
    } on StateError {
      if (mounted) {
        setState(() {
          _error = 'Tu sesión cambió. Vuelve a abrir Perfil.';
          _saving = false;
        });
      }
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
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final current = widget.current;
    final recordedToday =
        current != null && DateUtils.isSameDay(current.day, today);
    final reference = switch (current) {
      final entry? when recordedToday => 'Registrado hoy · ${_kg(entry.kg)} kg',
      final entry? => 'Último registro · ${_kg(entry.kg)} kg',
      _ => null,
    };
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: AppColors.subtleBorder),
    );
    return PopScope(
      canPop: !_saving,
      child: Theme(
        data: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.volt,
            primary: _chartInk,
            error: AppColors.danger,
            surface: Colors.white,
          ),
          textTheme: Theme.of(context).textTheme.apply(
            bodyColor: AppColors.carbon,
            displayColor: AppColors.carbon,
          ),
          textSelectionTheme: const TextSelectionThemeData(
            cursorColor: _chartInk,
            selectionColor: Color(0x508ABE00),
            selectionHandleColor: _chartInk,
          ),
        ),
        child: SheetKeyboardInset(
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Registrar peso',
                          style: _titleLight.copyWith(fontSize: 23),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar',
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  Text(
                    'Hoy · ${_date(today)} ${today.year}',
                    style: const TextStyle(color: AppColors.grayMain),
                  ),
                  if (reference != null) ...[
                    const SizedBox(height: 4),
                    Text(reference, style: _muted),
                  ],
                  const SizedBox(height: 16),
                  const Text(
                    'Peso de hoy',
                    style: TextStyle(
                      color: AppColors.carbon,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _input,
                    autofocus: true,
                    readOnly: _saving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    style: _number.copyWith(
                      color: AppColors.carbon,
                      fontSize: 32,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Ej. 70,5',
                      hintStyle: const TextStyle(color: AppColors.grayMain),
                      suffixIcon: const Center(
                        widthFactor: 1,
                        child: Text(
                          'kg',
                          style: TextStyle(
                            color: AppColors.grayMain,
                            fontSize: 17,
                          ),
                        ),
                      ),
                      errorText: _error,
                      filled: true,
                      fillColor: AppColors.base,
                      border: border,
                      enabledBorder: border,
                      focusedBorder: border.copyWith(
                        borderSide: const BorderSide(
                          color: _chartInk,
                          width: 1.5,
                        ),
                      ),
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _save(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    recordedToday
                        ? 'Al guardar, actualizas el peso de hoy.'
                        : 'Guardamos un peso por día.',
                    style: _muted,
                  ),
                  if (widget.onAllow != null) ...[
                    const SizedBox(height: 8),
                    LegalConsent(
                      permission: LegalPermission.health,
                      accepted: _allowed,
                      onChanged: _saving
                          ? null
                          : (value) => setState(() {
                              _allowed = value;
                              _error = null;
                            }),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: AppColors.volt,
                      foregroundColor: AppColors.carbon,
                    ),
                    child: Text(_saving ? 'Guardando…' : 'Guardar peso'),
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
