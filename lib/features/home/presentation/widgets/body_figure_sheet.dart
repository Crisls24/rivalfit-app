import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/home/presentation/widgets/muscle_map_card.dart';

/// Who sees the answer. Shown wherever the figure is asked.
const figureAudience =
    'Tu Liga y quienes te vean en Global verán la figura que elijas.';

/// Lets the person choose which body their muscle map uses.
Future<void> showBodyFigureSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF191A1D),
      builder: (_) => const _BodyFigureSheet(),
    );

class _BodyFigureSheet extends ConsumerStatefulWidget {
  const _BodyFigureSheet();

  @override
  ConsumerState<_BodyFigureSheet> createState() => _BodyFigureSheetState();
}

class _BodyFigureSheetState extends ConsumerState<_BodyFigureSheet> {
  FigureChoice? _saving;
  bool _failed = false;

  Future<void> _choose(FigureChoice choice) async {
    final user = ref.read(authControllerProvider).user;
    if (_saving != null || user == null) return;
    if (choice == user.figureChoice) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = choice;
      _failed = false;
    });
    final saved = await ref
        .read(authControllerProvider.notifier)
        .saveProfileSettings(
          displayName: user.displayName,
          figureChoice: choice,
        );
    if (!mounted) return;
    if (saved) {
      // Dismissed while saving: the page below must stay open.
      if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = null;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(
      authControllerProvider.select((state) => state.user?.figureChoice),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Elige tu figura',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Solo cambia el dibujo de tu mapa muscular. Tus rangos y puntos '
              'siguen igual. $figureAudience',
              style: TextStyle(color: AppColors.textGray, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final (choice, figure) in const [
                  (FigureChoice.male, BodyFigure.male),
                  (FigureChoice.female, BodyFigure.female),
                ]) ...[
                  if (choice != FigureChoice.male) const SizedBox(width: 12),
                  Expanded(
                    child: _FigureOption(
                      figure: figure,
                      selected: choice == (_saving ?? current),
                      onTap: _saving == null ? () => _choose(choice) : null,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            _UndisclosedOption(
              selected: FigureChoice.undisclosed == (_saving ?? current),
              onTap: _saving == null
                  ? () => _choose(FigureChoice.undisclosed)
                  : null,
            ),
            if (_saving != null)
              const Padding(
                padding: EdgeInsets.only(top: 14),
                child: LinearProgressIndicator(color: AppColors.volt),
              ),
            if (_failed)
              const Padding(
                padding: EdgeInsets.only(top: 14),
                child: Text(
                  'No se pudo guardar. Revisa tu conexión e inténtalo de nuevo.',
                  style: TextStyle(color: Color(0xFFFF8A80)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _UndisclosedOption extends StatelessWidget {
  const _UndisclosedOption({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        foregroundColor: selected ? AppColors.volt : Colors.white,
        disabledForegroundColor: selected ? AppColors.volt : Colors.white70,
        side: BorderSide(
          color: selected ? AppColors.volt : AppColors.glassBorder,
          width: selected ? 2 : 1,
        ),
      ),
      child: Text(FigureChoice.undisclosed.label),
    ),
  );
}

class _FigureOption extends StatelessWidget {
  const _FigureOption({
    required this.figure,
    required this.selected,
    required this.onTap,
  });

  final BodyFigure figure;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: AppColors.glassBackground,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? AppColors.volt : AppColors.glassBorder,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: MuscleBodyMap(
                  figure: figure,
                  legReps: 0,
                  chestArmReps: 0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                figure.label,
                style: TextStyle(
                  color: selected ? AppColors.volt : Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
