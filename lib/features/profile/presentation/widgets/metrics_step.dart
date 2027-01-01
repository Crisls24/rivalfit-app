import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/legal/legal_permission.dart';
import 'package:rivalfit/features/legal/presentation/legal_consent.dart';

import '../../domain/body_limits.dart';

/// Paso 2 — Calibración opcional. Peso y Altura comparten exactamente el mismo
/// control horizontal (blanco/negro con acento volt) y permiten editar el
/// número tocándolo, además de ajustes rápidos con `-`/`+`. El nivel de
/// ejercicio calibra las reps sugeridas en Entrenar.
class MetricsStep extends StatelessWidget {
  final TextEditingController weightController;
  final TextEditingController heightController;
  final bool enabled;
  final bool healthAllowed;
  final bool permissionMissing;
  final ValueChanged<bool> onHealthChanged;
  final FitnessLevel fitnessLevel;
  final VoidCallback onMeasuresChanged;
  final ValueChanged<FitnessLevel> onFitnessLevelChanged;

  const MetricsStep({
    super.key,
    required this.weightController,
    required this.heightController,
    this.enabled = true,
    required this.healthAllowed,
    required this.permissionMissing,
    required this.onHealthChanged,
    required this.fitnessLevel,
    required this.onMeasuresChanged,
    required this.onFitnessLevelChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _MetricControl(
              label: 'PESO',
              unit: 'kg',
              controller: weightController,
              enabled: enabled,
              errorFor: BodyLimits.optionalWeightError,
              fallback: 70,
              min: BodyLimits.minWeightKg,
              max: BodyLimits.maxWeightKg,
              step: 0.5,
              decimal: true,
              onChanged: onMeasuresChanged,
            )
            .animate()
            .fadeIn(duration: 260.ms, curve: Curves.easeOut)
            .slideY(begin: 0.04, end: 0, duration: 280.ms),
        const SizedBox(height: 10),
        _MetricControl(
              label: 'ESTATURA',
              unit: 'cm',
              controller: heightController,
              enabled: enabled,
              errorFor: BodyLimits.optionalHeightError,
              fallback: 170,
              min: BodyLimits.minHeightCm.toDouble(),
              max: BodyLimits.maxHeightCm.toDouble(),
              step: 1,
              decimal: false,
              onChanged: onMeasuresChanged,
            )
            .animate(delay: 50.ms)
            .fadeIn(duration: 260.ms, curve: Curves.easeOut)
            .slideY(begin: 0.04, end: 0, duration: 280.ms),
        const SizedBox(height: 8),
        LegalConsent(
          permission: LegalPermission.health,
          accepted: healthAllowed,
          onChanged: enabled ? onHealthChanged : null,
        ),
        if (permissionMissing)
          const Padding(
            padding: EdgeInsets.only(left: 48, top: 4),
            child: Text(
              'Marca la casilla para guardar tus medidas, o bórralas.',
              style: TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ),
        const SizedBox(height: 18),
        const Text(
          'Experiencia al entrenar',
          style: TextStyle(
            color: AppColors.carbon,
            fontSize: 14,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Ajusta la rutina sugerida. Tu rango en Progreso sube con tus entrenamientos.',
          style: TextStyle(color: AppColors.grayMain, fontSize: 12),
        ),
        const SizedBox(height: 8),
        _LevelSegmentedControl(
          selected: fitnessLevel,
          onChanged: onFitnessLevelChanged,
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 34,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOut,
            child: Text(
              fitnessLevel.suggestedRepsHint,
              key: ValueKey(fitnessLevel),
              style: TextStyle(
                color: AppColors.grayMain.withValues(alpha: 0.9),
                fontSize: 11.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricControl extends StatefulWidget {
  final String label;
  final String unit;
  final TextEditingController controller;
  final bool enabled;
  final String? Function(String text) errorFor;
  final double fallback;
  final double min;
  final double max;
  final double step;
  final bool decimal;
  final VoidCallback onChanged;

  const _MetricControl({
    required this.label,
    required this.unit,
    required this.controller,
    required this.enabled,
    required this.errorFor,
    required this.fallback,
    required this.min,
    required this.max,
    required this.step,
    required this.decimal,
    required this.onChanged,
  });

  @override
  State<_MetricControl> createState() => _MetricControlState();
}

class _MetricControlState extends State<_MetricControl> {
  final FocusNode _focusNode = FocusNode();

  /// What is written, even outside the range, so nothing is corrected silently.
  double? get _value =>
      double.tryParse(widget.controller.text.trim().replaceAll(',', '.'));

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() => setState(() {});

  void _bump(double delta) {
    final result = ((_value ?? widget.fallback) + delta)
        .clamp(widget.min, widget.max)
        .toDouble();
    widget.controller.text = result % 1 == 0
        ? result.round().toString()
        : result.toStringAsFixed(1);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final canDecrease =
        widget.enabled && value != null && value > widget.min;
    final canIncrease =
        widget.enabled && (value == null || value < widget.max);
    // Wait until the field is left: "7" is on its way to being "70".
    final error = _focusNode.hasFocus
        ? null
        : widget.errorFor(widget.controller.text);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.subtleBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 3,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.volt,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 64,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.label,
                      style: const TextStyle(
                        color: AppColors.carbon,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.unit,
                      style: TextStyle(
                        color: AppColors.grayMain.withValues(alpha: 0.8),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              _StepButton(
                icon: Icons.remove_rounded,
                enabled: canDecrease,
                onTap: () => _bump(-widget.step),
              ),
              SizedBox(
                width: 86,
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focusNode,
                  readOnly: !widget.enabled,
                  keyboardType: widget.decimal
                      ? const TextInputType.numberWithOptions(decimal: true)
                      : TextInputType.number,
                  inputFormatters: [
                    if (widget.decimal)
                      TextInputFormatter.withFunction(
                        (before, after) =>
                            RegExp(r'^\d{0,3}([.,]\d?)?$').hasMatch(after.text)
                            ? after
                            : before,
                      )
                    else ...[
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                  ],
                  textAlign: TextAlign.center,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => widget.onChanged(),
                  onSubmitted: (_) => _focusNode.unfocus(),
                  onTapOutside: (_) => _focusNode.unfocus(),
                  style: const TextStyle(
                    color: AppColors.carbon,
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                  ),
                  cursorColor: AppColors.carbon,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: AppColors.volt, width: 2),
                    ),
                    hintText: widget.decimal ? '—' : '—',
                    hintStyle: TextStyle(
                      color: AppColors.carbon.withValues(alpha: 0.25),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              _StepButton(
                icon: Icons.add_rounded,
                enabled: canIncrease,
                onTap: () => _bump(widget.step),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 6),
            Text(
              error,
              style: const TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _StepButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(
          color: enabled ? AppColors.subtleBorder : const Color(0xFFF0F0F2),
        ),
      ),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(11),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(
            icon,
            size: 20,
            color: enabled
                ? AppColors.carbon
                : AppColors.grayMain.withValues(alpha: 0.3),
          ),
        ),
      ),
    );
  }
}

class _LevelSegmentedControl extends StatelessWidget {
  final FitnessLevel selected;
  final ValueChanged<FitnessLevel> onChanged;

  const _LevelSegmentedControl({
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.panelSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.subtleBorder),
      ),
      child: Row(
        children: [
          for (final level in FitnessLevel.values) ...[
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(level),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  height: 42,
                  decoration: BoxDecoration(
                    color: selected == level
                        ? AppColors.carbon
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (selected == level) ...[
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.volt,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          level.label,
                          style: TextStyle(
                            color: selected == level
                                ? Colors.white
                                : AppColors.grayMain,
                            fontSize: 12.5,
                            fontWeight: selected == level
                                ? FontWeight.w900
                                : FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
