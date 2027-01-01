import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/app/widgets/app_card.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';

import '../training_streak.dart';
import 'streak_flame.dart';

/// How many days in a row the person has trained, with a small flame that
/// smiles, sleeps or goes out.
class StreakCard extends ConsumerStatefulWidget {
  const StreakCard({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  ConsumerState<StreakCard> createState() => _StreakCardState();
}

class _StreakCardState extends ConsumerState<StreakCard>
    with WidgetsBindingObserver {
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _waitForMidnight();
  }

  void _waitForMidnight() {
    final now = widget.now();
    _midnight?.cancel();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      _newDay,
    );
  }

  void _newDay() {
    setState(() {});
    _waitForMidnight();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The timer stops while the phone sleeps.
    if (state == AppLifecycleState.resumed) _newDay();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(savedTrainingSessionsProvider);
    final saved = sessions.valueOrNull;
    final streak = saved == null ? null : trainingStreak(saved, widget.now());
    final days = streak?.days ?? 0;
    final (title, detail) = switch (streak) {
      null => (
        'Tu racha',
        sessions.hasError ? 'No disponible por ahora.' : 'Cargando…',
      ),
      (days: 0, best: 0, trainedToday: _) => (
        'Enciende tu racha',
        'Empieza con una serie.',
      ),
      (days: 0, :final best, trainedToday: _) => (
        'Hoy empieza otra',
        'Tu mejor racha: $best ${_days(best)}.',
      ),
      (:final days, best: _, trainedToday: true) => (
        '${_days(days)} de racha',
        'Hoy ya sumaste. ¡Así se hace!',
      ),
      (:final days, best: _, trainedToday: false) => (
        '${_days(days)} de racha',
        'Una serie hoy y llegas a ${days + 1}.',
      ),
    };
    final titleStyle = TextStyle(
      color: AppColors.carbon,
      fontSize: days > 0 ? 17 : 19,
      fontWeight: FontWeight.w900,
      letterSpacing: -0.35,
      height: 1.1,
    );

    return AppCard(
      showShadow: false,
      borderRadius: const BorderRadius.all(Radius.circular(16)),
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
      child: MergeSemantics(
        child: Row(
          children: [
            StreakFlame(
              mood: days == 0
                  ? FlameMood.out
                  : streak!.trainedToday
                  ? FlameMood.happy
                  : FlameMood.asleep,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (days > 0)
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 6,
                      children: [
                        _Count(days),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(title, style: titleStyle),
                        ),
                      ],
                    )
                  else
                    Text(title, style: titleStyle),
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    style: const TextStyle(
                      color: AppColors.grayMain,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _days(int count) => count == 1 ? 'día' : 'días';
}

/// The number of days. A new one pushes the old one up.
class _Count extends StatelessWidget {
  const _Count(this.days);

  final int days;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 550),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween(
          begin: Offset(0, child.key == ValueKey(days) ? 1 : -1),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
      child: Text(
        '$days',
        key: ValueKey(days),
        style: const TextStyle(
          color: AppColors.carbon,
          fontSize: 30,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.7,
          height: 1.1,
        ),
      ),
    ),
  );
}
